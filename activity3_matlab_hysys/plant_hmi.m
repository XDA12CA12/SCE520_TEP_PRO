function plant_hmi(caseName, loopNames)
% PLANT_HMI  MATLAB operator interface for an Aspen HYSYS dynamic case.
%
%   plant_hmi               opens plant.hsc in the current folder
%   plant_hmi('MyCase')     opens MyCase.hsc
%   plant_hmi('plant', {'FIC-100','LIC-101'})   use only these controllers
%   plant_hmi('demo')       no HYSYS needed: two simulated loops (for trying the HMI)
%
% Functions (SCE 520, Activity 3):
%   * MANUAL / AUTO switching on any control loop
%   * send setpoint (Auto) or output % (Manual)
%   * automatic step tests (OP step in Manual or SP step in Auto), saved to CSV
%   * records Time, PV, SP and OP of every loop; export to CSV
%   * read and change controller tuning (Kc, Ti, Td)
%   * live plots, integrator Run / Hold
%
% Data files are written to the sub-folder "data".
%
% Everything is in this one file: the HMI first, then the helper
% functions (connection, controller search, loop read/write, demo loop).
% To use: put this file and the HYSYS case plant.hsc in one folder, start the
% HYSYS integrator (Real Time ticked), open this file in MATLAB and press Run.

% ---- SETTINGS -------------------------------------------------------------
% Leave LOOPS empty to find all controllers automatically, or list the
% controller names (as shown in HYSYS) to skip the search and start faster:
%   LOOPS = {'Cond LC', 'Reb LC', 'Off Gas FC'};
LOOPS = {};
% Plots show only the last PLOT_WINDOW seconds of simulation time
% (all data are still recorded and saved). Use Inf to show everything.
PLOT_WINDOW = 1800;
% ---------------------------------------------------------------------------

if nargin < 1 || isempty(caseName), caseName = 'plant'; end
if nargin < 2, loopNames = LOOPS; end
Ts   = 0.5;                       % sampling interval of the HMI, seconds (real time)
demo = strcmpi(caseName, 'demo');

% ---------------- connect ------------------------------------------------
H = [];
demoT = 0; demoRun = true; demoSpeed = 2;          % used only in demo mode
if demo
    loops = {demo_loop('Demo FC', 2, 8, 50), demo_loop('Demo LC', 1.5, 40, 60)};
else
    H = hysys_connect(caseName);
    if isempty(loopNames)
        fprintf('Searching for controllers ...\n');
        loopNames = hysys_find_controllers(H);
    end
    if ischar(loopNames), loopNames = {loopNames}; end
    if isempty(loopNames), error('No control loops found in the case.'); end
    loops = cell(1, numel(loopNames));
    for i = 1:numel(loopNames), loops{i} = hysys_loop(H, loopNames{i}); end
end
nL    = numel(loops);
names = cellfun(@(L) L.name, loops, 'UniformOutput', false);
if ~exist('data', 'dir'), mkdir('data'); end

% ---------------- data storage -------------------------------------------
T = zeros(0, 1); PV = zeros(0, nL); SP = zeros(0, nL); OP = zeros(0, nL);
sel = 1;                                           % selected loop
ST  = struct('active', false, 'loop', 1, 'type', 1, 'base', 0, 'size', 0, ...
             'hold', 0, 'back', true, 'phase', 0, 't0', 0, 'i0', 1);

% ---------------- window --------------------------------------------------
fig = figure('Name', ['Plant HMI - ' caseName], 'NumberTitle', 'off', ...
    'Units', 'normalized', 'Position', [0.05 0.08 0.88 0.80], ...
    'Color', [0.94 0.94 0.94], 'CloseRequestFcn', @onClose);

ax1 = axes('Parent', fig, 'Position', [0.06 0.56 0.55 0.37]);
hPV = plot(ax1, NaN, NaN, 'r-', 'LineWidth', 1.5); hold(ax1, 'on');
hSP = plot(ax1, NaN, NaN, 'b--', 'LineWidth', 1.5);
grid(ax1, 'on'); ylabel(ax1, 'PV and SP'); legend(ax1, {'PV', 'SP'}, 'Location', 'best');
hTitle = title(ax1, names{sel}, 'Interpreter', 'none');

ax2 = axes('Parent', fig, 'Position', [0.06 0.10 0.55 0.37]);
hOP = plot(ax2, NaN, NaN, 'Color', [0 0.5 0], 'LineWidth', 1.5);
grid(ax2, 'on'); ylabel(ax2, 'OP (%)'); xlabel(ax2, 'Simulation time');

x0 = 0.65; w = 0.33;                                % right-hand panel
txt([x0 0.93 0.08 0.03], 'Control loop', 'FontWeight', 'bold');
popLoop = uicontrol(fig, 'Style', 'popupmenu', 'Units', 'normalized', ...
    'Position', [x0+0.08 0.93 w-0.08 0.035], 'String', names, 'Callback', @onSelect);

hRead = txt([x0 0.87 w 0.045], 'waiting for data ...', 'FontSize', 10, 'FontWeight', 'bold');

% --- mode
txt([x0 0.815 0.05 0.03], 'Mode', 'FontWeight', 'bold');
hMode = txt([x0+0.05 0.815 0.08 0.03], '-', 'ForegroundColor', [0 0 0.7], 'FontWeight', 'bold');
btn([x0+0.14 0.815 0.09 0.04], 'MANUAL', @(s, e) safe(@() setModeSel('Manual')));
btn([x0+0.24 0.815 0.09 0.04], 'AUTO',   @(s, e) safe(@() setModeSel('Auto')));

% --- SP / OP
txt([x0 0.755 0.10 0.03], 'Setpoint (Auto)');
edSP = edt([x0+0.14 0.755 0.09 0.04], '');
btn([x0+0.24 0.755 0.09 0.04], 'Send SP', @(s, e) safe(@() sendSP()));
txt([x0 0.705 0.12 0.03], 'Output % (Manual)');
edOP = edt([x0+0.14 0.705 0.09 0.04], '');
btn([x0+0.24 0.705 0.09 0.04], 'Send OP', @(s, e) safe(@() sendOP()));

% --- tuning
txt([x0 0.635 w 0.03], 'Controller tuning', 'FontWeight', 'bold');
txt([x0 0.595 0.03 0.03], 'Kc');  edKc = edt([x0+0.03 0.595 0.07 0.04], '');
txt([x0+0.11 0.595 0.03 0.03], 'Ti'); edTi = edt([x0+0.14 0.595 0.07 0.04], '');
txt([x0+0.22 0.595 0.03 0.03], 'Td'); edTd = edt([x0+0.25 0.595 0.07 0.04], '');
btn([x0 0.545 0.15 0.04], 'Read from HYSYS', @(s, e) safe(@() readTuning()));
btn([x0+0.17 0.545 0.15 0.04], 'Apply to HYSYS', @(s, e) safe(@() applyTuning()));

% --- step test
txt([x0 0.475 w 0.03], 'Step test (selected loop)', 'FontWeight', 'bold');
popStep = uicontrol(fig, 'Style', 'popupmenu', 'Units', 'normalized', ...
    'Position', [x0 0.435 w 0.035], ...
    'String', {'OP step, open loop (controller to MANUAL)', 'SP step, closed loop (controller to AUTO)'});
txt([x0 0.385 0.07 0.03], 'Step size');   edSize = edt([x0+0.07 0.385 0.06 0.04], '5');
txt([x0+0.15 0.385 0.07 0.03], 'Hold (sim s)'); edHold = edt([x0+0.22 0.385 0.07 0.04], '300');
chkBack = uicontrol(fig, 'Style', 'checkbox', 'Units', 'normalized', ...
    'Position', [x0 0.340 w 0.035], 'String', 'Return to the starting value after the hold time', ...
    'Value', 1, 'BackgroundColor', get(fig, 'Color'));
btn([x0 0.290 0.15 0.04], 'Start step test', @(s, e) safe(@() startStep()));
btn([x0+0.17 0.290 0.15 0.04], 'Cancel test', @(s, e) safe(@() cancelStep()));
hStep = txt([x0 0.245 w 0.035], 'No step test running.');

% --- simulation and data
txt([x0 0.185 w 0.03], 'Simulation and data', 'FontWeight', 'bold');
btn([x0 0.140 0.10 0.04], 'Run',  @(s, e) safe(@() setRunning(true)));
btn([x0+0.11 0.140 0.10 0.04], 'Hold', @(s, e) safe(@() setRunning(false)));
btn([x0+0.22 0.140 0.11 0.04], 'Save CSV', @(s, e) safe(@() saveAll()));
btn([x0 0.085 0.33 0.045], 'STOP and save', @onClose, 'FontWeight', 'bold');
hStatus = txt([0.06 0.01 0.90 0.035], 'Ready.', 'ForegroundColor', [0.4 0.4 0.4]);

safe(@() readTuning());

% ---------------- acquisition timer ---------------------------------------
oldTm = timerfindall('Name', 'plant_hmi_timer');     % remove timers left by an earlier run
if ~isempty(oldTm), stop(oldTm); delete(oldTm); end
tm = timer('ExecutionMode', 'fixedSpacing', 'Period', Ts, 'TimerFcn', @tick, ...
           'Name', 'plant_hmi_timer');
start(tm);

% ========================= nested functions ================================
    function t = simTime()
        if demo, t = demoT; else, t = hysys_num(H.Integrator.CurrentTime); end
    end

    function setRunning(tf)
        if demo
            demoRun = tf;
        else
            set(H.Integrator, 'IsRunning', tf);
        end
        if tf, status('Integrator running.'); else, status('Integrator on hold.'); end
    end

    function tick(~, ~)
        try
            if demo && demoRun
                for i = 1:nL, loops{i}.advance(Ts * demoSpeed); end
                demoT = demoT + Ts * demoSpeed;
            end
            t = simTime();
            row = zeros(nL, 3);
            for i = 1:nL, row(i, :) = loops{i}.read(); end
            T(end+1, 1)  = t;
            PV(end+1, :) = row(:, 1)';
            SP(end+1, :) = row(:, 2)';
            OP(end+1, :) = row(:, 3)';
            stepLogic(t);
            if ishandle(fig)
                v = T >= t - PLOT_WINDOW;           % only the recent part is drawn
                set(hPV, 'XData', T(v), 'YData', PV(v, sel));
                set(hSP, 'XData', T(v), 'YData', SP(v, sel));
                set(hOP, 'XData', T(v), 'YData', OP(v, sel));
                set(hRead, 'String', sprintf('t = %.1f     PV = %.4g     SP = %.4g     OP = %.2f %%', ...
                    t, row(sel, 1), row(sel, 2), row(sel, 3)));
                set(hMode, 'String', loops{sel}.getMode());
                drawnow limitrate
            end
        catch ME
            status(['Read error: ' ME.message]);
        end
    end

    function stepLogic(t)
        if ~ST.active, return, end
        L = loops{ST.loop};
        el = t - ST.t0;
        if ST.phase == 1 && el >= ST.hold
            if ST.back
                writeStep(L, ST.base);
                ST.phase = 2; ST.t0 = t;
                set(hStep, 'String', sprintf('Step test on %s: returned to %.4g, holding ...', L.name, ST.base));
            else
                finishStep();
            end
        elseif ST.phase == 2 && el >= ST.hold
            finishStep();
        elseif ST.phase == 1
            set(hStep, 'String', sprintf('Step test on %s: %.0f of %.0f time units', L.name, el, ST.hold));
        end
    end

    function writeStep(L, v)
        if ST.type == 1, L.setOP(v); else, L.setSP(v); end
    end

    function startStep()
        if ST.active, status('A step test is already running.'); return, end
        if isempty(T), status('No data yet - wait a moment.'); return, end
        sz = str2double(get(edSize, 'String')); hd = str2double(get(edHold, 'String'));
        if isnan(sz) || isnan(hd) || hd <= 0, status('Enter a step size and a hold time.'); return, end
        L = loops{sel}; v = L.read();
        ST.loop = sel; ST.type = get(popStep, 'Value'); ST.size = sz; ST.hold = hd;
        ST.back = get(chkBack, 'Value') == 1;
        if ST.type == 1
            L.setMode('Manual'); ST.base = v(3);
        else
            L.setMode('Auto');   ST.base = v(2);
        end
        ST.i0 = max(1, numel(T) - 20);               % keep ~20 samples before the step
        ST.t0 = T(end); ST.phase = 1; ST.active = true;
        writeStep(L, ST.base + sz);
        status(sprintf('Step test started on %s (%+g).', L.name, sz));
    end

    function finishStep()
        ST.active = false; ST.phase = 0;
        L = loops{ST.loop}; idx = ST.i0:numel(T);
        kinds = {'OPstep', 'SPstep'};
        tb = table(T(idx), PV(idx, ST.loop), SP(idx, ST.loop), OP(idx, ST.loop), ...
            'VariableNames', {'Time', 'PV', 'SP', 'OP'});
        fn = fullfile('data', sprintf('steptest_%s_%s_%s.csv', ...
            matlab.lang.makeValidName(L.name), kinds{ST.type}, datestr(now, 'yyyymmdd_HHMMSS')));
        writetable(tb, fn);
        set(hStep, 'String', ['Step test finished. Saved ' fn]);
        status(['Saved ' fn]);
    end

    function cancelStep()
        if ST.active
            writeStep(loops{ST.loop}, ST.base);
            ST.active = false; ST.phase = 0;
            set(hStep, 'String', 'Step test cancelled (value returned to start).');
        end
    end

    function setModeSel(m)
        loops{sel}.setMode(m);
        status(sprintf('%s set to %s.', names{sel}, upper(m)));
    end

    function sendSP()
        v = str2double(get(edSP, 'String'));
        if isnan(v), status('Type a setpoint first.'); return, end
        loops{sel}.setSP(v); status(sprintf('%s: SP = %g sent.', names{sel}, v));
    end

    function sendOP()
        v = str2double(get(edOP, 'String'));
        if isnan(v), status('Type an output (%) first.'); return, end
        loops{sel}.setOP(v); status(sprintf('%s: OP = %g %% sent (acts only in MANUAL).', names{sel}, v));
    end

    function readTuning()
        k = loops{sel}.getTuning();
        set(edKc, 'String', num2str(k(1))); set(edTi, 'String', num2str(k(2))); set(edTd, 'String', num2str(k(3)));
        if any(isnan(k(1:2)))
            status('Tuning could not be read for this loop - run hysys_probe to check property names.');
        else
            status(sprintf('%s tuning: Kc = %g, Ti = %g, Td = %g', names{sel}, k(1), k(2), k(3)));
        end
    end

    function applyTuning()
        old = loops{sel}.getTuning();
        new = [str2double(get(edKc, 'String')) str2double(get(edTi, 'String')) str2double(get(edTd, 'String'))];
        loops{sel}.setTuning(new(1), new(2), new(3));
        now2 = loops{sel}.getTuning();
        fid = fopen(fullfile('data', 'tuning_log.csv'), 'a');
        if fid > 0
            fprintf(fid, '%s,%s,%.6g,%.6g,%.6g,%.6g,%.6g,%.6g,%.6g\n', datestr(now, 31), names{sel}, ...
                simTime(), old(1), old(2), old(3), now2(1), now2(2), now2(3));
            fclose(fid);
        end
        readTuning();
        status(sprintf('%s tuning applied: Kc = %g, Ti = %g, Td = %g (logged in data/tuning_log.csv)', ...
            names{sel}, now2(1), now2(2), now2(3)));
    end

    function onSelect(~, ~)
        sel = get(popLoop, 'Value');
        set(hTitle, 'String', names{sel});
        set(edSP, 'String', ''); set(edOP, 'String', '');
        safe(@() readTuning());
    end

    function fn = saveAll()
        fn = '';
        if isempty(T), status('Nothing to save yet.'); return, end
        n = numel(T);
        tb = table(T(1:n), 'VariableNames', {'Time'});
        for i = 1:nL
            b = matlab.lang.makeValidName(names{i});
            tb.([b '_PV']) = PV(1:n, i);
            tb.([b '_SP']) = SP(1:n, i);
            tb.([b '_OP']) = OP(1:n, i);
        end
        fn = fullfile('data', sprintf('run_%s.csv', datestr(now, 'yyyymmdd_HHMMSS')));
        writetable(tb, fn);
        status(sprintf('Saved %d samples of %d loop(s) to %s', n, nL, fn));
    end

    function status(msg)
        if ishandle(fig), set(hStatus, 'String', msg); end
        fprintf('%s\n', msg);
    end

    function safe(f)
        try
            f();
        catch ME
            status(['Error: ' ME.message]);
        end
    end

    % ---- small helpers for building the window
    function h = txt(pos, str, varargin)
        h = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', 'Position', pos, ...
            'String', str, 'HorizontalAlignment', 'left', ...
            'BackgroundColor', get(fig, 'Color'), varargin{:});
    end
    function h = btn(pos, str, cb, varargin)
        h = uicontrol(fig, 'Style', 'pushbutton', 'Units', 'normalized', 'Position', pos, ...
            'String', str, 'Callback', cb, varargin{:});
    end
    function h = edt(pos, str)
        h = uicontrol(fig, 'Style', 'edit', 'Units', 'normalized', 'Position', pos, ...
            'String', str, 'BackgroundColor', 'w');
    end

    function onClose(~, ~)
        try, stop(tm); delete(tm); catch, end
        try, saveAll(); catch, end
        if ishandle(fig), delete(fig); end
    end
end


%% =====================================================================
%% hysys_connect
%% =====================================================================
function H = hysys_connect(caseName)
% HYSYS_CONNECT  Open an Aspen HYSYS dynamic case through COM.
%   H = hysys_connect('plant')   opens plant.hsc from the current folder.
%   H.App, H.Case, H.Integrator, H.Operations, H.Streams
%   H.OpSets : every operations collection to search for controllers -
%              the main flowsheet and the sub-flowsheet of every column
%              (in a column case the controllers sit inside the column).
% Same connection steps as the SCE 520 connectivity guide.

if nargin < 1 || isempty(caseName), caseName = 'plant'; end
[p, n, e] = fileparts(caseName);
if isempty(e), e = '.hsc'; end
if isempty(p), p = cd; end
fullName = fullfile(p, [n e]);
if ~exist(fullName, 'file')
    error('HYSYS case not found: %s\nPut the .hsc file in the MATLAB current folder.', fullName);
end

H.App  = actxserver('Hysys.Application');          % COM server
H.Case = H.App.SimulationCase.Open(fullName);       % open the case
H.Case.Visible = true;
H.Operations = H.Case.Flowsheet.Operations;         % unit operations, main flowsheet
H.Streams    = H.Case.Flowsheet.Streams;
H.Integrator = H.Case.Solver.Integrator;            % dynamic integrator
H.FileName   = fullName;

% operations collections to search: main flowsheet + every column sub-flowsheet
H.OpSets = {H.Operations};
H.OpSetNames = {'main flowsheet'};
names = H.Operations.Names;
if ischar(names), names = {names}; end
for k = 1:numel(names)
    try
        op = get(H.Operations, 'item', names{k});
        if ~contains(lower(char(op.TypeName)), 'column'), continue, end
        H.OpSets{end+1} = op.ColumnFlowsheet.Operations;   %#ok<AGROW>
        H.OpSetNames{end+1} = names{k};                    %#ok<AGROW>
    catch
        % not a column
    end
end
fprintf('Connected to HYSYS case: %s\n', fullName);
fprintf('Searching: %s\n', strjoin(H.OpSetNames, ', '));
end


%% =====================================================================
%% hysys_find_controllers
%% =====================================================================
function names = hysys_find_controllers(H)
% HYSYS_FIND_CONTROLLERS  Names of all control loops in the case.
%   Searches the main flowsheet and every column sub-flowsheet (H.OpSets).
%   Only the type name of each operation is checked, so the search is quick.

names = {};
for s = 1:numel(H.OpSets)
    ops = H.OpSets{s};
    opNames = ops.Names;
    if ischar(opNames), opNames = {opNames}; end
    for k = 1:numel(opNames)
        try
            op = get(ops, 'item', opNames{k});
            tn = lower(char(op.TypeName));          % e.g. 'pidfbcontrolop' for a PID controller
            if ~contains(tn, 'control') || contains(tn, 'valve'), continue, end
            if ~any(strcmp(names, opNames{k}))
                names{end+1} = opNames{k}; %#ok<AGROW>
            end
        catch
            % not a controller
        end
    end
end
fprintf('Found %d control loop(s): %s\n', numel(names), strjoin(names, ', '));
end


%% =====================================================================
%% hysys_loop
%% =====================================================================
function L = hysys_loop(H, name)
% HYSYS_LOOP  One HYSYS control loop behind a small, uniform interface.
%   L = hysys_loop(H, 'FIC-100')
%   v = L.read()            [PV SP OP]
%   m = L.getMode()         'Manual' / 'Auto' / ...
%   L.setMode('Manual')     or 'Auto'
%   L.setSP(value)          setpoint (controller in Auto)
%   L.setOP(value)          output in % (controller in Manual)
%   k = L.getTuning()       [Kc Ti Td]   (Ti, Td in minutes when HYSYS reports units)
%   L.setTuning(Kc, Ti, Td) NaN = leave unchanged
%
% All HYSYS property names are in this one file. If your HYSYS version uses
% a different name, add it to the candidate lists below (run hysys_probe to
% see the available names).

% find the controller in the main flowsheet or in a column sub-flowsheet
ctrl = [];
sets = {H.Operations};
if isfield(H, 'OpSets'), sets = H.OpSets; end
for s = 1:numel(sets)
    try
        ctrl = get(sets{s}, 'item', name);
        break
    catch
    end
end
if isempty(ctrl)
    error('Controller "%s" not found in the case.', name);
end
cand.Kc = {'Kc', 'Gain', 'KcValue'};
cand.Ti = {'Ti', 'IntegralTime', 'TiValue'};
cand.Td = {'Td', 'DerivativeTime', 'TdValue'};

L.name      = name;
L.ctrl      = ctrl;
L.read      = @readAll;
L.getMode   = @getMode;
L.setMode   = @setMode;
L.setSP     = @(v) set(ctrl, 'SPValue', v);
L.setOP     = @(v) set(ctrl, 'OPValue', v);
L.getTuning = @getTuning;
L.setTuning = @setTuning;
L.advance   = @(dt) [];          % HYSYS integrates by itself

    function v = readAll()
        v = [hysys_num(ctrl.PVValue) hysys_num(ctrl.SPValue) hysys_num(ctrl.OPValue)];
    end

    function m = getMode()
        m = get(ctrl, 'Mode');
        if ischar(m)
            m = regexprep(m, '^cm', '');
        elseif isnumeric(m)
            m = sprintf('mode %g', m);
        else
            m = char(m);
        end
    end

    function setMode(m)
        switch lower(m)
            case 'manual', set(ctrl, 'Mode', 'cmManual');
            case 'auto',   set(ctrl, 'Mode', 'cmAuto');
            otherwise,     error('Mode must be Manual or Auto');
        end
    end

    function k = getTuning()
        k = [readPar(cand.Kc, false) readPar(cand.Ti, true) readPar(cand.Td, true)];
    end

    function setTuning(Kc, Ti, Td)
        if ~isnan(Kc), writePar(cand.Kc, Kc, false); end
        if ~isnan(Ti), writePar(cand.Ti, Ti, true);  end
        if ~isnan(Td), writePar(cand.Td, Td, true);  end
    end

    function v = readPar(names, isTime)
        v = NaN;
        for i = 1:numel(names)
            try
                x = get(ctrl, names{i});
                if isnumeric(x)
                    v = double(x);
                elseif isTime
                    try, v = x.GetValue('minutes'); catch, v = double(x.Value); end
                else
                    v = double(x.Value);
                end
                if isempty(v), v = NaN; end
                v = v(1);
                if v <= -32766, v = 0; end   % HYSYS uses -32767 for "empty" (e.g. no derivative)
                return
            catch
            end
        end
    end

    function writePar(names, val, isTime)
        for i = 1:numel(names)
            try
                x = get(ctrl, names{i});
                if isnumeric(x)
                    set(ctrl, names{i}, val);
                elseif isTime
                    try, x.SetValue(val, 'minutes'); catch, x.Value = val; end
                else
                    x.Value = val;
                end
                return
            catch
            end
        end
        error('Could not write tuning parameter (%s). Run hysys_probe and check the property names.', names{1});
    end
end


%% =====================================================================
%% hysys_num
%% =====================================================================
function v = hysys_num(x)
% HYSYS_NUM  Convert a value returned by HYSYS COM to a double.
%   Plain numbers are returned as they are; HYSYS variable objects
%   (RealVariable) are read through their Value property.
if isnumeric(x) || islogical(x)
    v = double(x);
elseif ischar(x)
    v = str2double(x);
else
    v = double(x.Value);
end
if isempty(v), v = NaN; end
v = v(1);
end


%% =====================================================================
%% demo_loop
%% =====================================================================
function L = demo_loop(name, K, tau, sp0)
% DEMO_LOOP  Simulated control loop with the same interface as hysys_loop.
%   First-order process (gain K, time constant tau seconds) with a PI
%   controller. Lets the HMI be tried without HYSYS:  plant_hmi('demo')

pv = sp0; sp = sp0; op = sp0 / K; mode = 'Auto';
Kc = 1 / K; Ti = tau / 60; Td = 0; ePrev = 0;

L.name      = name;
L.read      = @() [pv sp op];
L.getMode   = @() mode;
L.setMode   = @setMode;
L.setSP     = @setSP;
L.setOP     = @setOP;
L.getTuning = @() [Kc Ti Td];
L.setTuning = @setTuning;
L.advance   = @advance;

    function setMode(m)
        if strcmpi(m, 'manual'), mode = 'Manual'; else, mode = 'Auto'; ePrev = sp - pv; end
    end
    function setSP(v), sp = v; end
    function setOP(v), op = min(100, max(0, v)); end
    function setTuning(a, b, c)
        if ~isnan(a), Kc = a; end
        if ~isnan(b), Ti = b; end
        if ~isnan(c), Td = c; end
    end
    function advance(dt)
        if strcmp(mode, 'Auto')
            e  = sp - pv;
            op = op + Kc * ((e - ePrev) + dt / (max(Ti, 1e-6) * 60) * e);
            op = min(100, max(0, op));
            ePrev = e;
        end
        pv = pv + dt / tau * (K * op - pv) + 0.02 * randn;
    end
end

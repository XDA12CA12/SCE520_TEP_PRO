%% run_all_figures.m
% Reproduces Figs. 6, 7, 8, 9 and 13 (and optionally 12) of
%   N. L. Ricker, "Decentralized control of the Tennessee Eastman Challenge
%   Process", J. Proc. Cont. 6(4), 205-221, 1996
% using the revised TE code (temexd_mod) and the Simulink models in temexd_mod.zip.
%
% HOW TO USE
%   1. Put this file in the SAME folder as the unzipped files of temexd_mod.zip
%      (MultiLoop_mode1.mdl, MultiLoop_mode3.mdl, TElib.mdl, temexd_mod.mexw64,
%      Mode_1_Init.m, Mode_3_Init.m, Mode1xInitial.mat, Mode3xInitial.mat).
%   2. Make that folder the MATLAB current folder and type:  run_all_figures
%   3. Wait (roughly 15-40 min; the Command Window shows progress). Figures are
%      saved as PNG + FIG in the sub-folder "results", plus all data in
%      results/all_results.mat. If one figure fails, the others still run and
%      the error is printed in red.
%
% The ORIGINAL .mdl files are never modified. The script makes a working
% copy TE_mode1_auto.slx (and TE_mode3_auto.slx if DO_FIG12 = true) in which:
%   * every setpoint Constant block and the Disturbances block is replaced by
%     a "From Workspace" block, so setpoints/disturbances can change in time;
%   * (Mode 3 copy only) the feed-saturation logic of Ricker's Eqs. (2)-(4)
%     is added - without it the Fig. 12 test shuts the plant down (~35 h,
%     low stripper level) because the D feed valve saturates.
%
% Requires MATLAB R2016b or newer (local functions in a script).

clear; clc; close all

% ---- SETTINGS --------------------------------------------------------------
DO_FIG12 = false;   % Fig. 12 needs extra feed-saturation blocks (Mode 3); off by default
% -----------------------------------------------------------------------------

outdir = fullfile(pwd,'results');
if ~exist(outdir,'dir'), mkdir(outdir); end
R = struct();

%% ---------------- MODE 1 model (Figs 6-9, 13) ----------------------------
[m1, SP1] = make_auto_model('MultiLoop_mode1','TE_mode1_auto',false);

% Base-case operating point used in the paper (Downs & Vogel base case).
% The shipped model uses Ricker's later "Mode 1" setpoints (2800 kPa, 65 %,
% 122.9 C), so we first move the plant to the paper's base case and let it
% settle; every base-case figure then starts from that steady state.
% yA = 55 and yAC = 59 are read from the setpoint (dashed) lines of Fig. 9b.
BASE = SP1;
BASE.press = 2705;  BASE.reacl = 75;  BASE.rtemp = 120.4;
BASE.yA    = 55;    BASE.yAC   = 59;
BASE.idv   = zeros(1,28);

xMode1 = fill_template(state_template(m1,SP1), load_xinit('Mode1xInitial.mat'));
fprintf('Settling at the paper base case (100 h)...\n');
r = run_case(m1, xMode1, BASE, {}, [], 100);
xBase = r.xFinal;
R.settle = r;

R.fig6 = try_case('Fig 6', @() run_case(m1, xBase, BASE, {'prod',2,0.85*22.89}, [], 50));
R.fig7 = try_case('Fig 7', @() run_case(m1, xBase, BASE, {'press',2,2645}, [], 50));
R.fig8 = try_case('Fig 8', @() run_case(m1, xBase, BASE, {'pctg',2,43.8}, [], 50));
R.fig9 = try_case('Fig 9', @() run_case(m1, xBase, BASE, ...
    {'rtemp',20,125.5; 'reacl',20,65; 'press',20,2850; ...
     'rtemp',30,128.5; 'reacl',30,55}, [8 0], 70));
R.fig13std = try_case('Fig 13 (standard)', @() run_case(m1, xBase, BASE, {}, [8 0; 13 0], 48));
% Loss of analysers = composition loops frozen (gain 0) -> all feed ratios
% stay at their initial values, as in the paper.
gcBlocks = {[m1 '/TE Plant/%G in product'], [m1 '/TE Plant/yA control'], [m1 '/TE Plant/yAC control']};
Kold = cell(1,3); gName = cell(1,3);
for k = 1:3, [gName{k}, Kold{k}] = set_gain(gcBlocks{k}, '0'); end
R.fig13noGC = try_case('Fig 13 (no analysers)', @() run_case(m1, xBase, BASE, {}, [8 0; 13 0], 48));
for k = 1:3, set_param(gcBlocks{k}, gName{k}, Kold{k}); end

%% ---------------- MODE 3 model (Fig 12, optional) -----------------------
R.fig12 = [];
if DO_FIG12
[m3, SP3] = make_auto_model('MultiLoop_mode3','TE_mode3_auto',true);
SP3.idv = zeros(1,28);
xMode3 = fill_template(state_template(m3,SP3), load_xinit('Mode3xInitial.mat'));
fprintf('Fig 12 ...\n');
% Pressure/level moved to the recommended 2850 kPa / 55 %, production target
% raised at t = 20 h (setpoint ~18 -> 22 m3/h, read from Fig. 12a),
% IDV(1) at t = 40 h, IDV(2) at t = 60 h.
R.fig12 = try_case('Fig 12', @() run_case(m3, xMode3, SP3, ...
    {'press',1,2850; 'reacl',1,55; 'prod',20,22}, [1 40; 2 60], 80));
end

save(fullfile(outdir,'all_results.mat'),'R','BASE','SP1');

%% ---------------- PLOTS (same panels as the paper) -----------------------
if ~isempty(R.fig6), paper_fig(R.fig6,  {'P','L','G','prod','A','D','E','C'}, ...
    'Fig. 6 - 15% step decrease in production setpoint at t = 2 h', fullfile(outdir,'Fig06')); end
if ~isempty(R.fig7), paper_fig(R.fig7,  {'P','L','G','prod','sepL','strL','B','purge'}, ...
    'Fig. 7 - reactor pressure setpoint 2705 -> 2645 kPa at t = 2 h', fullfile(outdir,'Fig07')); end
if ~isempty(R.fig8), paper_fig(R.fig8,  {'B','cost','G','prod'}, ...
    'Fig. 8 - %G setpoint 53.8 -> 43.8 at t = 2 h', fullfile(outdir,'Fig08')); end
if ~isempty(R.fig9), paper_fig(R.fig9,  {'T','L','G','prod','yA','P','yAC','purge','A','D','E','C'}, ...
    'Fig. 9 - IDV(8) + setpoint steps at t = 20 and 30 h', fullfile(outdir,'Fig09')); end
if ~isempty(R.fig12), paper_fig(R.fig12, {'P','G','purge','prod','yA','yAC','B','cost','A','D','E','C'}, ...
    'Fig. 12 - Mode 3 (90:10), max. production, IDV(1) at 40 h, IDV(2) at 60 h', fullfile(outdir,'Fig12')); end
if ~isempty(R.fig13std) && ~isempty(R.fig13noGC)
paper_fig([R.fig13std R.fig13noGC], {'P','L','G','prod','yA','yAC','B','purge'}, ...
    'Fig. 13 - IDV(8)+IDV(13): with analysers (solid) / without (dash-dot)', fullfile(outdir,'Fig13'), ...
    {'Standard','No analysers'});

fprintf('\nAverage operating cost, Fig 13: standard = %.0f $/h, no analysers = %.0f $/h\n', ...
    mean(R.fig13std.cost), mean(R.fig13noGC.cost));
fprintf('(paper: 188 $/h and 249 $/h)\n');
end
fprintf('Done. Results are in %s\n', outdir);


%% =========================================================================
%% LOCAL FUNCTIONS
%% =========================================================================
function [mdl, SP] = make_auto_model(src, mdl, addFeedLimit)
% Copy a model, replace setpoint constants by From Workspace blocks.
if bdIsLoaded(mdl), close_system(mdl,0); end
if exist([mdl '.slx'],'file'), delete([mdl '.slx']); end
if bdIsLoaded(src), close_system(src,0); end
load_system(src);                 % runs the PreLoadFcn (Mode_x_Init)
save_system(src, mdl);            % working copy; the original file is untouched
set_param(mdl,'StopFcn','');      % no TEplot pop-ups after every run
map = {'xmv5','prod'; 'xmv1','strl'; 'xmv2','sepl'; 'xmv3','reacl'; ...
       'xmv4','press'; 'xmv12','pctg'; 'xmv6','yA'; 'xmv7','yAC'; ...
       'xmv8','rtemp'; 'xmv9','recycle'; 'xmv10','steam'; 'xmv11','agit'; ...
       'Disturbances','idv'};
SP = struct();
for k = 1:size(map,1)
    blk = [mdl '/' map{k,1}];
    v = get_param(blk,'Value');
    SP.(map{k,2}) = evalin('base', v);          % keep the model's own value
    swap_to_fromws(blk, ['SPD_' map{k,2}]);
end
if addFeedLimit, add_feed_limit(mdl); end
save_system(mdl);
end

function swap_to_fromws(blk, var)
sys = get_param(blk,'Parent');
pos = get_param(blk,'Position');
ph  = get_param(blk,'PortHandles');
ln  = get_param(ph.Outport,'Line');
if ln == -1
    dst = [];
else
    dst = get_param(ln,'DstPortHandle');
    delete_line(ln);
end
delete_block(blk);
add_block('simulink/Sources/From Workspace', blk, 'Position', pos, ...
    'VariableName', var, 'Interpolate', 'off', ...
    'OutputAfterFinalValue', 'Holding final value', 'SampleTime', '0');
ph2 = get_param(blk,'PortHandles');
for d = dst(:)'
    add_line(sys, ph2.Outport, d, 'autorouting', 'on');
end
end

function add_feed_limit(mdl)
% Ricker (1996) Eqs. (2)-(4): estimate the max flow of each feed by linear
% extrapolation (only when its valve is > 50 %), convert it to a maximum
% production index Fmax,i = ymax,i / r_i, and limit Fp to the smallest one.
% A one-sample delay on Fmax avoids an algebraic loop (r2, r3 depend on Fp).
S = [mdl '/TE Plant'];
feeds = {'D','xmeas2','xmv1','r2'; 'E','xmeas3','xmv2','r3'; ...
         'A','xmeas1','xmv3','r1'; 'C','xmeas4','xmv4','r4'};
x0 = 1500; y0 = 1500;
add_block('simulink/Math Operations/MinMax', [S '/FL_min'], 'Function','min', ...
    'Inputs','5', 'Position',[x0+700 y0 x0+740 y0+400]);
sp  = get_param([S '/Sum'],'PortHandles');          % Sum = Fp before limiting
ln  = get_param(sp.Outport,'Line');
dst = get_param(ln,'DstPortHandle');
delete_line(ln);
mp = get_param([S '/FL_min'],'PortHandles');
add_line(S, sp.Outport, mp.Inport(1), 'autorouting','on');
for d = dst(:)', add_line(S, mp.Outport, d, 'autorouting','on'); end
for i = 1:4
    f = feeds(i,:); yy = y0 + (i-1)*110;
    nm = @(s) [S '/FL_' s '_' f{1}];
    add_block('simulink/Signal Routing/From', nm('y'), 'GotoTag', f{2}, 'Position',[x0 yy x0+60 yy+18]);
    add_block('simulink/Signal Routing/From', nm('u'), 'GotoTag', f{3}, 'Position',[x0 yy+25 x0+60 yy+43]);
    add_block('simulink/Signal Routing/From', nm('r'), 'GotoTag', f{4}, 'Position',[x0 yy+75 x0+60 yy+93]);
    add_block('simulink/Signal Routing/Mux',  nm('mux'), 'Inputs','3', 'Position',[x0+100 yy x0+105 yy+60]);
    add_block('simulink/User-Defined Functions/Fcn', nm('ymax'), 'Position',[x0+140 yy+15 x0+300 yy+45]);
    set_fcn_expr(nm('ymax'), '(u(2)>50)*100*u(1)/(u(2)+1e-6) + (u(2)<=50)*u(3)');
    add_block('simulink/Discrete/Unit Delay', nm('ud'), 'SampleTime','Ts_base', 'Position',[x0+140 yy+55 x0+175 yy+80]);
    set_ud_ic(nm('ud'), '1e6');
    add_block('simulink/Math Operations/Divide', nm('div'), 'Position',[x0+340 yy+20 x0+370 yy+90]);
    add_block('simulink/Discrete/Unit Delay', nm('fd'), 'SampleTime','Ts_base', 'Position',[x0+420 yy+40 x0+455 yy+65]);
    set_ud_ic(nm('fd'), '1e6');
    P = @(b) get_param(nm(b),'PortHandles');
    add_line(S, P('y').Outport,    P('mux').Inport(1), 'autorouting','on');
    add_line(S, P('u').Outport,    P('mux').Inport(2), 'autorouting','on');
    add_line(S, P('ud').Outport,   P('mux').Inport(3), 'autorouting','on');
    add_line(S, P('mux').Outport,  P('ymax').Inport(1),'autorouting','on');
    add_line(S, P('ymax').Outport, P('ud').Inport(1),  'autorouting','on');
    add_line(S, P('ymax').Outport, P('div').Inport(1), 'autorouting','on');
    add_line(S, P('r').Outport,    P('div').Inport(2), 'autorouting','on');
    add_line(S, P('div').Outport,  P('fd').Inport(1),  'autorouting','on');
    add_line(S, P('fd').Outport,   mp.Inport(i+1),     'autorouting','on');
end
end

function set_fcn_expr(blk, ex)
try, set_param(blk,'Expr',ex); catch, set_param(blk,'Expression',ex); end
end

function set_ud_ic(blk, v)
try, set_param(blk,'InitialCondition',v); catch, set_param(blk,'X0',v); end
end

function x = load_xinit(fname)
s = load(fname); x = s.xInitial;
end

function xT = state_template(mdl, SP)
% Zero-length run to get the exact state layout of the working copy.
set_sp_data(SP, {}, [], 1);
out = sim(mdl, 'StopTime','0.0005', 'LoadInitialState','off', ...
    'SaveFinalState','on', 'FinalStateName','xTmpl', 'SaveFormat','Structure', ...
    'ReturnWorkspaceOutputs','on');
xT = out.get('xTmpl');
end

function xT = fill_template(xT, xSrc)
% Copy state values block-by-block (matched by path without the model name).
key = @(s) regexprep(s, '^[^/]*/', '');
srcKeys = arrayfun(@(s) key(s.blockName), xSrc.signals, 'UniformOutput', false);
for k = 1:numel(xT.signals)
    j = find(strcmp(srcKeys, key(xT.signals(k).blockName)), 1);
    if ~isempty(j)
        xT.signals(k).values = xSrc.signals(j).values;
    else
        fprintf('  (new state kept at its initial value: %s)\n', xT.signals(k).blockName);
    end
end
end

function set_sp_data(SP, changes, idvOn, T)
% Build [time value] tables for every From Workspace block.
if isempty(idvOn), idvOn = zeros(0,2); end
f = fieldnames(SP);
for k = 1:numel(f)
    if strcmp(f{k},'idv'), continue; end
    tv = [0 SP.(f{k})];
    for c = 1:size(changes,1)
        if strcmp(changes{c,1}, f{k}), tv = [tv; changes{c,2} changes{c,3}]; end %#ok<AGROW>
    end
    tv = sortrows(tv,1);
    tv = [tv; max(T,tv(end,1))+1 tv(end,2)];
    assignin('base', ['SPD_' f{k}], tv);
end
% disturbances: idvOn = [IDV number, switch-on time; ...]
tt = unique([0; idvOn(:,2)]);
D = zeros(numel(tt), 28);
for i = 1:numel(tt)
    D(i,:) = SP.idv(:)';
    for k = 1:size(idvOn,1)
        if tt(i) >= idvOn(k,2), D(i, idvOn(k,1)) = 1; end
    end
end
D = [D; D(end,:)];
assignin('base','SPD_idv', [[tt; max(T,tt(end))+1] D]);
end

function r = run_case(mdl, x0, SP, changes, idvOn, T)
if isempty(idvOn), idvOn = zeros(0,2); end
set_sp_data(SP, changes, idvOn, T);
assignin('base','xStart',x0);
tic
out = sim(mdl, 'StopTime', num2str(T), 'LoadInitialState','on', 'InitialState','xStart', ...
    'SaveFinalState','on', 'FinalStateName','xFinal', 'SaveFormat','Structure', ...
    'ReturnWorkspaceOutputs','on');
r.t    = getv(out,'tout');
r.y    = getv(out,'simout');
r.u    = getv(out,'xmv');
r.cost = getv(out,'OpCost');
r.xFinal = out.get('xFinal');
r.cost = r.cost(:);
if isempty(r.t)
    if evalin('base','exist(''Ts_save'',''var'')'), Ts = evalin('base','Ts_save'); else, Ts = 0.01; end
    r.t = (0:size(r.y,1)-1)' * Ts;
end
r.t = r.t(:);
n = min([numel(r.t) size(r.y,1) size(r.u,1) numel(r.cost)]);
r.t = r.t(1:n); r.y = r.y(1:n,:); r.u = r.u(1:n,:); r.cost = r.cost(1:n);
fprintf('   simulated %g h in %.0f s (end t = %.2f h)\n', T, toc, r.t(end));
if r.t(end) < T - 0.05
    warning('Run stopped early at t = %.2f h (plant shutdown?) - check the Command Window.', r.t(end));
end
end

function v = getv(out, name)
% To Workspace data as a plain array, whatever the save format.
try, v = out.get(name); catch, v = []; end
if isa(v,'timeseries'), v = squeeze(v.Data);
elseif isstruct(v), v = v.signals.values;
end
end

function r = try_case(name, f)
% Run one case; on error report it and continue with the next figure.
fprintf('%s ...\n', name);
try
    r = f();
catch ME
    fprintf(2, '   %s FAILED: %s\n', name, ME.message);
    r = [];
end
end

function [pname, old] = set_gain(blk, newVal)
% Set the proportional gain of a TElib PI block, whatever its mask
% parameter is called (Kc, K, Gain ...). Returns the name and old value.
names = get_param(blk, 'MaskNames');
cand  = {'Kc','K','Gain','Kp'};
pname = '';
for i = 1:numel(cand)
    j = find(strcmpi(names, cand{i}), 1);
    if ~isempty(j), pname = names{j}; break, end
end
if isempty(pname)
    j = find(strncmpi(names, 'k', 1), 1);
    if isempty(j), error('No gain parameter found in %s (mask: %s)', blk, strjoin(names, ', ')); end
    pname = names{j};
end
old = get_param(blk, pname);
set_param(blk, pname, newVal);
fprintf('   %s: %s %s -> %s\n', blk, pname, old, newVal);
end

function [v, lab] = series(r, key)
y = r.y; u = r.u;
switch key
    case 'P',     v = y(:,7);   lab = 'Reactor Pressure [kPa]';
    case 'L',     v = y(:,8);   lab = 'Reactor Level [%]';
    case 'G',     v = y(:,40);  lab = 'G in Product [%]';
    case 'prod',  v = y(:,17);  lab = 'Production [m^3/h]';
    case 'T',     v = y(:,9);   lab = 'Reactor Temp [C]';
    case 'sepL',  v = y(:,12);  lab = 'Separator Level [%]';
    case 'strL',  v = y(:,15);  lab = 'Stripper Level [%]';
    case 'B',     v = y(:,30);  lab = 'B in Purge [%]';
    case 'yA',    v = 100*y(:,23)./(y(:,23)+y(:,25)); lab = 'A/(A+C) in Feed [%]';
    case 'yAC',   v = y(:,23)+y(:,25);                lab = 'A+C in Feed [%]';
    case 'A',     v = u(:,3);   lab = 'A feed [%]';
    case 'D',     v = u(:,1);   lab = 'D feed [%]';
    case 'E',     v = u(:,2);   lab = 'E feed [%]';
    case 'C',     v = u(:,4);   lab = 'C feed [%]';
    case 'purge', v = u(:,6);   lab = 'Purge Valve [%]';
    case 'cost',  v = r.cost;   lab = 'Operating Cost [$/h]';
end
end

function paper_fig(runs, panels, ttl, fname, legendNames)
if nargin < 5, legendNames = {}; end
n = numel(panels); rows = ceil(n/2);
fh = figure('Color','w','Position',[50 50 900 230*rows]);
styles = {'-','-.'};
for i = 1:n
    subplot(rows,2,i); hold on; box on; grid on
    for j = 1:numel(runs)
        [v, lab] = series(runs(j), panels{i});
        plot(runs(j).t, v, styles{min(j,2)}, 'LineWidth', 0.8);
    end
    title(lab, 'FontWeight','normal');
    if i > n-2, xlabel('Time (h)'); end
    if i == 1 && ~isempty(legendNames), legend(legendNames,'Location','best'); end
end
if exist('sgtitle','file'), sgtitle(ttl); else, annotation('textbox',[0 .96 1 .04],'String',ttl,'EdgeColor','none','HorizontalAlignment','center'); end
saveas(fh, [fname '.png']); savefig(fh, [fname '.fig']);
end

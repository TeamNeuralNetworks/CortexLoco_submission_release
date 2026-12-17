%% CSP_FIG6F_KINEMATIC_EV_VS_LAG (formerly script37_kin_lag_map_all_significant_by_track.m) -- Kinematics lag vs held-out EV, one dot per significant neuron x angle pair, by amplitude-tracking status
%
% POPULATION
%   Every PLS2-kinematics predictor neuron (>=1 significant joint angle,
%   PLS2_kin_sig_by_behavior), and every one of its significant angles is a
%   dot. Runway: rows 1:109, Ladder: rows 110:end (same convention as script12/31/32).
%
% TRACK+ / TRACK- DEFINITION (pair-level, as in the paper's Fig 6e top panel)
%   A dot is track+ iff THAT (neuron, angle) pair has a significant, positive
%   real-vs-predicted step-amplitude correlation (p<0.05, r>0), read from
%   <kinematics_run>/tables/kinematic_step_amplitude_pairs.tsv. Display is
%   inverted on purpose (agreed 2026-10-05): track- pairs are filled, track+
%   pairs are open circles. Pairs too few steps to test count as track-.
%
% DATA SOURCE
%   Ref_table: newest Ref_table_*.mat under csp_paths().runsRoot.
%   Amplitude tracking: <kinematics_run>/tables/kinematic_step_amplitude_pairs.tsv.
%   <kinematics_run> = 20260928_115738_kinematics_n2000 (settings_profile=legacy_cleanup_v2).
%
% OUTPUTS (figures/)
%   fig6fa_kin_lag_map_all_significant_by_track.pdf/.png
%       2 panels (Runway, Ladder): lag (ms) vs held-out EV (%), filled=track+,
%       open=track-, coloured by joint angle.
%       Each panel also carries an upper-right inset: mean +/- SEM of lag (x) and
%       held-out EV (y) per angle x track status over ALL its significant pairs
%       (not just each neuron's best angle), circle area proportional to the
%       number of pairs averaged (same rule as script11/31/32).
%   fig6f_kin_pairs_by_track_summary.tsv
%       one row per significant (neuron, task, angle) pair.
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end
style = csp_figure_style();

p = csp_paths();
T = local_load_latest_ref_table(p.runsRoot);

%% sanity check -- Runway/Ladder are contiguous blocks in this row order (same as script12/31/32)
assert(all(strcmp(T.Behavior(1:109), 'Catwalk')) && all(strcmp(T.Behavior(110:end), 'Ladder')), ...
    'csp_fig6f_kinematic_ev_vs_lag:rowOrderChanged', ...
    'Expected rows 1:109 = Catwalk and 110:end = Ladder; row order has changed.');

labels = {'right ankle', 'right knee', 'right hip', 'left ankle', 'left knee', 'left hip'};
colors = [
    0.0000 0.4510 0.7020   % right ankle  #0073B3
    0.0000 0.7255 0.8510   % right knee   #00B9D9
    0.5294 0.8863 0.9255   % right hip    #87E2EC
    0.8510 0.4000 0.0000   % left ankle   #D96600
    0.9922 0.6863 0.4196   % left knee    #FDAF6B
    0.9647 0.8667 0.7804   % left hip     #F6DDC7
    ];
taskSpecs = struct('label', {'Runway', 'Ladder'}, 'rows', {1:109, 110:height(T)});
significanceAlpha = 0.05;

%% ===================================================================
%% one row per significant (neuron, task, angle) pair: lag and held-out EV
%% ===================================================================
pairT = table(cell(0,1), zeros(0,1), cell(0,1), cell(0,1), zeros(0,1), zeros(0,1), ...
    'VariableNames', {'dataset_id', 'cluster_id', 'task', 'channel', 'ev_percent', 'lag_ms'});
neuronMouse = {}; neuronRecording = []; neuronBehavior = {};
for t = 1:numel(taskSpecs)
    rows = taskSpecs(t).rows;
    for i = rows(:)'
        kinSig = logical(T.PLS2_kin_sig_by_behavior{i});
        if ~any(kinSig); continue; end
        kinLag = T.PLS2_kin_lag_ms_by_behavior{i};
        kinScore = T.PLS2_kin_score_by_behavior{i};
        for c = reshape(find(kinSig), 1, [])
            pairT(end+1, :) = {'', T.Cluster_ID(i), taskSpecs(t).label, labels{c}, kinScore(c), kinLag(c)}; %#ok<AGROW>
            neuronMouse{end+1, 1} = T.Mouse{i}; %#ok<AGROW>
            neuronRecording(end+1, 1) = T.Recording(i); %#ok<AGROW>
            neuronBehavior{end+1, 1} = T.Behavior{i}; %#ok<AGROW>
        end
    end
end
%% join each pair onto its real dataset_id via the recording registry (same join as script32)
registry = csp_list_datasets();
for r = 1:height(registry)
    legacyRecording = csp_legacy_recording_number(registry.recording_id{r});
    condLabel = csp_legacy_condition_label(registry.condition{r});
    match = strcmp(string(neuronMouse), string(registry.mouse_id{r})) & ...
        neuronRecording == legacyRecording & strcmpi(string(neuronBehavior), condLabel);
    pairT.dataset_id(match) = registry.dataset_id(r);
end
unmatched = cellfun(@isempty, pairT.dataset_id);
if any(unmatched)
    warning('csp_fig6f_kinematic_ev_vs_lag:unmatchedRows', '%d pairs could not be matched to a dataset_id -- dropped.', nnz(unmatched));
end
pairT = pairT(~unmatched, :);

%% ===================================================================
%% neuron-level track+ / track- (broad: any significant angle tracks)
%% ===================================================================
kinRunTablesRoot = fullfile(p.runsRoot, '20260928_115738_kinematics_n2000', 'tables');
pairsTsv = fullfile(kinRunTablesRoot, 'kinematic_step_amplitude_pairs.tsv');
if ~isfile(pairsTsv)
    error('csp_fig6f_kinematic_ev_vs_lag:noPairsTable', ...
        'Expected kinematic_step_amplitude_pairs.tsv not found: %s', pairsTsv);
end
amplitudePairs = readtable(pairsTsv, 'FileType', 'text', 'Delimiter', '\t', 'TextType', 'string');

channelPrefix = containers.Map(labels, {'right_ankle', 'right_knee', 'right_hip', 'left_ankle', 'left_knee', 'left_hip'});
pairT.track_status = repmat({'track-'}, height(pairT), 1);
for k = 1:height(pairT)
    rows = amplitudePairs.dataset_id == pairT.dataset_id(k) & amplitudePairs.cluster_id == pairT.cluster_id(k) & ...
        startsWith(amplitudePairs.behaviour, channelPrefix(pairT.channel{k}));
    if any(rows) && amplitudePairs.p_value(find(rows, 1)) < significanceAlpha && amplitudePairs.r(find(rows, 1)) > 0
        pairT.track_status{k} = 'track+';
    end
end

outTsv = fullfile(figDir, 'fig6f_kin_pairs_by_track_summary.tsv');
writetable(pairT, outTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('Saved: %s\n', outTsv);

%% counts for the figure title and console
for t = 1:numel(taskSpecs)
    inTask = strcmp(pairT.task, taskSpecs(t).label);
    nNeurons = numel(unique(strcat(pairT.dataset_id(inTask), '#', string(pairT.cluster_id(inTask)))));
    nPlus = nnz(inTask & strcmp(pairT.track_status, 'track+'));
    nMinus = nnz(inTask & strcmp(pairT.track_status, 'track-'));
    fprintf('%s: %d neurons, %d significant pairs (track+ pairs %d, track- pairs %d)\n', ...
        taskSpecs(t).label, nNeurons, nnz(inTask), nPlus, nMinus);
end

%% ===================================================================
%% FIGURE 37a: lag vs held-out EV, one dot per significant pair, runway | ladder
%% ===================================================================
fig = csp_new_figure(style, 'Kinematics lag vs EV, all significant pairs, by track status', 'double', 0.5);
tl = tiledlayout(fig, 1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
for t = 1:numel(taskSpecs)
    ax = nexttile(tl, t);
    hold(ax, 'on');
    xline(ax, 0, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);
    inTask = strcmp(pairT.task, taskSpecs(t).label);
    for c = 1:6
        inCh = inTask & strcmp(pairT.channel, labels{c});
        inPlus = inCh & strcmp(pairT.track_status, 'track-');
        inMinus = inCh & strcmp(pairT.track_status, 'track+');
        scatter(ax, pairT.lag_ms(inPlus), pairT.ev_percent(inPlus), 30, colors(c, :), 'filled', ...
            'MarkerFaceAlpha', style.significant_alpha, 'MarkerEdgeColor', 'none');
        scatter(ax, pairT.lag_ms(inMinus), pairT.ev_percent(inMinus), 30, colors(c, :), ...
            'MarkerFaceColor', 'none', 'MarkerEdgeColor', colors(c, :), 'LineWidth', 1.1);
    end
    xlim(ax, [-400, 400]);
    ylim(ax, [-5, 45]);
    axesByTask(t) = ax; %#ok<SAGROW>   % kept so the insets can be drawn after the legend has fixed the layout
    xlabel(ax, 'Lag (ms)      \leftarrow neuron leads      neuron follows \rightarrow', 'FontSize', style.font_size - 1);
    ylabel(ax, 'Held-out EV (%)', 'FontSize', style.font_size);
    nNeurons = numel(unique(strcat(pairT.dataset_id(inTask), '#', string(pairT.cluster_id(inTask)))));
    title(ax, sprintf('%s -- %d neurons, %d pairs', taskSpecs(t).label, nNeurons, nnz(inTask)), ...
        'FontSize', style.title_font_size);
    box(ax, 'off');
    hold(ax, 'off');
end

%% legend (right of the Ladder panel): angle colour, filled = track+, open = track-
hold(ax, 'on');
hC = gobjects(1, 6);
for c = 1:6
    hC(c) = scatter(ax, NaN, NaN, 28, colors(c, :), 'filled');
end
hPlus = scatter(ax, NaN, NaN, 28, [0.3 0.3 0.3], 'filled');
hMinus = scatter(ax, NaN, NaN, 28, [0.3 0.3 0.3], 'MarkerFaceColor', 'none', 'MarkerEdgeColor', [0.3 0.3 0.3]);
legend(ax, [hC, hPlus, hMinus], [labels, {'track- pair (filled)', 'track+ pair (open)'}], ...
    'Location', 'eastoutside', 'Box', 'off', 'FontSize', style.font_size - 3);    % outside: the inset now occupies the upper-right corner

%% insets: mean +/- SEM of lag and EV per angle x track status, marker area proportional to n pairs
% drawn last, once the legend has fixed the panels' final positions
for t = 1:numel(taskSpecs)
    inTask = strcmp(pairT.task, taskSpecs(t).label);
    local_draw_mean_inset(fig, axesByTask(t), pairT(inTask, :), labels, colors, style);
end

outPathPdf = fullfile(figDir, 'fig6fa_kin_lag_map_all_significant_by_track.pdf');
exportgraphics(fig, outPathPdf, 'ContentType', 'vector');
fprintf('Saved: %s\n', outPathPdf);
outPathPng = fullfile(figDir, 'fig6fa_kin_lag_map_all_significant_by_track.png');
exportgraphics(fig, outPathPng, 'Resolution', 200);
fprintf('Saved: %s\n', outPathPng);
close(fig);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_DRAW_MEAN_INSET Per angle x track status mean +/- SEM (lag, EV) over ALL significant pairs, marker area proportional to n (same rule as script11/31/32).
function local_draw_mean_inset(figHandle, ax, taskPairs, labels, colors, style)
    %% place a small axes in the upper-right corner of the main panel
    drawnow;    % let tiledlayout settle so ax.Position is final
    axPos = ax.Position;
    insetAx = axes(figHandle, 'Position', ...
        [axPos(1) + 0.62*axPos(3), axPos(2) + 0.55*axPos(4), 0.35*axPos(3), 0.4*axPos(4)]);
    hold(insetAx, 'on');

    %% count the pairs behind each (angle, track status) point
    statuses = {'track-', 'track+'};    % track- drawn filled, track+ open (as in the main panel)
    cellN = zeros(numel(labels), 2);
    for c = 1:numel(labels)
        for s = 1:2
            cellN(c, s) = nnz(strcmp(taskPairs.channel, labels{c}) & strcmp(taskPairs.track_status, statuses{s}));
        end
    end
    nMaxInset = max(cellN(:));

    %% one mean +/- SEM cross per cell, circle area proportional to n
    for c = 1:numel(labels)
        for s = 1:2
            n = cellN(c, s);
            if n == 0; continue; end
            inCell = strcmp(taskPairs.channel, labels{c}) & strcmp(taskPairs.track_status, statuses{s});
            mLag = mean(taskPairs.lag_ms(inCell));      seLag = std(taskPairs.lag_ms(inCell)) / sqrt(n);
            mEv = mean(taskPairs.ev_percent(inCell));   seEv = std(taskPairs.ev_percent(inCell)) / sqrt(n);
            if s == 1; face = colors(c, :); else; face = 'none'; end
            errorbar(insetAx, mLag, mEv, seEv, seEv, seLag, seLag, 'o', 'Color', colors(c, :), ...
                'MarkerFaceColor', face, 'LineWidth', 1.1, 'CapSize', 3, ...
                'MarkerSize', local_marker_size(n, nMaxInset));
        end
    end

    %% reference line at lag = 0, small fonts, boxed like script11/31/32
    xline(insetAx, 0, '--', 'Color', [0.6 0.6 0.6]);
    set(insetAx, 'FontSize', style.font_size - 3);
    box(insetAx, 'on');
    hold(insetAx, 'off');
end

%% LOCAL_MARKER_SIZE Errorbar marker diameter scaled so circle AREA is proportional to n (3-9 pt range).
function sz = local_marker_size(n, nMax)
    sizeMin = 3; sizeMax = 9;
    if nMax == 0
        sz = sizeMin;
    else
        sz = sizeMin + (sizeMax - sizeMin) * sqrt(n / nMax);
    end
end

%% LOCAL_LOAD_LATEST_REF_TABLE Newest Ref_table_*.mat across every runs/*/tables/ folder (excludes any 'TO DELETE' archive).
function T = local_load_latest_ref_table(runsRoot)
    copies = dir(fullfile(char(runsRoot), '*', 'tables', 'Ref_table_*.mat'));
    copies = copies(~contains({copies.folder}, 'TO DELETE'));
    if isempty(copies)
        error('csp_fig6f_kinematic_ev_vs_lag:noRefTable', ...
            'No Ref_table_*.mat found under %s.', runsRoot);
    end
    [~, order] = sort({copies.name});
    newest = fullfile(copies(order(end)).folder, copies(order(end)).name);
    fprintf('Loading reference table: %s\n', newest);
    loaded = load(newest, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end

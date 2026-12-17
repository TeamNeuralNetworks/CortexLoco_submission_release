%% CSP_FIG5H_EVENT_KERNEL_UNIQUE_R2_VS_LAG (formerly script11_event_kernel_max_channel_r2_filtered.m) -- Event-kernel max-channel R^2 roster, WITH the window + full-model filters applied
%
% DATA SOURCE
%   Same run script10 reads from: the newest runs/<run_id>/ under
%   csp_paths().runsRoot whose manifest.txt declares 'event_kernel' among its
%   analyses. No refit -- reads the already-saved per-dataset results.mat.
%
% OUTPUTS (written next to this script, in figures/ -- script10's own
% fig10a/fig10b are NOT touched)
%   fig5ha_event_kernel_max_channel_r2_runway_filtered.pdf
%   fig5hb_event_kernel_max_channel_r2_ladder_filtered.pdf
%
% Author: Matilde Cordero-Erausquin

%% setup: put the project's own layered codebase on the path
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

%% find the run to read from, and check it really is the positioned model
p = csp_paths();
runDir = local_find_latest_event_kernel_run(p.runsRoot);
fprintf('Reading event-kernel results from: %s\n', runDir);

style = csp_figure_style();

%% one figure per condition
conditions = struct('token', {'runway', 'ladder'}, 'label', {'Runway', 'Ladder'}, ...
    'outfile', {'fig5ha_event_kernel_max_channel_r2_runway_filtered.pdf', ...
                'fig5hb_event_kernel_max_channel_r2_ladder_filtered.pdf'});

for c = 1:numel(conditions)
    cond = conditions(c);
    R = local_load_condition_results(runDir, cond.token);
    fig = local_draw_max_channel_figure(R, cond.label, style);
    outPath = fullfile(figDir, cond.outfile);
    exportgraphics(fig, outPath, 'ContentType', 'vector', 'BackgroundColor', 'white');
    fprintf('Saved: %s\n', outPath);
    close(fig);
end

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_FIND_LATEST_EVENT_KERNEL_RUN Newest runs/<run_id> whose manifest lists 'event_kernel'.
function runDir = local_find_latest_event_kernel_run(runsRoot)
    entries = dir(char(runsRoot));
    entries = entries([entries.isdir]);
    names = {entries.name};
    names = names(~ismember(names, {'.', '..', 'group'}));

    candidates = {};
    for i = 1:numel(names)
        manifestPath = fullfile(char(runsRoot), names{i}, 'manifest.txt');
        if ~isfile(manifestPath); continue; end
        manifestText = fileread(manifestPath);
        tok = regexp(manifestText, 'analyses:\s*(.*)', 'tokens', 'once');
        if ~isempty(tok) && any(contains(strsplit(tok{1}, {'+', ',', ' '}), 'event_kernel'))
            candidates{end+1} = names{i}; %#ok<AGROW>
        end
    end
    if isempty(candidates)
        error('csp_fig5h_event_kernel_unique_r2_vs_lag:noRun', ...
            'No run under %s has ''event_kernel'' among its manifest analyses.', runsRoot);
    end
    %% walk the candidates newest-first and keep the first GAIT-EVENT run
    % (this figure is about the four step-onset channels, not the kinematics
    % joint-angle event-kernel, which is also an 'event_kernel' run)
    [~, order] = sort(candidates);
    order = fliplr(order);    % newest (largest timestamp) first
    for k = 1:numel(order)
        candidateDir = fullfile(char(runsRoot), candidates{order(k)});
        if local_run_has_gait_events(candidateDir)
            runDir = candidateDir;
            return
        end
        fprintf('NOTE: skipping %s (event-kernel channels are not gait events)\n', candidateDir);
    end
    error('csp_fig5h_event_kernel_unique_r2_vs_lag:noGaitRun', ...
        'No run under %s holds a gait-event event-kernel fit.', runsRoot);
end

%% LOCAL_RUN_HAS_GAIT_EVENTS True when a run's event-kernel channels are step events, not joint angles.
function tf = local_run_has_gait_events(runDir)
    tf = false;
    kernelRoot = fullfile(runDir, 'data', 'event_kernel');
    if ~isfolder(kernelRoot); return; end

    %% read the channel labels from the first dataset's saved results
    available = dir(kernelRoot);
    available = {available([available.isdir]).name};
    available = available(~ismember(available, {'.', '..'}));
    if isempty(available); return; end
    try
        dsDir = fullfile(kernelRoot, available{1});
        paramsId = local_only_subfolder(dsDir);
        results = csp_load_artifact(fullfile(dsDir, paramsId, 'results.mat'), ...
            csp_results_schema('event_kernel'));
    catch
        return    % unreadable or ambiguous run: not usable here
    end

    %% a kinematics kernel is labelled by joint angle (ankle/knee/hip)
    tf = ~any(contains(lower(string(results.behaviours)), ["ankle", "knee", "hip"]));
end

%% LOCAL_LOAD_CONDITION_RESULTS Every positioned event-kernel Results struct for one condition's datasets.
function R = local_load_condition_results(runDir, conditionToken)
    kernelRoot = fullfile(runDir, 'data', 'event_kernel');
    if ~isfolder(kernelRoot)
        error('csp_fig5h_event_kernel_unique_r2_vs_lag:noKernelData', ...
            '%s has no data/event_kernel folder.', runDir);
    end

    available = dir(kernelRoot);
    available = {available([available.isdir]).name};
    available = available(~ismember(available, {'.', '..'}));

    wanted = csp_list_datasets(conditionToken).dataset_id';
    datasetIds = intersect(wanted, available, 'stable');
    missing = setdiff(wanted, available);
    if ~isempty(missing)
        fprintf('NOTE: %s has no event-kernel results for %d %s dataset(s): %s\n', ...
            runDir, numel(missing), conditionToken, strjoin(missing, ', '));
    end
    if isempty(datasetIds)
        error('csp_fig5h_event_kernel_unique_r2_vs_lag:noDatasets', ...
            'No %s dataset has event-kernel results under %s.', conditionToken, kernelRoot);
    end

    R = cell(1, numel(datasetIds));
    for d = 1:numel(datasetIds)
        dsDir = fullfile(kernelRoot, datasetIds{d});
        paramsId = local_only_subfolder(dsDir);
        artifactPath = fullfile(dsDir, paramsId, 'results.mat');
        results = csp_load_artifact(artifactPath, csp_results_schema('event_kernel'));
        if ~strcmp(results.window_mode, 'positioned')
            error('csp_fig5h_event_kernel_unique_r2_vs_lag:notPositioned', ...
                ['%s was fit with window_mode = ''%s'', not ''positioned''. This figure is ' ...
                 'specifically about the PLS-onset-positioned event-kernel model.'], ...
                artifactPath, results.window_mode);
        end
        R{d} = results;
    end
end

%% LOCAL_ONLY_SUBFOLDER The single parameter-run folder under one dataset's analysis directory.
function name = local_only_subfolder(analysisDir)
    d = dir(analysisDir);
    names = {d([d.isdir]).name};
    names = names(~ismember(names, {'.', '..'}));
    if numel(names) ~= 1
        error('csp_fig5h_event_kernel_unique_r2_vs_lag:ambiguousParams', ...
            '%s holds %d parameter run(s); expected exactly one.', analysisDir, numel(names));
    end
    name = names{1};
end

%% LOCAL_DRAW_MAX_CHANNEL_FIGURE One marker per STRICTLY-significant neuron: its maximal-unique-R^2 event.
function figHandle = local_draw_max_channel_figure(R, conditionLabel, style)
    behaviours = R{1}.behaviours;
    colors = csp_behaviour_colors(behaviours, style);

    [tap, ev, behIdx, nShown, nTotal] = local_max_channel_per_neuron(R);

    figHandle = csp_new_figure(style, sprintf('Event kernel max-channel R^2 filtered (%s)', conditionLabel), 6, 7/6);
    tl = tiledlayout(figHandle, 1, 1, 'Padding', 'compact');
    ax = nexttile(tl);
    hold(ax, 'on');
    xline(ax, 0, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);

    markerSize = 24;
    for b = 1:numel(behaviours)
        inB = behIdx == b;
        if ~any(inB); continue; end
        scatter(ax, tap(inB), ev(inB), markerSize, colors(b, :), ...
            'filled', 'MarkerFaceAlpha', style.significant_alpha);
    end

    xlabel(ax, 'Peak tap (ms)');
    ylabel(ax, 'Unique R^2 (max-contribution event)');
    box(ax, 'off');

    handles = local_filled_legend(ax, behaviours, colors, style);
    legend(ax, handles, behaviours, 'Location', 'eastoutside', 'Box', 'off', 'Interpreter', 'none');

    %% inset: per-event mean +/- SEM, marker area proportional to n
    local_draw_mean_inset(figHandle, ax, tap, ev, behIdx, colors, style);

    title(ax, {sprintf('%s -- %d datasets pooled', conditionLabel, numel(R)), ...
        sprintf('%d/%d neurons, window-valid & full-model sig.', nShown, nTotal), ...
        'marker = max unique-R^2 event'}, ...
        'Interpreter', 'none', 'FontSize', style.font_size - 1);
end

%% LOCAL_MAX_CHANNEL_PER_NEURON For every STRICTLY-shown neuron (window-valid AND whole-model
%% significant, matching csp_fig5g_event_kernel_predictor_event.m / report_values.tsv's
%% kernel_n_coupled convention), its strongest significant channel's tap, unique R^2, and channel
%% index. Differs from script10's identically-named local function only by these two extra gates.
function [tap, ev, behIdx, nShown, nTotal] = local_max_channel_per_neuron(R)
    B = numel(R{1}.behaviours);
    peakTap = zeros(0, B);
    uniqueEv = zeros(0, B);
    sig = false(0, B);
    windowValid = false(0, 1);
    fullSig = false(0, 1);

    for r = 1:numel(R)
        res = R{r};
        n = numel(res.cluster_ids);
        peakTap = [peakTap; res.peak_tap_ms];   %#ok<AGROW>
        uniqueEv = [uniqueEv; res.unique_ev];   %#ok<AGROW>
        if res.null.computed
            sig = [sig; res.null.unique.p_value < res.null.alpha]; %#ok<AGROW>
            fullSig = [fullSig; res.null.full.p_value < res.null.alpha]; %#ok<AGROW>
        else
            sig = [sig; false(n, B)];           %#ok<AGROW>
            fullSig = [fullSig; false(n, 1)];   %#ok<AGROW>
        end
        if isfield(res, 'window_contains_top2')
            flag = res.window_contains_top2;
            windowValid = [windowValid; isfinite(flag) & flag == 1]; %#ok<AGROW>
        else
            % 'fixed' window mode never asked the question; treat as valid
            % (this script asserts window_mode == 'positioned' earlier, so
            % this branch should not be reached in practice).
            windowValid = [windowValid; true(n, 1)]; %#ok<AGROW>
        end
    end

    nTotal = size(peakTap, 1);
    % The two filters this script adds relative to script10: window-valid AND
    % whole-model significant, on top of script10's own "any channel significant".
    shownIdx = find(any(sig, 2) & windowValid & fullSig);
    nShown = numel(shownIdx);

    tap = nan(nShown, 1);
    ev = nan(nShown, 1);
    behIdx = nan(nShown, 1);
    for k = 1:nShown
        n = shownIdx(k);
        row = uniqueEv(n, :);
        row(~sig(n, :)) = -Inf;
        [bestEv, b] = max(row);
        if ~isfinite(bestEv); continue; end
        tap(k) = peakTap(n, b);
        ev(k) = bestEv;
        behIdx(k) = b;
    end
end

%% LOCAL_FILLED_LEGEND Invisible dummy points, one per behaviour colour, for the legend.
function handles = local_filled_legend(ax, behaviours, colors, style)
    handles = gobjects(1, numel(behaviours));
    for b = 1:numel(behaviours)
        handles(b) = scatter(ax, NaN, NaN, 28, colors(b, :), 'filled', ...
            'MarkerFaceAlpha', style.significant_alpha);
    end
end

%% LOCAL_DRAW_MEAN_INSET Per-event mean +/- SEM (tap, unique R^2), marker area proportional to n neurons (same rule as script31/32).
function local_draw_mean_inset(figHandle, ax, tap, ev, behIdx, colors, style)
    %% place a small axes in the upper-right corner of the main panel
    drawnow;    % let tiledlayout settle so ax.Position is final
    axPos = ax.Position;
    insetAx = axes(figHandle, 'Position', ...
        [axPos(1) + 0.62*axPos(3), axPos(2) + 0.50*axPos(4), 0.35*axPos(3), 0.35*axPos(4)]);
    hold(insetAx, 'on');

    %% count the neurons behind each event's point (finite markers only)
    nEvents = size(colors, 1);
    cellN = zeros(1, nEvents);
    for b = 1:nEvents
        cellN(b) = nnz(behIdx == b & isfinite(tap) & isfinite(ev));
    end
    nMaxInset = max(cellN);

    %% one mean +/- SEM cross per event, circle area proportional to n
    for b = 1:nEvents
        n = cellN(b);
        if n == 0; continue; end
        inCell = behIdx == b & isfinite(tap) & isfinite(ev);
        mTap = mean(tap(inCell));  seTap = std(tap(inCell)) / sqrt(n);
        mEv = mean(ev(inCell));    seEv = std(ev(inCell)) / sqrt(n);
        errorbar(insetAx, mTap, mEv, seEv, seEv, seTap, seTap, 'o', 'Color', colors(b, :), ...
            'MarkerFaceColor', colors(b, :), 'LineWidth', 1.1, 'CapSize', 3, ...
            'MarkerSize', local_marker_size(n, nMaxInset));
    end

    %% reference line at tap = 0, small fonts, boxed like script31/32
    xline(insetAx, 0, '--', 'Color', [0.6 0.6 0.6]);
    set(insetAx, 'FontSize', style.font_size - 3);
    box(insetAx, 'on');
    hold(insetAx, 'off');
end

%% LOCAL_MARKER_SIZE Errorbar marker diameter scaled so circle AREA is proportional to n (4-16 pt range).
function sz = local_marker_size(n, nMax)
    sizeMin = 3; sizeMax = 8;    % smaller than script31/32: this canvas is only 6 cm wide
    if nMax == 0
        sz = sizeMin;
    else
        sz = sizeMin + (sizeMax - sizeMin) * sqrt(n / nMax);
    end
end

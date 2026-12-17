%% CSP_FIG6D_AMPLITUDE_TRACKING_EXAMPLES (formerly script17_kinematic_two_neuron_examples.m) -- Kinematic step examples for two specific neurons: c37 right_hip (rhythm) vs c75 right_knee (good)
%
% Same two production functions script14d/e already reuse unmodified:
% csp_kinematic_step_trace (per-window real/predicted trace) and
% csp_kinematic_step_amplitude + csp_fig_kinematic_step_amplitude (real vs
% predicted per-step amplitude scatter, across the WHOLE session, not just
% the displayed window).
%
% Does not depend on any kinematics-batch PLS null: the significance for
% each pair is asserted directly (sigPairs map), and the per-neuron PLS2 fit
% is refit here from the raw dataset with legacy-consistent params
% (tau_decay=2, kernel_length=10, segment_edge_crop_ms=400,
% min_spikes_source='legacy_ref_table' -- matching CLAUDE.md's
% "Comparability" section), same as script14d/e and csp_fig6e_amplitude_tracking/16.
%
% OUTPUTS (figures/)
%   fig6da_two_neuron_traces.png/.pdf       1x2 grid, real vs predicted trace
%   fig6db_two_neuron_amplitude_scatter.png/.pdf   real vs predicted per-step
%                                            amplitude scatter, both neurons
%                                            -- unlike the published
%                                            csp_fig_kinematic_step_amplitude.m
%                                            (unmodified elsewhere in this
%                                            project, e.g. script14e), this
%                                            panel draws the least-squares
%                                            REGRESSION line of predicted on
%                                            real amplitude instead of the
%                                            y=x identity line, per the PI's
%                                            request -- most informative for
%                                            c75, whose real vs predicted
%                                            relationship is offset from
%                                            identity (predictions compressed
%                                            toward the group mean, as a
%                                            held-out linear fit typically
%                                            is) but still strongly
%                                            correlated. A local copy, not a
%                                            source-code change: production
%                                            figures elsewhere keep the
%                                            identity line.
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

plsParams = csp_params_pls( ...
    'behaviour_spec', local_kinematics_behaviour_spec(), ...
    'smooth_behaviour', false, 'n_shuffle', 0, ...
    'min_spikes_source', 'legacy_ref_table', 'tau_decay', 2, 'kernel_length', 10, ...
    'segment_edge_crop_ms', 400);
style = csp_figure_style();
datasetParams = csp_params_dataset();

pairs = struct( ...
    'label',         {'rhythm', 'good'}, ...
    'dataset_id',    {'m0022_s01_runway', 'm0023_s01_runway'}, ...
    'cluster_id',    {37, 75}, ...
    'behaviour',     {'right_hip [angle]', 'right_knee [angle]'}, ...
    'ev',            {0.2476, 0.346}, ...
    'r',             {0.13201, 0.59}, ...
    'p_value',       {0.4428, 9.61e-05}, ...
    'window_n_steps', {5, []});   % [] -> csp_kinematic_step_trace's own default (10)

%% ===================================================================
%% FIGURE 17a: real vs predicted trace, one panel per neuron
%% ===================================================================
fh = csp_new_figure(style, 'Two kinematic examples, traces', 'double', 0.55);
tl = tiledlayout(fh, 1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
designCache = struct();
for i = 1:numel(pairs)
    dsId = pairs(i).dataset_id;
    key = matlab.lang.makeValidName(dsId);
    if ~isfield(designCache, key)
        ds = csp_load_dataset(dsId, 'params', datasetParams);
        design = csp_pls_design(ds, plsParams);
        foldIndex = csp_pls_cv(design, plsParams);
        designCache.(key) = struct('design', design, 'foldIndex', foldIndex);
    end
    entry = designCache.(key);
    traceArgs = {entry.design, entry.foldIndex, plsParams, pairs(i).cluster_id, pairs(i).behaviour};
    if isempty(pairs(i).window_n_steps)
        trace = csp_kinematic_step_trace(traceArgs{:});
    else
        trace = csp_kinematic_step_trace(traceArgs{:}, 'window_n_steps', pairs(i).window_n_steps);
    end

    ax = nexttile(tl, i);
    hold(ax, 'on');
    for b = 1:numel(trace.step_boundaries_ms)
        xline(ax, trace.step_boundaries_ms(b), 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);
    end
    hReal = plot(ax, trace.time_ms, trace.real, '-', 'Color', [0.15 0.15 0.15], 'LineWidth', 1.3);
    hPred = plot(ax, trace.time_ms, trace.predicted, '-', 'Color', [0.85 0.20 0.20], 'LineWidth', 1.1);
    xlim(ax, [trace.time_ms(1), trace.time_ms(end)]);
    xlabel(ax, 'Time (ms)');
    if i == 1; ylabel(ax, 'Joint angle (deg)'); end
    box(ax, 'off');
    nStepsShown = numel(unique(trace.step_id));
    title(ax, sprintf('%s: c%d %s -- %s\nEV=%.1f%% r=%.2f p=%.2g, steps %d-%d, %.0fms/step', ...
        pairs(i).label, pairs(i).cluster_id, pairs(i).behaviour, dsId, 100*pairs(i).ev, pairs(i).r, ...
        pairs(i).p_value, trace.step_id(1), trace.step_id(end), trace.time_ms(end)/nStepsShown), ...
        'FontSize', 8, 'Interpreter', 'none');
    if i == 1
        legend(ax, [hReal, hPred], {'Real', 'Predicted'}, 'Location', 'best', 'Box', 'off', 'FontSize', 7);
    end
end
outPathPngA = fullfile(figDir, 'fig6da_two_neuron_traces.png');
local_safe_export(fh, outPathPngA, 'Resolution', 200);
outPathPdfA = fullfile(figDir, 'fig6da_two_neuron_traces.pdf');
local_safe_export(fh, outPathPdfA, 'ContentType', 'vector');
close(fh);

%% ===================================================================
%% FIGURE 17b: real vs predicted per-step amplitude scatter (whole session)
%% ===================================================================
tables = cell(numel(pairs), 1);
for i = 1:numel(pairs)
    entry = designCache.(matlab.lang.makeValidName(pairs(i).dataset_id));
    sigPairs = containers.Map('KeyType', 'char', 'ValueType', 'logical');
    sigPairs(sprintf('%d#%s', pairs(i).cluster_id, pairs(i).behaviour)) = true;
    Td = csp_kinematic_step_amplitude(entry.design, entry.foldIndex, plsParams, sigPairs);
    Td.dataset_id = repmat({pairs(i).dataset_id}, height(Td), 1);
    tables{i} = Td;
    fprintf('%s (%s) c%d %s: %d steps, ev=%.4f\n', pairs(i).label, pairs(i).dataset_id, ...
        pairs(i).cluster_id, pairs(i).behaviour, height(Td), Td.ev(1));
end
T = vertcat(tables{:});
T = movevars(T, 'dataset_id', 'Before', 1);

fhB = local_fig_kinematic_step_amplitude_regression(T, style, numel(pairs));
outPathPngB = fullfile(figDir, 'fig6db_two_neuron_amplitude_scatter.png');
local_safe_export(fhB, outPathPngB, 'Resolution', 200);
outPathPdfB = fullfile(figDir, 'fig6db_two_neuron_amplitude_scatter.pdf');
local_safe_export(fhB, outPathPdfB, 'ContentType', 'vector');
close(fhB);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_KINEMATICS_BEHAVIOUR_SPEC The bilateral hindlimb joint-angle continuous-target preset.
function spec = local_kinematics_behaviour_spec()
    spec = { ...
        'right_ankle_*[angle]', ...
        'right_knee_*[angle]', ...
        'right_hip_*[angle]', ...
        'left_ankle_*[angle]', ...
        'left_knee_*[angle]', ...
        'left_hip_*[angle]'};
end

%% LOCAL_FIG_KINEMATIC_STEP_AMPLITUDE_REGRESSION Real vs predicted amplitude scatter with a fitted regression line instead of the identity line.
function figHandle = local_fig_kinematic_step_amplitude_regression(T, style, maxPanels)
    % Same grouping/ranking/panel layout as the production
    % csp_fig_kinematic_step_amplitude (source_code/figure_generation/), but
    % the dashed y=x identity reference is replaced with a least-squares fit
    % of predicted ~ real amplitude, per the PI's request -- most
    % informative for c75, whose predictions are offset from identity but
    % still strongly correlated with the real step-to-step amplitude.
    [groupIdx, datasetKey, clusterKey, behKey] = findgroups(T.dataset_id, T.cluster_id, T.behaviour);
    nGroups = max(groupIdx);
    groupEv = splitapply(@mean, T.ev, groupIdx);
    [~, order] = sort(groupEv, 'descend');
    nPanels = min(maxPanels, nGroups);
    panels = order(1:nPanels);

    behaviours = unique(T.behaviour, 'stable');
    colors = csp_behaviour_colors(behaviours, style);

    nCols = min(4, nPanels);
    nRows = ceil(nPanels / nCols);
    figHandle = csp_new_figure(style, 'Kinematic step amplitude: real vs predicted (regression line)', ...
        'double', 0.26 * nRows + 0.12);
    tiledlayout(nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'compact');

    for k = 1:nPanels
        g = panels(k);
        inGroup = groupIdx == g;
        real = T.real_amplitude(inGroup);
        pred = T.predicted_amplitude(inGroup);
        beh = behKey{g};
        col = colors(strcmp(behaviours, beh), :);

        ax = nexttile;
        hold(ax, 'on');
        scatter(ax, real, pred, 20, col, 'filled', 'MarkerFaceAlpha', 0.7);

        % least-squares fit of predicted on real, in place of the identity line
        valid = isfinite(real) & isfinite(pred);
        if nnz(valid) >= 2 && std(real(valid)) > 0
            fitCoeffs = polyfit(real(valid), pred(valid), 1);
            xFit = [min(real(valid)), max(real(valid))];
            if diff(xFit) > 0
                plot(ax, xFit, polyval(fitCoeffs, xFit), '--', 'Color', [0.6 0.6 0.6], 'LineWidth', 0.6);
            end
        end

        nPaired = nnz(valid);
        if nPaired >= 3
            [r, p] = corr(real, pred, 'Type', 'Pearson', 'rows', 'complete');
            corrText = sprintf('Pearson r = %.2f, p = %.3g, n = %d', r, p, nPaired);
        else
            corrText = sprintf('n = %d paired steps', nPaired);
        end

        title(ax, sprintf('c%d %s\nEV = %.1f%%, %s', clusterKey(g), beh, ...
            100 * groupEv(g), corrText), 'Interpreter', 'none', 'FontSize', style.font_size - 1);
        box(ax, 'off');
        if k > nPanels - nCols; xlabel(ax, 'Real amplitude'); end
        if mod(k - 1, nCols) == 0; ylabel(ax, 'Predicted amplitude'); end
    end

    sgtitle(sprintf('Real vs held-out-predicted per-step amplitude (regression line), %d of %d neuron x behaviour pairs shown%s', ...
        nPanels, nGroups, local_dataset_note(datasetKey(panels))), 'FontSize', style.title_font_size);
end

%% LOCAL_DATASET_NOTE Name the dataset in the sgtitle when every shown panel shares one; count them otherwise.
function note = local_dataset_note(shownDatasetIds)
    unique_ids = unique(shownDatasetIds, 'stable');
    if isscalar(unique_ids)
        note = sprintf(' (%s)', unique_ids{1});
    else
        note = sprintf(' (%d datasets)', numel(unique_ids));
    end
end

%% LOCAL_SAFE_EXPORT exportgraphics that warns instead of aborting the whole script on a locked file.
function local_safe_export(figHandle, outPath, varargin)
    try
        exportgraphics(figHandle, outPath, varargin{:});
        fprintf('Saved: %s\n', outPath);
    catch err
        warning('local_safe_export:writeFailed', ...
            'Could not write %s (%s) -- likely open in another program; skipped.', outPath, err.message);
    end
end

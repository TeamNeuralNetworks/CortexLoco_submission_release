%% CSP_FIG_KINEMATIC_STEP_AMPLITUDE Per (neuron x behaviour) scatter: real vs predicted per-step amplitude.
%
%   figHandle = csp_fig_kinematic_step_amplitude(T, style)
%   figHandle = csp_fig_kinematic_step_amplitude(T, style, 'max_panels', 20)
%
% T is csp_run_kinematic_step_amplitude's tidy table (one row per dataset_id x
% cluster_id x behaviour x step). One panel per (dataset_id, cluster_id,
% behaviour) triple, one dot per step: that step's real amplitude on x, this
% neuron's held-out PREDICTED amplitude for that same step on y, with a dashed
% y = x reference. A neuron tracking genuine step-to-step kinematic detail
% should fall near that line; one that has only learned the average step
% rhythm predicts close to a constant regardless of how the real step varied,
% which reads as a flat cloud.
%
% Panels are ranked by that pair's held-out EV (descending, the same
% csp_run_kinematic_step_amplitude already thresholded on) and capped at
% 'max_panels' (default 12). The per-panel Pearson r is a separate, further
% diagnostic -- a pair can clear the EV threshold and still show a weak
% real-vs-predicted step correlation, which is itself the finding.
%
% Author: Antoine Valera

function figHandle = csp_fig_kinematic_step_amplitude(T, style, varargin)
    arguments
        T table
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('max_panels', 12), 'csp_fig_kinematic_step_amplitude', varargin);

    %% one group per (dataset_id, cluster_id, behaviour), ranked by held-out EV
    [groupIdx, datasetKey, clusterKey, behKey] = findgroups(T.dataset_id, T.cluster_id, T.behaviour);
    nGroups = max(groupIdx);
    groupEv = splitapply(@mean, T.ev, groupIdx);
    [~, order] = sort(groupEv, 'descend');
    nPanels = min(opts.max_panels, nGroups);
    panels = order(1:nPanels);

    behaviours = unique(T.behaviour, 'stable');
    colors = csp_behaviour_colors(behaviours, style);

    nCols = min(4, nPanels);
    nRows = ceil(nPanels / nCols);
    figHandle = csp_new_figure(style, 'Kinematic step amplitude: real vs predicted', ...
        'double', 0.26 * nRows + 0.12);
    tiledlayout(nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% one scatter per qualifying (dataset, neuron, behaviour): one dot per step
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

        lims = [min([real; pred]), max([real; pred])];
        if isfinite(diff(lims)) && diff(lims) > 0
            plot(ax, lims, lims, '--', 'Color', [0.6 0.6 0.6], 'LineWidth', 0.6);
        end

        nPaired = nnz(isfinite(real) & isfinite(pred));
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

    sgtitle(sprintf('Real vs held-out-predicted per-step amplitude, %d of %d neuron x behaviour pairs shown%s', ...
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

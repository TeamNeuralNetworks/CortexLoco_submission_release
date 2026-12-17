%% CSP_FIG_PREDICTION_SUMMARY Per-neuron peak EV, one panel per behaviour.
%
%   figHandle = csp_fig_prediction_summary(results, style)
%
% One dot per significant neuron x behaviour pair. The horizontal line is the
% median of the shown values. With no null, all values are shown descriptively.
%
% This is the distribution behind the population EV bars: a population panel can
% look healthy because a handful of neurons carry it, and that is visible here
% and nowhere else.
%
% Author: Antoine Valera

function figHandle = csp_fig_prediction_summary(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    behaviours = results.behaviours;
    nBeh = numel(behaviours);
    colors = csp_behaviour_colors(behaviours, style);
    hasNull = results.null.computed;
    nNeurons = numel(results.cluster_ids);

    allValues = 100 * results.best_ev;
    finite = allValues(isfinite(allValues));
    yLim = [min([finite; 0]), max(finite) * 1.15];
    if diff(yLim) <= 0; yLim = yLim(1) + [-0.01, 0.01]; end

    nCols = min(4, nBeh);
    nRows = ceil(nBeh / nCols);
    figHandle = csp_new_figure(style, sprintf('Fig. 5E neuron prediction summary: %s', results.dataset_id), ...
        'double', 0.27 * nRows + 0.15);
    tiledlayout(nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'normal');

    %% one panel per behaviour: jittered peak-EV dots, median bar
    panelNames = behaviours(:)';
    nShown = 0;
    for b = 1:nBeh
        ax = nexttile;
        hold(ax, 'on');
        col = colors(b, :);

        values = allValues(:, b);
        jitter = (rand(nNeurons, 1) - 0.5) * 0.35;
        if hasNull
            show = results.null.p_value(:, b) < results.null.alpha;
        else
            show = true(nNeurons, 1);
        end
        for n = 1:nNeurons
            if ~show(n); continue; end
            plot(ax, 1 + jitter(n), values(n), 'o', 'MarkerSize', style.marker_size, ...
                'MarkerFaceColor', col, 'MarkerEdgeColor', col);
        end
        nShown = nShown + nnz(show);
        med = median(values(show), 'omitnan');
        plot(ax, [0.6 1.4], [med med], '-', 'Color', 'k', 'LineWidth', 1.2);

        yline(ax, 0, 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);
        xlim(ax, [0.5, 1.5]);
        ylim(ax, yLim);
        set(ax, 'XTick', []);
        title(ax, panelNames{b}, 'Interpreter', 'none', 'FontSize', style.font_size);
        if mod(b - 1, nCols) == 0
            ylabel(ax, 'Peak held-out EV (%)');
        else
            set(ax, 'YTickLabel', []);
        end
        box(ax, 'off');
    end

    sgtitle(sprintf('%s -- %d pairs shown, black bar = median%s', results.dataset_id, ...
        nShown, local_null_note(results)), 'Interpreter', 'none', ...
        'FontSize', style.title_font_size);
end

%% LOCAL_NULL_NOTE Explain the significance filter, or its absence -- and which correction it actually used.
% Not hardcoded to "FWER": a legacy_cleanup_v2 run computes its null with
% multiple_comparison='none', so results.null.p_value there is the RAW
% p-value, not FWER-corrected. Claiming "FWER" regardless of
% results.null.correction would misdescribe exactly the runs this codebase
% actually produces under legacy mode.
function s = local_null_note(results)
    if ~results.null.computed
        s = ', no null computed';
        return
    end
    if strcmp(results.null.correction, 'none')
        label = 'raw';
    else
        label = 'max-stat FWER';
    end
    s = sprintf(', %s p < %.2g only', label, results.null.alpha);
end

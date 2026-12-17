%% CSP_FIG_LAG_STRUCTURE Each neuron's four preferred lags, connected.
%
%   figHandle = csp_fig_lag_structure(results, style)
%
% One row per neuron, with its peak lag for each behaviour joined by a thin
% line. When a null exists, only significant neuron x behaviour pairs are shown
% and only those lags are connected.
%
% WHAT TO LOOK FOR. The four step events follow one another in a near-fixed
% order, so a neuron merely coupled to the gait rhythm shows four peaks spread
% in that same order across roughly one stride -- a diagonal run of markers. A
% neuron genuinely tied to one event shows one peak that stands well clear of
% the others.
%
% This figure is the honest way to read the per-neuron lag output: it shows the
% ambiguity directly instead of hiding it behind a single "preferred behaviour"
% label. csp_fig_kernel_partition puts a number on the same thing.
%
% DIFFERENCE FROM FIGURE 6: this is the geometry view. Equal-sized markers are
% connected within each neuron to expose temporal ordering and spread. Figure 6
% leaves pairs unconnected and uses marker area to encode EV strength.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_lag_structure(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    behaviours = results.behaviours;
    colors = csp_behaviour_colors(behaviours, style);
    hasNull = results.null.computed;
    nNeurons = numel(results.cluster_ids);
    if hasNull
        sigAll = results.null.p_value < results.null.alpha;
        shownIdx = find(any(sigAll, 2));
    else
        sigAll = true(nNeurons, numel(behaviours));
        shownIdx = (1:nNeurons)';
    end

    %% order the shown neurons by their overall preferred lag
    if hasNull
        [~, preferred] = csp_preferred_behaviour_index(results.best_ev, sigAll);
    else
        preferred = results.preferred;
    end
    prefLag = nan(nNeurons, 1);
    for n = 1:nNeurons
        if isfinite(preferred(n))
            prefLag(n) = results.best_lag_ms(n, preferred(n));
        end
    end
    [~, localOrder] = sort(prefLag(shownIdx));
    order = shownIdx(localOrder);
    nRows = numel(order);

    figHandle = csp_new_figure(style, sprintf('PSTH lag structure: %s', results.dataset_id), 'single', 1.15);
    ax = axes(figHandle);
    hold(ax, 'on');
    xline(ax, 0, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);

    %% one row per neuron: its significant lags, joined by a thin connecting line
    for row = 1:nRows
        n = order(row);
        lagsHere = results.best_lag_ms(n, :);
        selected = sigAll(n, :);
        plot(ax, sort(lagsHere(selected)), row * ones(1, nnz(selected)), '-', ...
            'Color', [0.7 0.7 0.7], 'LineWidth', 0.4);
        for b = 1:numel(behaviours)
            if ~selected(b); continue; end
            plot(ax, lagsHere(b), row, 'o', 'MarkerSize', style.marker_size, ...
                'MarkerFaceColor', colors(b, :), 'MarkerEdgeColor', colors(b, :));
        end
    end

    set(ax, 'YTick', 1:nRows, 'YTickLabel', results.cluster_ids(order), ...
        'FontSize', max(4, style.font_size - 2));
    ylim(ax, [0.5, max(1, nRows) + 0.5]);
    xlim(ax, [results.lags_ms(1), results.lags_ms(end)]);
    xlabel(ax, 'Preferred lag per behaviour (ms)');
    ylabel(ax, 'Cluster');
    box(ax, 'off');

    handles = local_filled_legend(ax, behaviours, colors, style);
    legend(ax, handles, behaviours, 'Location', 'eastoutside', 'Box', 'off', 'Interpreter', 'none');

    title(ax, sprintf('%s -- %d/%d neurons with significant pairs', ...
        results.dataset_id, nRows, nNeurons), 'Interpreter', 'none', ...
        'FontSize', style.title_font_size);
end

%% LOCAL_FILLED_LEGEND Invisible dummy points, one per behaviour colour, for the legend.
function handles = local_filled_legend(ax, behaviours, colors, style)
    handles = gobjects(1, numel(behaviours));
    for b = 1:numel(behaviours)
        handles(b) = plot(ax, NaN, NaN, 'o', 'MarkerSize', style.marker_size, ...
            'MarkerFaceColor', colors(b, :), 'MarkerEdgeColor', colors(b, :));
    end
end

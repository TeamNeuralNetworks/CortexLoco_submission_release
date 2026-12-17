%% CSP_FIG_POPULATION_MAP_ALL_SIGNIFICANT Lag against explained variance, one dot per significant neuron x behaviour PAIR.
%
%   figHandle = csp_fig_population_map_all_significant(results, style)
%
% Companion to csp_fig_population_map.m ("Fig. 5D"), which collapses every
% neuron down to its single highest-EV SIGNIFICANT behaviour so the figure
% reads as "N dots = N neurons." That collapse throws away a neuron's other
% significant channels. This figure keeps every one of them: a neuron
% significant on three behaviours contributes three dots here, one per
% behaviour, at that behaviour's own (lag, EV) -- not just its best one.
%
% Read this next to Fig. 5D, not instead of it: Fig. 5D answers "how many
% neurons are tuned to something, and to what" (one label per neuron, suited
% to counting/pie-style summaries); this one answers "for every channel a
% neuron reaches significance on, where does it sit" (no dot count promise
% about neurons, since one neuron can appear several times).
%
% Accepts either one results struct or a cell array of them, in which case
% every dataset is pooled onto one axis and the title reports the total.
%
% Author: Antoine Valera

function figHandle = csp_fig_population_map_all_significant(results, style)
    arguments
        results
        style struct = csp_figure_style()
    end

    R = local_as_cell(results);
    behaviours = R{1}.behaviours;
    colors = csp_behaviour_colors(behaviours, style);

    if numel(R) == 1
        figHandle = csp_new_figure(style, 'Fig. 5D-supp all-significant lag map', 'single', 0.8);
    else
        figHandle = csp_new_figure(style, 'Fig. 5D-supp all-significant lag map', 'double', 0.55);
    end
    tl = tiledlayout(figHandle, 1, 1, 'Padding', 'compact');
    ax = nexttile(tl);
    hold(ax, 'on');
    xline(ax, 0, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);

    %% one dot per (neuron, behaviour) pair that clears the null, at its own lag/EV
    nTotal = 0; nPairs = 0; nNeuronsShown = 0;
    for r = 1:numel(R)
        res = R{r};
        hasNull = res.null.computed;
        nTotal = nTotal + numel(res.cluster_ids);
        if ~hasNull
            continue
        end
        sigThis = res.null.p_value < res.null.alpha;
        for n = 1:numel(res.cluster_ids)
            neuronShown = false;
            for b = find(sigThis(n, :))
                x = res.best_lag_ms(n, b);
                y = 100 * res.best_ev(n, b);
                if ~isfinite(x) || ~isfinite(y); continue; end
                nPairs = nPairs + 1;
                neuronShown = true;
                plot(ax, x, y, 'o', 'MarkerSize', style.marker_size + 1, ...
                    'MarkerFaceColor', colors(b, :), 'MarkerEdgeColor', colors(b, :));
            end
            nNeuronsShown = nNeuronsShown + double(neuronShown);
        end
    end

    xlabel(ax, 'Lag (ms)      \leftarrow neuron leads      neuron follows \rightarrow');
    ylabel(ax, 'Held-out EV (%)');
    box(ax, 'off');
    xlim(ax, [-400, 400]);

    handles = local_filled_legend(ax, behaviours, colors, style);
    legend(ax, handles, behaviours, 'Location', 'eastoutside', 'Box', 'off', 'Interpreter', 'none');

    if numel(R) == 1
        titleText = sprintf('%s -- %d neurons', R{1}.dataset_id, nTotal);
    else
        titleText = sprintf('%d datasets pooled -- %d neurons', numel(R), nTotal);
    end
    if R{1}.null.computed
        titleText = sprintf('%s, %d significant neuron x behaviour pairs (%d/%d neurons)', ...
            titleText, nPairs, nNeuronsShown, nTotal);
    else
        titleText = sprintf('%s, no null computed (nothing to show)', titleText);
    end
    title(ax, titleText, 'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_FILLED_LEGEND Invisible dummy points, one per behaviour colour, for the legend.
function handles = local_filled_legend(ax, behaviours, colors, style)
    handles = gobjects(1, numel(behaviours));
    for b = 1:numel(behaviours)
        handles(b) = plot(ax, NaN, NaN, 'o', 'MarkerSize', style.marker_size + 1, ...
            'MarkerFaceColor', colors(b, :), 'MarkerEdgeColor', colors(b, :));
    end
end

%% LOCAL_AS_CELL Accept either one results struct or a cell array of them.
function R = local_as_cell(results)
    if iscell(results)
        R = results(:)';
    else
        R = {results};
    end
end

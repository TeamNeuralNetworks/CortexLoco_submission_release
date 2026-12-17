%% CSP_FIG_POPULATION_MAP Preferred lag against explained variance, one dot per neuron.
%
%   figHandle = csp_fig_population_map(results, style)
%
% x = the neuron's preferred lag, y = its peak EV, colour = which behaviour it
% prefers. With a permutation null, only significant markers are shown and a
% significant neuron is coloured by its highest-EV SIGNIFICANT behaviour, not a
% higher-EV behaviour that missed the null. Without a null all markers are shown
% as descriptive values. Legend proxies are always filled, so colour can never
% be confused with significance state.
%
% Neurons left of zero lead the movement (preparatory / motor); neurons right of
% it follow (sensory / reafferent). The vertical rule is the only reference that
% matters for that reading.
%
% Accepts either one results struct or a cell array of them, in which case every
% dataset is pooled onto one axis and the title reports the total.
%
% FIGURE-FAMILY CONSISTENCY. Significant-only PLS figures in this codebase now
% share one definition of the displayed behaviour: the highest-EV behaviour
% among those that actually clear the null for that neuron. That keeps Fig. 5D,
% Fig. 5S1B, the grouped maps, and the grouped pies on the same neuron count and
% behaviour label whenever significance is part of the display.
%
% Author: Antoine Valera

function figHandle = csp_fig_population_map(results, style)
    arguments
        results
        style struct = csp_figure_style()
    end

    R = local_as_cell(results);
    behaviours = R{1}.behaviours;
    colors = csp_behaviour_colors(behaviours, style);

    % The pooled title ("N datasets pooled -- ...") runs longer than any single
    % dataset_id, and the eastoutside legend and long axis label both need more
    % horizontal room than the per-dataset 'single' width leaves -- narrow
    % enough that title, xlabel and legend all clipped against the figure's
    % fixed export canvas (csp_new_figure's PaperSize is exactly its on-screen
    % size, so nothing that overflows the figure gets a second chance at
    % export time). The per-dataset call keeps the original size; only the
    % pooled one needs the extra room.
    if numel(R) == 1
        figHandle = csp_new_figure(style, 'Fig. 5D preferred lag map', 'single', 0.8);
    else
        figHandle = csp_new_figure(style, 'Fig. 5D preferred lag map', 'double', 0.55);
    end
    % A bare axes() leaves title() to guess its own headroom, which clips a
    % two-line pooled title (long dataset-count text) against the figure's top
    % edge. tiledlayout(1,1) reserves that space properly, the same as every
    % other multi-line-titled figure in this codebase.
    tl = tiledlayout(figHandle, 1, 1, 'Padding', 'compact');
    ax = nexttile(tl);
    hold(ax, 'on');
    xline(ax, 0, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);

    %% one dot per neuron at its (preferred lag, peak EV), shown only if significant
    nTotal = 0; nShown = 0;
    for r = 1:numel(R)
        res = R{r};
        hasNull = res.null.computed;
        if hasNull
            sigThis = res.null.p_value < res.null.alpha;
            [~, shownPreferred] = csp_preferred_behaviour_index(res.best_ev, sigThis);
        else
            shownPreferred = res.preferred;
        end
        for n = 1:numel(res.cluster_ids)
            nTotal = nTotal + 1;
            if ~isfinite(shownPreferred(n)); continue; end
            b = shownPreferred(n);
            x = res.best_lag_ms(n, b);
            y = 100 * res.best_ev(n, b);
            sig = ~hasNull || any(sigThis(n, :));
            if hasNull && ~sig; continue; end
            if ~isfinite(x) || ~isfinite(y); continue; end
            nShown = nShown + 1;
            plot(ax, x, y, 'o', 'MarkerSize', style.marker_size + 1, ...
                'MarkerFaceColor', colors(b, :), 'MarkerEdgeColor', colors(b, :));
        end
    end

    xlabel(ax, 'Preferred lag (ms)      \leftarrow neuron leads      neuron follows \rightarrow');
    ylabel(ax, 'Peak held-out EV (%)');
    box(ax, 'off');
    % Fixed to the PLS lag scan's own range (csp_params_pls lag_range_ms),
    % not the data's, so a dataset/condition with every significant neuron on
    % one side still shows the full leads/follows axis rather than silently
    % cropping to whichever half happened to be populated.
    xlim(ax, [-400, 400]);

    handles = local_filled_legend(ax, behaviours, colors, style);
    legend(ax, handles, behaviours, 'Location', 'eastoutside', 'Box', 'off', 'Interpreter', 'none');

    if numel(R) == 1
        titleText = sprintf('%s -- %d neurons', R{1}.dataset_id, nTotal);
    else
        titleText = sprintf('%d datasets pooled -- %d neurons', numel(R), nTotal);
    end
    if R{1}.null.computed
        titleText = sprintf('%s, %d/%d significant with defined lag shown', titleText, nShown, nTotal);
    else
        titleText = sprintf('%s, no null computed (all descriptive)', titleText);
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

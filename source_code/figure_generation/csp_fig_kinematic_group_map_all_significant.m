%% CSP_FIG_KINEMATIC_GROUP_MAP_ALL_SIGNIFICANT Per-behaviour median lag/EV, pooling every significant PAIR.
%
%   figHandle = csp_fig_kinematic_group_map_all_significant(results, style)
%   figHandle = csp_fig_kinematic_group_map_all_significant(results, style, 'xlim', [-400 400], 'ylim', [0 40])
%
% Companion to csp_fig_kinematic_group_map.m, which pools each neuron's SINGLE
% highest-EV significant behaviour into that behaviour's median -- a neuron
% significant on three channels only ever contributes to one dot. This
% version pools every significant (neuron, behaviour) pair a neuron has, so a
% multi-channel neuron contributes to every dot it clears the null on. Both
% the per-behaviour n and its IQR change accordingly: a behaviour's median here
% reflects "every significant response at this lag/EV," not "every neuron
% whose best response happened to be here."
%
% Same marker-area-by-count convention as the companion figure. 'xlim'/'ylim'
% are REQUIRED for the same cross-figure-overlay reason; see
% csp_fig_kinematic_group_map.m's header.
%
% Accepts either one results struct or a cell array of them, in which case
% every dataset is pooled onto one axis and the title reports the total.
%
% Author: Antoine Valera

function figHandle = csp_fig_kinematic_group_map_all_significant(results, style, varargin)
    arguments
        results
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('xlim', [], 'ylim', []), ...
        'csp_fig_kinematic_group_map_all_significant', varargin);
    if isempty(opts.xlim) || isempty(opts.ylim)
        error('csp_fig_kinematic_group_map_all_significant:missingAxisLimits', ...
            ['''xlim'' and ''ylim'' are required -- pass the resolved XLim/YLim from a ' ...
             'csp_fig_population_map render of the matching onset condition, so the two ' ...
             'figures can be overlaid. See csp_run_kinematic_group_map.m.']);
    end

    R = local_as_cell(results);
    behaviours = R{1}.behaviours;
    colors = csp_behaviour_colors(behaviours, style);
    nBehaviours = numel(behaviours);

    figHandle = csp_new_figure(style, 'Kinematics group map, all significant pairs', 'single', 0.8);
    tl = tiledlayout(figHandle, 1, 1, 'Padding', 'compact');
    ax = nexttile(tl);
    hold(ax, 'on');
    xline(ax, 0, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);

    %% pool every significant (neuron, behaviour) PAIR -- not just each neuron's best one
    [allLag, allEv, allBeh, nTotalNeurons, nPairs] = local_pooled_all_significant(R);

    nCounts = arrayfun(@(b) nnz(allBeh == b), 1:nBehaviours);
    maxCount = max([nCounts, 1]);

    legendHandles = gobjects(1, nBehaviours);
    nShown = 0;
    for b = 1:nBehaviours
        legendHandles(b) = plot(ax, NaN, NaN, 'o', 'MarkerSize', style.marker_size + 3, ...
            'MarkerFaceColor', colors(b, :), 'MarkerEdgeColor', colors(b, :));

        inB = allBeh == b;
        nB = nCounts(b);
        if nB == 0
            continue
        end
        nShown = nShown + 1;
        [lagMedian, lagLower, lagUpper] = local_median_iqr(allLag(inB));
        [evMedian, evLower, evUpper] = local_median_iqr(allEv(inB));
        errorbar(ax, lagMedian, evMedian, evLower, evUpper, lagLower, lagUpper, 'LineStyle', 'none', ...
            'Color', colors(b, :), 'LineWidth', 1.2, 'CapSize', 4);
        dotArea = 20 + 130 * (nB / maxCount);
        scatter(ax, lagMedian, evMedian, dotArea, colors(b, :), 'filled', 'MarkerEdgeColor', colors(b, :));
    end

    xlabel(ax, 'Lag (ms)      \leftarrow neuron leads      neuron follows \rightarrow');
    ylabel(ax, 'Held-out EV (%), median with IQR');
    box(ax, 'off');
    xlim(ax, opts.xlim);
    ylim(ax, opts.ylim);

    legend(ax, legendHandles, behaviours, 'Location', 'eastoutside', 'Box', 'off', 'Interpreter', 'none');

    if numel(R) == 1
        titleText = sprintf(['%s -- %d significant neuron x behaviour pairs from %d neurons, ' ...
            '%d of %d behaviours shown; dot area ~ pairs/behaviour'], ...
            R{1}.dataset_id, nPairs, nTotalNeurons, nShown, nBehaviours);
    else
        titleText = sprintf(['%d datasets pooled -- %d significant neuron x behaviour pairs from ' ...
            '%d neurons, %d of %d behaviours shown; dot area ~ pairs/behaviour'], ...
            numel(R), nPairs, nTotalNeurons, nShown, nBehaviours);
    end
    title(ax, titleText, 'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_MEDIAN_IQR Median and asymmetric distances to the first/third quartile.
function [centre, lower, upper] = local_median_iqr(values)
    values = values(isfinite(values));
    centre = median(values);
    if numel(values) < 2
        lower = 0;
        upper = 0;
        return
    end
    bounds = prctile(values, [25, 75]);
    lower = centre - bounds(1);
    upper = bounds(2) - centre;
end

%% LOCAL_POOLED_ALL_SIGNIFICANT Every significant (neuron, behaviour) pair's (lag, EV, behaviour-index), pooled across datasets.
function [lag, ev, beh, nTotalNeurons, nPairs] = local_pooled_all_significant(R)
    lag = [];
    ev = [];
    beh = [];
    nTotalNeurons = 0;
    nPairs = 0;
    for r = 1:numel(R)
        res = R{r};
        nTotalNeurons = nTotalNeurons + numel(res.cluster_ids);
        if ~res.null.computed
            continue
        end
        sigThis = res.null.p_value < res.null.alpha;
        for n = 1:numel(res.cluster_ids)
            for b = find(sigThis(n, :))
                x = res.best_lag_ms(n, b);
                y = 100 * res.best_ev(n, b);
                if ~isfinite(x) || ~isfinite(y)
                    continue
                end
                nPairs = nPairs + 1;
                lag(end+1) = x; %#ok<AGROW>
                ev(end+1) = y; %#ok<AGROW>
                beh(end+1) = b; %#ok<AGROW>
            end
        end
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

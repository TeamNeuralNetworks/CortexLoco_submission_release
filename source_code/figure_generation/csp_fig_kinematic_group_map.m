%% CSP_FIG_KINEMATIC_GROUP_MAP Preferred lag against explained variance, one dot per behaviour.
%
%   figHandle = csp_fig_kinematic_group_map(results, style)
%   figHandle = csp_fig_kinematic_group_map(results, style, 'xlim', [-400 400], 'ylim', [0 40])
%
% csp_fig_population_map's own group mode ("fig05d_pls_preferred_lag_map") draws one dot
% per SIGNIFICANT NEURON, coloured by its preferred behaviour. This is the
% same underlying population collapsed one step further: one dot per
% BEHAVIOUR, at the median (preferred lag, peak EV) across every significant
% neuron preferring it, with 2D IQR error bars (horizontal = lag IQR,
% vertical = EV IQR). Despite the name, RESULTS need not be kinematics PLS
% output: csp_run_kinematic_group_map.m calls this on both the kinematics
% side (six continuous targets, six dots) and the onset side (the four
% discrete step events, four dots) -- same collapse, either behaviour set.
%
% Each dot's marker AREA is proportional to how many significant neurons
% contributed to that behaviour's median, the same "size encodes count" idea
% csp_fig_neuron_roster.m uses for EV: a behaviour only two neurons prefer
% reads as visibly smaller than one fifty neurons prefer, instead of every
% median looking equally confident regardless of how many neurons back it.
%
% Only neurons with a computed null AND at least one significant behaviour
% contribute. Each is labelled by its highest-EV significant behaviour,
% matching exactly which neurons csp_fig_population_map itself would draw --
% this figure is a legitimate summary of THAT scatter, not a differently-
% filtered one.
%
% 'xlim'/'ylim' are REQUIRED, not auto-scaled: pass the same axes' resolved
% XLim/YLim from a csp_fig_population_map render of the matching condition
% (see csp_run_kinematic_group_map.m, which does exactly this) so the
% kinematics group map, the onset group map and Fig. 5D itself can all be
% overlaid directly rather than each auto-scaling to its own, incomparable
% data range.
%
% Accepts either one results struct or a cell array of them, in which case
% every dataset is pooled onto one axis and the title reports the total.
%
% Author: Antoine Valera

function figHandle = csp_fig_kinematic_group_map(results, style, varargin)
    arguments
        results
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('xlim', [], 'ylim', []), ...
        'csp_fig_kinematic_group_map', varargin);
    if isempty(opts.xlim) || isempty(opts.ylim)
        error('csp_fig_kinematic_group_map:missingAxisLimits', ...
            ['''xlim'' and ''ylim'' are required -- pass the resolved XLim/YLim from a ' ...
             'csp_fig_population_map render of the matching onset condition, so the two ' ...
             'figures can be overlaid. See csp_run_kinematic_group_map.m.']);
    end

    R = local_as_cell(results);
    behaviours = R{1}.behaviours;
    colors = csp_behaviour_colors(behaviours, style);
    nBehaviours = numel(behaviours);

    figHandle = csp_new_figure(style, 'Kinematics group map: per-behaviour median', 'single', 0.8);
    tl = tiledlayout(figHandle, 1, 1, 'Padding', 'compact');
    ax = nexttile(tl);
    hold(ax, 'on');
    xline(ax, 0, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);

    %% pool every significant neuron's finite (preferred lag, peak EV, preferred behaviour) --
    %% the exact set csp_fig_population_map would plot as individual dots
    [allLag, allEv, allBeh, nTotal, nPlotted] = local_pooled_significant(R);

    %% one median + IQR dot per behaviour that has at least one significant neuron,
    %% marker AREA proportional to that behaviour's neuron count (legend markers stay
    %% a fixed reference size -- they identify colour, not count)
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
        % error bars only here (no marker); the sized dot is drawn separately, on top
        errorbar(ax, lagMedian, evMedian, evLower, evUpper, lagLower, lagUpper, 'LineStyle', 'none', ...
            'Color', colors(b, :), 'LineWidth', 1.2, 'CapSize', 4);
        dotArea = 20 + 130 * (nB / maxCount);
        scatter(ax, lagMedian, evMedian, dotArea, colors(b, :), 'filled', 'MarkerEdgeColor', colors(b, :));
    end

    xlabel(ax, 'Preferred lag (ms)      \leftarrow neuron leads      neuron follows \rightarrow');
    ylabel(ax, 'Peak held-out EV (%), median with IQR');
    box(ax, 'off');
    % Matched to csp_fig_population_map's own resolved range for the same
    % condition (caller-supplied), not auto-scaled -- see the function header.
    xlim(ax, opts.xlim);
    ylim(ax, opts.ylim);

    legend(ax, legendHandles, behaviours, 'Location', 'eastoutside', 'Box', 'off', 'Interpreter', 'none');

    if numel(R) == 1
        titleText = sprintf('%s -- %d/%d significant with defined lag shown, %d of %d behaviours shown; dot area ~ neurons/behaviour', ...
            R{1}.dataset_id, nPlotted, nTotal, nShown, nBehaviours);
    else
        titleText = sprintf(['%d datasets pooled -- %d/%d significant with defined lag shown, %d of %d behaviours shown; ' ...
            'dot area ~ neurons/behaviour'], numel(R), nPlotted, nTotal, nShown, nBehaviours);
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

%% LOCAL_POOLED_SIGNIFICANT Every plottable significant neuron's (lag, EV, preferred-behaviour-index), pooled across datasets.
function [lag, ev, beh, nTotal, nShown] = local_pooled_significant(R)
    lag = [];
    ev = [];
    beh = [];
    nTotal = 0;
    nShown = 0;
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
            sig = ~hasNull || any(sigThis(n, :));
            if hasNull && ~sig
                continue
            end
            x = res.best_lag_ms(n, b);
            y = 100 * res.best_ev(n, b);
            if ~isfinite(x) || ~isfinite(y)
                continue
            end
            nShown = nShown + 1;
            lag(end+1) = x; %#ok<AGROW>
            ev(end+1) = y; %#ok<AGROW>
            beh(end+1) = b; %#ok<AGROW>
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

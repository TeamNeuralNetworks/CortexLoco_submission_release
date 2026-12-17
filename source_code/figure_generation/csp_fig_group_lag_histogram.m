%% CSP_FIG_GROUP_LAG_HISTOGRAM One lag-distribution histogram per behaviour, stacked as rows.
%
%   figHandle = csp_fig_group_lag_histogram(results, style)
%   figHandle = csp_fig_group_lag_histogram(results, style, 'mode', 'all_significant')
%
% One row per behaviour (a real subplot each, sharing one x-axis and one bar
% height scale), rather than the earlier staggered-single-axis sketch this
% replaces: with a genuine per-row y-axis, a neuron count that would have
% collapsed to a barely-visible sliver in a shared staggered plot is now
% readable on its own.
%
% Each row draws that behaviour's peak-lag histogram plus three dotted
% reference lines locating the distribution three different ways:
%   mean               plain arithmetic mean of the plotted lags
%   median             plain median of the plotted lags
%   EV-weighted mean   mean lag weighted by each observation's own EV, so a
%                       neuron with a strong, well-explained peak counts for
%                       more than a barely-significant one
%
% MODE is 'preferred' (one highest-EV significant behaviour per neuron,
% matching csp_fig_kinematic_group_map) or 'all_significant' (every
% significant neuron x behaviour pair, matching its all-significant
% companion).
%
% This is deliberately a diagnostic figure, not part of csp_paper_manifest.
%
% Author: Antoine Valera

function figHandle = csp_fig_group_lag_histogram(results, style, varargin)
    arguments
        results
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct( ...
        'mode', 'all_significant', 'xlim', [-400, 400], 'bin_width_ms', 20), ...
        'csp_fig_group_lag_histogram', varargin);
    opts.mode = validatestring(opts.mode, {'preferred', 'all_significant'});

    %% pool every (dataset, neuron, behaviour) observation the requested mode selects
    R = local_as_cell(results);
    behaviours = R{1}.behaviours;
    colors = csp_behaviour_colors(behaviours, style);
    [lag, ev, behaviour] = local_records(R, opts.mode);
    nBehaviours = numel(behaviours);

    %% shared binning and a shared bar-height scale, so rows stay visually comparable
    edges = opts.xlim(1) - opts.bin_width_ms / 2 : opts.bin_width_ms : ...
        opts.xlim(2) + opts.bin_width_ms / 2;
    maxBinCount = 1;
    for b = 1:nBehaviours
        maxBinCount = max(maxBinCount, max([histcounts(lag(behaviour == b), edges), 0]));
    end

    % Each row's rotated ylabel needs vertical room proportional to its OWN
    % text length, not just a fixed per-row constant -- a short "R swing"
    % fits fine at a modest row height, but a longer "right_ankle [angle]"
    % ran taller than that same row height and visibly bled into the row
    % above it. Size every row off the single longest label instead.
    maxLabelChars = max(cellfun(@numel, behaviours));
    rowHeight = 0.16 + 0.012 * maxLabelChars;
    figHandle = csp_new_figure(style, 'Group lag histograms', 'single', rowHeight * nBehaviours + 0.18);
    tl = tiledlayout(figHandle, nBehaviours, 1, 'Padding', 'compact', 'TileSpacing', 'loose');

    %% one row per behaviour: histogram + mean/median/EV-weighted-mean dotted lines
    legendHandles = gobjects(1, 3);
    legendLabels = {'mean', 'median', 'EV-weighted mean'};
    legendDrawn = false;
    for b = 1:nBehaviours
        ax = nexttile(tl);
        hold(ax, 'on');

        inB = behaviour == b;
        values = lag(inB);
        n = numel(values);

        histogram(ax, values, edges, 'FaceColor', colors(b, :), 'EdgeColor', colors(b, :), ...
            'FaceAlpha', 0.78, 'LineWidth', 0.25, 'HandleVisibility', 'off');
        xline(ax, 0, 'Color', [0.72, 0.72, 0.72], 'LineWidth', 0.6, 'HandleVisibility', 'off');

        if n > 0
            weights = ev(inB);
            markerValues = [mean(values), median(values), sum(values .* weights) / sum(weights)];
            % Gray/black/behaviour-colour: the same colour already marking this row
            % (bars, y-label) also marks its EV-weighted line, so the eye can match
            % "this row's own weighted mean" without re-reading the legend.
            markerColors = [0.55, 0.55, 0.55; 0.05, 0.05, 0.05; colors(b, :)];
            handles = gobjects(1, 3);
            for m = 1:3
                handles(m) = xline(ax, markerValues(m), ':', 'Color', markerColors(m, :), ...
                    'LineWidth', 1.5);
            end
            if ~legendDrawn
                legendHandles = handles;
                legendDrawn = true;
            end
        end

        xlim(ax, opts.xlim);
        ylim(ax, [0, maxBinCount * 1.15]);
        % A rotated two-line "name\n(n=X)" ylabel runs the full row height and,
        % for long kinematic-target names, overflowed into the row above it --
        % one line for the (rotated) name, and n as a small non-rotated
        % in-axes label instead keeps every row self-contained regardless of
        % name length.
        ylabel(ax, behaviours{b}, 'Interpreter', 'none', 'FontSize', style.font_size - 1);
        text(ax, opts.xlim(1) + 0.02 * diff(opts.xlim), maxBinCount * 1.15 * 0.92, ...
            sprintf('n=%d', n), 'FontSize', style.font_size - 2, ...
            'Color', [0.35, 0.35, 0.35], 'VerticalAlignment', 'top');
        box(ax, 'off');
        if b == nBehaviours
            xlabel(ax, 'Lag (ms)      \leftarrow neuron leads      neuron follows \rightarrow');
        else
            set(ax, 'XTickLabel', []);
        end
    end

    if legendDrawn
        lg = legend(ax, legendHandles, legendLabels, 'Orientation', 'horizontal', ...
            'Box', 'off', 'FontSize', style.font_size - 1);
        lg.Layout.Tile = 'north';
    end

    modeLabel = strrep(opts.mode, '_', ' ');
    title(tl, sprintf('%d dataset(s) pooled -- %s', numel(R), modeLabel), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_RECORDS The same observation sets used by the two group-map variants.
function [lag, ev, behaviour] = local_records(R, mode)
    lag = [];
    ev = [];
    behaviour = [];
    for r = 1:numel(R)
        res = R{r};
        if ~res.null.computed
            continue
        end
        sig = res.null.p_value < res.null.alpha;
        for n = 1:numel(res.cluster_ids)
            if strcmp(mode, 'preferred')
                [~, b] = csp_preferred_behaviour_index(res.best_ev(n, :), sig(n, :));
                selected = b;
            else
                selected = find(sig(n, :));
            end
            for b = selected(:)'
                x = res.best_lag_ms(n, b);
                y = 100 * res.best_ev(n, b);
                % Only isfinite, matching csp_fig_group_channel_pairs.m's own
                % significant-pair count exactly (see csp_fig_neuron_roster.m
                % for the identical fix and why: an undocumented y<=0 filter
                % here used to silently drop a significant pair from this
                % histogram's n without dropping it from channel_pairs' bar
                % for the same behaviour, so the two counts disagreed for no
                % documented reason). x must stay finite -- no defined lag
                % means no bin to place this pair in at all, not a judgment
                % about whether it counts as significant.
                if ~isfinite(x) || ~isfinite(y)
                    continue
                end
                lag(end+1) = x; %#ok<AGROW>
                ev(end+1) = y; %#ok<AGROW>
                behaviour(end+1) = b; %#ok<AGROW>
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

%% CSP_FIG_KERNEL_SHAPES The fitted response to each step event, neuron by neuron.
%
%   figHandle = csp_fig_kernel_shapes(results, style)
%   figHandle = csp_fig_kernel_shapes(results, style)   % via csp_show
%
% One panel per neuron, showing the four kernels the model fitted jointly:
% k_b(tau) is how much channel b's event adds to this neuron's rate tau
% milliseconds later. Negative tau means the neuron fires BEFORE the event
% (preparatory / motor), positive that it fires after (sensory / reafferent) --
% the same sign convention as the PLS lag grid.
%
% These are not four separate lag curves. They were estimated in competition, so
% a channel's kernel already excludes whatever the other three could account
% for. That is what makes a flat kernel informative: it says this channel adds
% nothing once the rest of the cycle is known, which a per-channel correlation
% can never say.
%
% The bar beside each panel repeats that neuron's variance partition, so the
% kernel and the number it earns are read together. A tall kernel next to an
% almost entirely grey bar is the signature of a neuron carried by the shared
% rhythm.
%
% Neurons are ordered by full-model R2 and the best 'max_neurons' are drawn.
%
% Author: Antoine Valera

function figHandle = csp_fig_kernel_shapes(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    maxNeurons = 6;
    behaviours = results.behaviours;
    B = numel(behaviours);
    colors = csp_behaviour_colors(behaviours, style);
    sharedColor = [0.72 0.72 0.72];
    taps = results.taps_ms;

    %% pick the neurons the model has anything to say about
    % Only neurons whose window could be placed, as in csp_fig_kernel_partition:
    % a truncated window's kernels are not a result the paper reports.
    order = local_placed_order(results);
    shown = order(1:min(maxNeurons, numel(order)));
    nShown = numel(shown);
    nCols = min(3, nShown);
    nRows = ceil(nShown / nCols);

    figHandle = csp_new_figure(style, 'Event kernels', 'double', 0.34 * nRows + 0.08);
    layout = tiledlayout(figHandle, nRows, nCols, ...
        'Padding', 'compact', 'TileSpacing', 'compact');

    hasNull = results.null.computed;

    for k = 1:nShown
        n = shown(k);
        ax = nexttile(layout);
        hold(ax, 'on');

        %% the four kernels, drawn in competition as they were fitted
        yline(ax, 0, ':', 'Color', [0.6 0.6 0.6], 'HandleVisibility', 'off');
        xline(ax, 0, '-', 'Color', [0.8 0.8 0.8], 'HandleVisibility', 'off');
        handles = gobjects(1, B);
        for b = 1:B
            trace = reshape(results.kernels(n, b, :), 1, []);
            % A kernel whose unique variance cleared the null is drawn heavier:
            % the reader should be able to find the load-bearing curve without
            % cross-referencing the legend against a p-value table.
            width = style.line_width;
            if hasNull && results.null.unique.p_value(n, b) < results.null.alpha
                width = 2.2 * style.line_width;
            end
            handles(b) = plot(ax, taps, trace, '-', 'Color', colors(b, :), ...
                'LineWidth', width);
        end

        xlim(ax, [taps(1), taps(end)]);
        title(ax, sprintf('#%d  R^2=%.3f  shared %.0f%%', ...
            results.cluster_ids(n), results.ev_full(n), ...
            100 * results.shared_fraction(n)), ...
            'FontWeight', 'normal', 'FontSize', style.font_size);
        box(ax, 'off');

        %% the same neuron's partition, inset in the corner
        local_partition_inset(ax, results.unique_ev(n, :), results.shared_ev(n), ...
            colors, sharedColor);

        if k > nShown - nCols
            xlabel(ax, '\tau (ms)   \leftarrow leads   follows \rightarrow');
        end
        if mod(k - 1, nCols) == 0
            % A continuous channel (e.g. a joint angle) was z-scored before the
            % fit, so its weight is per SD of that channel, not per onset.
            if isfield(results, 'channel_is_event') && ~any(results.channel_is_event)
                ylabel(ax, 'kernel weight (per SD)');
            elseif isfield(results, 'channel_is_event') && ~all(results.channel_is_event)
                ylabel(ax, 'kernel weight (per onset / per SD)');
            else
                ylabel(ax, 'kernel weight');
            end
        end
        if k == 1
            legend(ax, handles, behaviours, 'Location', 'northwest', 'Box', 'off', ...
                'Interpreter', 'none', 'FontSize', max(5, style.font_size - 2));
        end
    end

    sgtitle(layout, sprintf('%s -- fitted jointly, %s', ...
        results.dataset_id, local_window_note(results)), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_WINDOW_NOTE How the kernel window stands relative to the step cycle.
%
% Three readings, and the difference matters. A window as wide as the cycle wraps:
% its two ends are the same moment of the gait, so a kernel peaking against an
% edge has its maximum ON the seam rather than outside the model, and an edge peak
% is not a truncated response. A window wider than the cycle is aliased and its
% latencies are one member of a family. A narrower one is simply a window, and a
% kernel that has not returned to zero at an edge really has been cut short.
function note = local_window_note(results)
    span = results.kernel_span_ms;
    cycle = results.cycle_period_ms;
    if ~isfinite(cycle)
        note = sprintf('%.0f ms window', span);
    elseif span > 1.15 * cycle
        note = sprintf(['%.0f ms window over a %.0f ms cycle -- ALIASED, ' ...
            'latencies are one of several'], span, cycle);
    elseif span > 0.85 * cycle
        note = sprintf(['%.0f ms window, one %.0f ms step cycle, so its two ' ...
            'edges are the same phase'], span, cycle);
    else
        note = sprintf('%.0f ms window inside a %.0f ms step cycle', span, cycle);
    end
end

%% LOCAL_PARTITION_INSET A small stacked bar of this neuron's variance partition.
%
% Drawn in axes-normalised coordinates along the top of the panel so it scales
% with whatever y-range the kernels happen to need.
function local_partition_inset(ax, uniqueEv, sharedEv, colors, sharedColor)
    segments = [max(0, uniqueEv), max(0, sharedEv)];
    total = sum(segments);
    if ~isfinite(total) || total <= 0
        return
    end

    yl = ylim(ax);
    xl = xlim(ax);
    span = yl(2) - yl(1);
    y0 = yl(2) - 0.10 * span;
    y1 = yl(2) - 0.02 * span;
    xStart = xl(1) + 0.55 * (xl(2) - xl(1));
    width = 0.42 * (xl(2) - xl(1));

    segColors = [colors; sharedColor];
    x = xStart;
    for k = 1:numel(segments)
        w = width * segments(k) / total;
        if w <= 0; continue; end
        patch(ax, [x x+w x+w x], [y0 y0 y1 y1], segColors(k, :), ...
            'EdgeColor', 'none', 'HandleVisibility', 'off');
        x = x + w;
    end
    ylim(ax, yl);
end

%% LOCAL_PLACED_ORDER Neurons by full-model R2, best first, leaving out any whose positioned window could not be placed.
function order = local_placed_order(results)
    rank = results.ev_full(:);
    if isfield(results, 'window_contains_top2')
        % 0 = no window could hold the two leading peaks; NaN = fixed mode, kept
        rank(results.window_contains_top2(:) == 0) = NaN;
    end
    [~, order] = sort(rank, 'descend', 'MissingPlacement', 'last');
    % drop the excluded neurons unless nothing else is left to draw
    if any(isfinite(rank))
        order = order(isfinite(rank(order)));
    end
end

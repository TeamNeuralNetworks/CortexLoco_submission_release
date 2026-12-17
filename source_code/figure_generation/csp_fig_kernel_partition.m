%% CSP_FIG_KERNEL_PARTITION Where each neuron's explainable variance actually lives.
%
%   figHandle = csp_fig_kernel_partition(results, style)
%
% PANEL A. One horizontal bar per neuron, split into the variance each step
% channel uniquely explains plus the variance the four of them only explain
% together. The bar's total length is the full model's held-out R2. Reading it
% is the whole point: a long bar that is mostly grey means the neuron is firmly
% coupled to the step cycle and the cycle's fixed event order makes it
% impossible to say which event -- a fact about this gait, not a failure of the
% fit. A bar with a long coloured segment is a neuron with genuinely
% event-specific structure, and the colour names the event.
%
% WHICH NEURONS. Only neurons whose window could be placed (window_contains_top2
% is not 0): a window that could not hold the two leading peaks truncates the
% partition, and the report and the reference-table export leave those out
% too. A channel is marked significant only for a neuron whose whole model is
% coupled (null.full p < alpha); the title's coupled count is
% csp_report_values' kernel_n_coupled.
%
% PANEL B. The same neurons seen the way a single-channel analysis would see
% them. Each open marker is the R2 of that channel ALONE -- the gross
% association a raw PLS EV also reports, inflated by the shared rhythm -- and
% the filled marker below it is what survives once the other three channels are
% in the model. The drop between the two is how much of the apparent association
% the rest of the gait cycle already accounted for.
%
% Accepts one results struct or a cell array of them; a cell array pools every
% dataset onto the same axes.
%
% Author: Antoine Valera

function figHandle = csp_fig_kernel_partition(results, style)
    arguments
        results
        style struct = csp_figure_style()
    end

    R = local_as_cell(results);
    behaviours = R{1}.behaviours;
    B = numel(behaviours);
    colors = csp_behaviour_colors(behaviours, style);
    sharedColor = [0.72 0.72 0.72];

    %% pool the neurons and sort them by how much the model explains at all
    maxRows = 40;
    [uniqueEv, sharedEv, evFull, evSingle, labels, sig, nCoupled] = local_pool(R, B);
    nPooled = numel(evFull);
    [~, order] = sort(evFull, 'descend', 'MissingPlacement', 'last');
    % One row per neuron stops being readable long before a pooled group fits on a
    % page, and the tail is all neurons the model explains nothing about. Keep the
    % top rows and say in the title how many were dropped, rather than emitting a
    % half-metre figure whose lower two thirds are blank.
    order = order(1:min(maxRows, nPooled));
    nNeurons = numel(order);

    figHandle = csp_new_figure(style, 'Kernel variance partition', 'double', ...
        min(1.35, max(0.42, 0.030 * nNeurons + 0.22)));
    layout = tiledlayout(figHandle, 1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% panel A: the partition itself, one stacked bar per neuron
    axA = nexttile(layout);
    hold(axA, 'on');
    local_stacked_bars(axA, uniqueEv(order, :), sharedEv(order), colors, sharedColor);
    set(axA, 'YTick', 1:nNeurons, 'YTickLabel', labels(order), ...
        'YDir', 'reverse', 'TickLabelInterpreter', 'none', ...
        'FontSize', max(5, style.font_size - 2));
    ylim(axA, [0.4, nNeurons + 0.6]);
    xline(axA, 0, 'Color', [0.4 0.4 0.4], 'LineWidth', 0.6);
    xlabel(axA, 'Held-out R^2 (within-trial)');
    title(axA, 'Unique per channel, and what stays shared', ...
        'FontWeight', 'normal', 'FontSize', style.title_font_size);
    box(axA, 'off');

    handles = gobjects(1, B + 1);
    for b = 1:B
        handles(b) = patch(axA, NaN, NaN, colors(b, :), 'EdgeColor', 'none');
    end
    handles(B + 1) = patch(axA, NaN, NaN, sharedColor, 'EdgeColor', 'none');
    % One row fits the four onset channels + shared; more (e.g. six joint angles
    % with longer names) would run off the panel, so they wrap to three a row.
    if B + 1 <= 5
        nLegendColumns = B + 1;
    else
        nLegendColumns = 3;
    end
    legend(axA, handles, [behaviours(:)', {'shared'}], 'Location', 'southoutside', ...
        'Orientation', 'horizontal', 'NumColumns', nLegendColumns, 'Box', 'off', ...
        'Interpreter', 'none', 'FontSize', max(5, style.font_size - 1));

    %% panel B: alone versus in competition, per (neuron, channel)
    axB = nexttile(layout);
    hold(axB, 'on');
    local_alone_vs_unique(axB, evSingle(order, :), uniqueEv(order, :), colors, ...
        sig(order, :), style);
    set(axB, 'YTick', 1:nNeurons, 'YTickLabel', [], 'YDir', 'reverse');
    ylim(axB, [0.4, nNeurons + 0.6]);
    xline(axB, 0, 'Color', [0.4 0.4 0.4], 'LineWidth', 0.6);
    xlabel(axB, 'Held-out R^2:  \circ channel alone   \bullet unique to it');
    title(axB, 'What the shared rhythm was worth', ...
        'FontWeight', 'normal', 'FontSize', style.title_font_size);
    box(axB, 'off');

    sgtitle(layout, local_title(R, nPooled, nNeurons, nCoupled), 'Interpreter', 'none', ...
        'FontSize', style.title_font_size);
end

%% LOCAL_STACKED_BARS Positive segments stacked rightward, negative ones leftward.
%
% A unique contribution can be slightly negative through held-out noise. Stacking
% it into the positive pile would shorten the bar in a way that reads as "this
% channel explains less than nothing", so negative segments are drawn to the left
% of zero where they are visibly a noise term and not part of the total.
function local_stacked_bars(ax, uniqueEv, sharedEv, colors, sharedColor)
    nNeurons = size(uniqueEv, 1);
    B = size(uniqueEv, 2);

    for n = 1:nNeurons
        right = 0;
        left = 0;
        segments = [uniqueEv(n, :), sharedEv(n)];
        segColors = [colors; sharedColor];

        for k = 1:B + 1
            value = segments(k);
            if ~isfinite(value) || value == 0; continue; end
            if value > 0
                local_bar(ax, right, right + value, n, segColors(k, :), 1);
                right = right + value;
            else
                local_bar(ax, left + value, left, n, segColors(k, :), 0.35);
                left = left + value;
            end
        end
    end
end

%% LOCAL_BAR One horizontal patch spanning [x0, x1] on row n.
function local_bar(ax, x0, x1, n, color, alpha)
    patch(ax, [x0 x1 x1 x0], n + [-0.38 -0.38 0.38 0.38], color, ...
        'EdgeColor', 'none', 'FaceAlpha', alpha, 'HandleVisibility', 'off');
end

%% LOCAL_ALONE_VS_UNIQUE Paired markers per (neuron, channel), joined by the drop between them.
function local_alone_vs_unique(ax, evSingle, uniqueEv, colors, sig, style)
    [nNeurons, B] = size(evSingle);
    % Fan the four channels across the row so their pairs do not overprint.
    offsets = linspace(-0.26, 0.26, B);

    for n = 1:nNeurons
        for b = 1:B
            y = n + offsets(b);
            if ~isfinite(evSingle(n, b)) || ~isfinite(uniqueEv(n, b)); continue; end
            plot(ax, [uniqueEv(n, b), evSingle(n, b)], [y y], '-', ...
                'Color', [colors(b, :), 0.45], 'LineWidth', 0.8, ...
                'HandleVisibility', 'off');
            plot(ax, evSingle(n, b), y, 'o', 'MarkerSize', style.marker_size - 1, ...
                'MarkerEdgeColor', colors(b, :), 'MarkerFaceColor', 'none', ...
                'HandleVisibility', 'off');
            % A filled marker means the unique term cleared the surrogate null;
            % an open one means it did not, or that no null was computed.
            face = 'none';
            if sig(n, b); face = colors(b, :); end
            plot(ax, uniqueEv(n, b), y, 'o', 'MarkerSize', style.marker_size - 1, ...
                'MarkerEdgeColor', colors(b, :), 'MarkerFaceColor', face, ...
                'HandleVisibility', 'off');
        end
    end
end

%% LOCAL_POOL Concatenate the per-neuron quantities across one or more datasets.
function [uniqueEv, sharedEv, evFull, evSingle, labels, sig, nCoupled] = local_pool(R, B)
    uniqueEv = zeros(0, B);
    evSingle = zeros(0, B);
    sig = false(0, B);
    sharedEv = [];
    evFull = [];
    labels = {};

    nCoupled = 0;
    for r = 1:numel(R)
        res = R{r};
        % Only neurons whose window could be placed: a positioned window that
        % could not hold the two leading peaks gives a truncated partition,
        % which the report and the reference-table export both leave out.
        placed = true(numel(res.cluster_ids), 1);
        if isfield(res, 'window_contains_top2')
            placed = ~(res.window_contains_top2(:) == 0);
        end
        rowsKept = find(placed)';
        n = numel(rowsKept);
        uniqueEv = [uniqueEv; res.unique_ev(rowsKept, :)];    %#ok<AGROW>
        evSingle = [evSingle; res.ev_single(rowsKept, :)];    %#ok<AGROW>
        sharedEv = [sharedEv; res.shared_ev(rowsKept)];       %#ok<AGROW>
        evFull   = [evFull;   res.ev_full(rowsKept)];         %#ok<AGROW>

        if res.null.computed
            % a channel is only marked significant for a neuron whose whole
            % model is coupled, the rule csp_report_values counts with
            uniqueSig = res.null.unique.p_value(rowsKept, :) < res.null.alpha;
            coupled = res.null.full.p_value(rowsKept) < res.null.alpha;
            uniqueSig(~coupled(:), :) = false;
            sig = [sig; uniqueSig];                           %#ok<AGROW>
            nCoupled = nCoupled + nnz(coupled);
        else
            sig = [sig; false(n, B)];                         %#ok<AGROW>
        end

        for k = rowsKept
            if isscalar(R)
                labels{end+1} = sprintf('%d', res.cluster_ids(k)); %#ok<AGROW>
            else
                labels{end+1} = sprintf('%s #%d', res.mouse_id, res.cluster_ids(k)); %#ok<AGROW>
            end
        end
    end
end

%% LOCAL_TITLE Who is shown, how many were pooled, and how many the model explains.
function text = local_title(R, nPooled, nShown, nCoupled)
    if isscalar(R)
        who = R{1}.dataset_id;
    else
        who = sprintf('%d datasets pooled', numel(R));
    end

    % nCoupled is csp_report_values' kernel_n_coupled for the same neurons
    text = sprintf('%s -- %d neurons with a placed window, %d coupled (whole-model null)', ...
        who, nPooled, nCoupled);
    if nShown < nPooled
        text = sprintf('%s (best %d shown)', text, nShown);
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

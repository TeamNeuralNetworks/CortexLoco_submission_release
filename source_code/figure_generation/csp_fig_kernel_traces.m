%% CSP_FIG_KERNEL_TRACES Where each bump in the firing rate came from.
%
%   figHandle = csp_fig_kernel_traces(results, style)
%
% The decomposition in the time domain, drawn on the side of the data the
% question is actually about: the neuron.
%
% Each translucent band is that neuron's own fitted response to one step
% channel: band b at time t is sum_tau k_b(tau) * event_b(t - tau). The top of
% the stack is the model's account of the firing rate; the black line is the
% rate itself. Every step contributes its full share to the bands, whether or
% not it was a typical step.
%
% What to look for. Where one colour carries the whole bump, that neuron's
% activity is attributable to one event. Where all four bands rise together, the
% decomposition is telling you the same thing the grey segment of
% csp_fig_kernel_partition does: the events are too tightly interlocked here for
% the data to say which one it was.
%
% The bands are the fold-averaged fitted decomposition, so their sum is drawn as
% the model line and is internally consistent with them; the R2 in each title is
% the held-out score from csp_event_kernel_fit, which is the number that should
% be believed.
%
% The view is the busiest window of the longest UNBROKEN run of analysis rows.
% Concatenating across a segment boundary would draw a continuous walk that never
% happened, so the figure declines to.
%
% CONTINUOUS CHANNELS (E.G. KINEMATICS)
% A kernel model fitted on continuous channels (joint angles) has no onsets to
% tick. The top tile then draws each channel as the z-scored trace the model was
% given, one row per channel, and "busiest" means the stretch where those
% channels move the most. results.channel_is_event says which is which; a
% result written before that field existed is all onset channels.
%
% Author: Antoine Valera

function figHandle = csp_fig_kernel_traces(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    windowS = 4;
    maxNeurons = 3;

    behaviours = results.behaviours;
    colors = csp_behaviour_colors(behaviours, style);
    % Onset impulse channel or continuous one, per channel; older results only
    % ever held onset channels.
    isEvent = local_channel_is_event(results);

    %% choose the neurons and the stretch of time to show
    % Only neurons whose window could be placed, as in csp_fig_kernel_partition:
    % a truncated window's decomposition is not a result the paper reports.
    order = local_placed_order(results);
    shown = order(1:min(maxNeurons, numel(order)));
    view = local_view_rows(results, windowS, isEvent);

    t = results.analysis_time(view);
    events = results.event_impulses(view, :);

    nTiles = numel(shown) + 1;
    figHandle = csp_new_figure(style, 'Kernel decomposition', 'double', ...
        0.20 * nTiles + 0.10);
    layout = tiledlayout(figHandle, nTiles, 1, ...
        'Padding', 'compact', 'TileSpacing', 'compact');

    axes_ = gobjects(nTiles, 1);

    %% top tile: the predictors themselves, so every band can be traced to its source
    axes_(1) = nexttile(layout);
    local_plot_events(axes_(1), t, events, behaviours, colors, isEvent);

    %% one tile per neuron: stacked per-channel contributions under the real rate
    for k = 1:numel(shown)
        axes_(k + 1) = nexttile(layout);
        local_plot_neuron(axes_(k + 1), t, results, shown(k), view, ...
            behaviours, colors, style);
    end

    linkaxes(axes_, 'x');
    xlim(axes_(1), [t(1), t(end)]);
    set(axes_(1:end-1), 'XTickLabel', []);
    xlabel(axes_(end), 'Concatenated analysis time (s)');

    % "event" for onset channels, as it has always read; "channel" otherwise
    if all(isEvent)
        sourceWord = 'event';
    else
        sourceWord = 'channel';
    end
    sgtitle(layout, sprintf(['%s -- each band is the neuron''s own fitted ' ...
        'response to one %s'], results.dataset_id, sourceWord), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_CHANNEL_IS_EVENT Which channels are onset impulse trains; all of them for a result predating the field.
function isEvent = local_channel_is_event(results)
    if isfield(results, 'channel_is_event')
        isEvent = logical(results.channel_is_event(:)');
    else
        isEvent = true(1, numel(results.behaviours));
    end
end

%% LOCAL_VIEW_ROWS The busiest window inside the longest unbroken run of analysis rows.
%
% analysis_rows skips the margin at both ends of every behaviour segment, so the
% stored rows are contiguous only in runs. Plotting across a break would join two
% moments that are seconds apart in the recording.
function view = local_view_rows(results, windowS, isEvent)
    rows = results.analysis_rows(:);
    breaks = [0; find(diff(rows) > 1); numel(rows)];
    [~, longest] = max(diff(breaks));
    runStart = breaks(longest) + 1;
    runStop = breaks(longest + 1);
    run = (runStart:runStop)';

    %% inside that run, centre on the stretch carrying the most activity
    sr = 1 / median(diff(results.analysis_time(run)));
    win = max(1, round(windowS * sr));
    if numel(run) <= win
        view = run;
        return
    end
    % Onset channels count their onsets; continuous channels (already z-scored,
    % so comparable) count how far they move. A result mixes the two only if
    % its behaviour_spec did, and then both kinds of activity are wanted.
    predictors = results.event_impulses(run, :);
    activity = sum(predictors(:, isEvent) > 0, 2);
    if any(~isEvent)
        movement = abs(diff(predictors(:, ~isEvent), 1, 1));
        activity = activity + sum([zeros(1, nnz(~isEvent)); movement], 2, 'omitnan');
    end
    score = movsum(activity, [win - 1, 0]);
    [~, stopIdx] = max(score);
    startIdx = max(1, stopIdx - win + 1);
    view = run(startIdx:min(numel(run), startIdx + win - 1));
end

%% LOCAL_PLOT_EVENTS One row per behaviour channel: onset ticks, or the continuous trace.
function local_plot_events(ax, t, events, behaviours, colors, isEvent)
    hold(ax, 'on');
    B = numel(behaviours);
    for b = 1:B
        if isEvent(b)
            %% onset channel: one tick per onset
            hits = find(events(:, b) > 0);
            if isempty(hits); continue; end
            x = [t(hits)'; t(hits)'; nan(1, numel(hits))];
            y = repmat([b - 0.34; b + 0.34; NaN], 1, numel(hits));
            plot(ax, x(:), y(:), '-', 'Color', colors(b, :), 'LineWidth', 1.4, ...
                'HandleVisibility', 'off');
        else
            %% continuous channel: its z-scored trace, scaled to fill its own row
            % The y axis runs downward (row 1 on top), so the trace is negated
            % to keep "larger value" pointing up on screen.
            trace = events(:, b);
            peak = max(abs(trace), [], 'omitnan');
            if ~(isfinite(peak) && peak > 0); continue; end
            plot(ax, t, b - 0.34 * trace / peak, '-', 'Color', colors(b, :), ...
                'LineWidth', 1.0, 'HandleVisibility', 'off');
        end
    end
    ylim(ax, [0.4, B + 0.6]);
    set(ax, 'YTick', 1:B, 'YTickLabel', behaviours, 'YDir', 'reverse', ...
        'TickLabelInterpreter', 'none');
    if all(isEvent)
        title(ax, 'Step onsets', 'FontWeight', 'normal');
    elseif ~any(isEvent)
        title(ax, 'Behaviour channels (z-scored, each scaled to its own row)', 'FontWeight', 'normal');
    else
        title(ax, 'Step onsets and behaviour channels (z-scored, each scaled to its own row)', ...
            'FontWeight', 'normal');
    end
    box(ax, 'off');
end

%% LOCAL_PLOT_NEURON One neuron's rate with the four fitted contributions stacked under it.
function local_plot_neuron(ax, t, results, n, view, behaviours, colors, style)
    hold(ax, 'on');
    B = numel(behaviours);

    % The fit partialled out each trial's mean rate, so both the observed trace
    % and the bands are shown on that same within-trial axis; adding the offset
    % back would shift the black line off a stack that starts at zero.
    observed = results.observed_rate(view, n) - results.trial_mean_rate(view, n);
    contributions = reshape(results.channel_contribution(view, n, :), [], B);

    %% stack the bands in the order the kernels peak, so the panel reads in gait order
    [~, bandOrder] = sort(results.peak_tap_ms(n, :));
    handles = gobjects(1, B + 2);
    labels = cell(1, B + 2);

    cumulative = zeros(numel(view), 1);
    for si = 1:B
        b = bandOrder(si);
        next = cumulative + contributions(:, b);
        handles(si) = patch(ax, [t; flipud(t)], [cumulative; flipud(next)], ...
            colors(b, :), 'EdgeColor', 'none', 'FaceAlpha', 0.30);
        % The legend uses the TeX interpreter (for R^{2}), so an underscore in a
        % channel name (right_ankle) must be escaped or it turns into a subscript.
        labels{si} = sprintf('%s (peak %+.0f ms, unique R^{2}=%.3f)', strrep(behaviours{b}, '_', '\_'), ...
            results.peak_tap_ms(n, b), results.unique_ev(n, b));
        cumulative = next;
    end

    handles(B + 1) = plot(ax, t, observed, '-', 'Color', [0.10 0.10 0.10], ...
        'LineWidth', style.line_width);
    labels{B + 1} = 'observed rate';

    handles(B + 2) = plot(ax, t, cumulative, '-', 'Color', [0.85 0.20 0.55], ...
        'LineWidth', 1.6 * style.line_width);
    labels{B + 2} = 'model (sum of bands)';

    yline(ax, 0, ':', 'Color', [0.6 0.6 0.6], 'HandleVisibility', 'off');
    ylabel(ax, sprintf('#%d', results.cluster_ids(n)));
    title(ax, sprintf('#%d -- held-out R^2 = %.3f, %.0f%% of it shared', ...
        results.cluster_ids(n), results.ev_full(n), ...
        100 * results.shared_fraction(n)), 'FontWeight', 'normal');
    box(ax, 'off');

    legend(ax, handles, labels, 'Location', 'eastoutside', 'Box', 'off', ...
        'Interpreter', 'tex', 'FontSize', max(5, style.font_size - 2));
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

%% CSP_FIG_NEURON_PSTH One tile per neuron, all event channels overlaid.
%
%   figHandle = csp_fig_neuron_psth(results, style)
%   figHandle = csp_fig_neuron_psth(results, style, 'neurons', [3 7 11])
%   figHandle = csp_fig_neuron_psth(results, style, 'max_neurons', 16)
%
% Null-standardized firing rate against time from event onset, one
% coloured line per event channel. The dashed line is the shuffle threshold when
% a null was computed; a neuron whose trace crosses it is time-locked to that
% event.
%
% Neurons are ordered by peak |z| among cells with enough spikes for that
% statistic to mean anything. The spike count is printed in every tile so the
% reader can audit sparse units without opening the data.
%
% READ ACROSS THE FOUR LINES, NOT ONE AT A TIME. The step events follow one
% another in a near-fixed order, so a neuron modulated at all tends to show a
% bump on every channel, displaced in time. Four crossings is the signature of
% gait coupling, not of encoding four things.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_neuron_psth(results, style, varargin)
    arguments
        results struct
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end

    opts = local_parse(varargin{:});
    [z, zLabel, hasNull] = csp_psth_figure_data(results);
    neurons = local_pick(results, opts, z);

    t = results.time_ms;
    events = results.events;
    colors = csp_behaviour_colors(events, style);

    nPanels = numel(neurons);
    nCols = min(4, nPanels);
    nRows = ceil(nPanels / nCols);

    figHandle = csp_new_figure(style, sprintf('PSTH per neuron: %s', results.dataset_id), ...
        'double', 0.22 * nRows + 0.12);
    tiledlayout(nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'compact');

    % One shared y range, so a tall trace in one tile is genuinely taller than a
    % short trace in another rather than an artefact of per-tile autoscaling.
    %
    % Scaled to the true maximum over the neurons DRAWN, not to a percentile of
    % them. A percentile keeps the axis tidy at the cost of slicing the top off the
    % largest peaks -- and the height of the peak is the effect size, which is the
    % one thing this figure exists to show.
    %
    % The shuffle threshold is NOT included in the range. It routinely sits far above
    % every trace, and expanding to reach it would shrink the data into the middle of
    % the panel to make room for a line that says "nothing came close". When it falls
    % outside the axis the title says so, which carries the same information without
    % costing the traces their height.
    finite = z(neurons, :, :);
    finite = abs(finite(isfinite(finite)));
    yMax = max(finite, [], 'omitnan') * 1.05;
    if ~isfinite(yMax) || yMax <= 0; yMax = 1; end

    thresholdOffScale = false;
    if hasNull
        thresholds = results.null.threshold_z(neurons, :);
        thresholdOffScale = all(abs(thresholds(isfinite(thresholds))) > yMax);
    end

    %% one panel per neuron, every event channel overlaid on a shared y-scale
    lineHandles = gobjects(1, numel(events));
    for k = 1:nPanels
        n = neurons(k);
        ax = nexttile;
        hold(ax, 'on');
        yline(ax, 0, 'Color', [0.85 0.85 0.85], 'LineWidth', 0.4);
        xline(ax, 0, 'Color', [0.6 0.6 0.6], 'LineWidth', 0.6);

        for e = 1:numel(events)
            h = plot(ax, t, squeeze(z(n, e, :)), '-', ...
                'Color', colors(e, :), 'LineWidth', style.line_width);
            if ~isgraphics(lineHandles(e)); lineHandles(e) = h; end
        end

        if hasNull
            thr = max(results.null.threshold_z(n, :));
            yline(ax, thr, '--', 'Color', style.null_color, 'LineWidth', 0.5);
            yline(ax, -thr, '--', 'Color', style.null_color, 'LineWidth', 0.5);
        end

        [peakZ, peakEvent] = local_title_peak(results, z, n);
        title(ax, sprintf('#%d  %s  |z|=%.1f  (%d sp)', results.cluster_ids(n), ...
            events{peakEvent}, peakZ, results.spike_counts(n)), 'Interpreter', 'none', ...
            'FontSize', style.font_size - 1, 'FontWeight', 'normal');

        xlim(ax, [t(1), t(end)]);
        ylim(ax, [-yMax, yMax]);
        box(ax, 'off');
        if k <= nPanels - nCols; set(ax, 'XTickLabel', []); else; xlabel(ax, 'Time (ms)'); end
        if mod(k - 1, nCols) ~= 0; set(ax, 'YTickLabel', []); else; ylabel(ax, zLabel); end
    end

    valid = isgraphics(lineHandles);
    lg = legend(lineHandles(valid), events(valid), 'Orientation', 'horizontal', ...
        'Box', 'off', 'FontSize', style.font_size - 1, 'Interpreter', 'none');
    lg.Layout.Tile = 'south';

    sgtitle(sprintf('%s -- %d of %d neurons, shared y scale +/-%.1f%s', ...
        results.dataset_id, nPanels, numel(results.cluster_ids), yMax, ...
        local_null_note(results, thresholdOffScale)), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_PARSE Name/value options: 'neurons', 'max_neurons', 'min_spikes_for_rank'.
function opts = local_parse(varargin)
    opts = struct('neurons', [], 'max_neurons', 12, 'min_spikes_for_rank', 200);
    opts = csp_parse_options(opts, 'csp_fig_neuron_psth', varargin);
end

%% LOCAL_PICK Explicit neurons if given, else the top peak-|z| neurons among eligible ones.
function neurons = local_pick(results, opts, z)
    if ~isempty(opts.neurons)
        neurons = opts.neurons(:)';
        return
    end
    peak = max(max(abs(z), [], 3, 'omitnan'), [], 2);

    % Rank only among neurons with enough spikes for z to be stable. If that leaves
    % too few, fall back to everything rather than returning an empty figure -- but
    % the spike count stays visible in each title either way.
    eligible = find(results.spike_counts >= opts.min_spikes_for_rank);
    if numel(eligible) < min(opts.max_neurons, numel(peak))
        eligible = (1:numel(peak))';
    end
    [~, localOrder] = sort(peak(eligible), 'descend');
    order = eligible(localOrder);
    neurons = order(1:min(opts.max_neurons, numel(order)))';
end

%% LOCAL_NULL_NOTE Explain the shuffle-threshold line, including when it's off scale.
function s = local_null_note(results, thresholdOffScale)
    if ~results.null.computed
        s = ', no null computed';
    elseif thresholdOffScale
        % The most useful thing the figure can say when nothing is close.
        s = sprintf(', %d-shuffle threshold above every trace (off scale)', ...
            results.null.n_shuffle);
    else
        s = sprintf(', dashed = %d-shuffle threshold%s', results.null.n_shuffle, ...
            local_width_note(results));
    end
end

%% LOCAL_TITLE_PEAK The event and |z| a panel title names: the strongest significant event's accepted peak, else the tallest bin.
%
% Under the legacy joint amplitude+width null the significant peak is the
% tallest one at least the minimum width, which can be lower than a narrow
% spike elsewhere in the trace; naming the tallest bin would then contradict
% the event the neuron is significant for.
function [peakZ, peakEvent] = local_title_peak(results, z, n)
    [peakZ, peakEvent] = max(max(abs(z(n, :, :)), [], 3, 'omitnan'), [], 2);
    if isfield(results, 'significant') && isfield(results, 'peak_abs_z') && any(results.significant(n, :))
        score = results.peak_abs_z(n, :);
        score(~results.significant(n, :)) = -Inf;
        [peakZ, peakEvent] = max(score);
    end
end

%% LOCAL_WIDTH_NOTE ' (peak >= N ms wide)' when the threshold is the joint amplitude+width one, else ''.
function s = local_width_note(results)
    s = '';
    if isfield(results, 'null_width_gate_bins') && results.null_width_gate_bins > 0 && ...
            isfield(results.null, 'threshold_z_amplitude')
        binMs = median(diff(results.time_ms));
        s = sprintf(' (peak >= %g ms wide)', results.null_width_gate_bins * binMs);
    end
end

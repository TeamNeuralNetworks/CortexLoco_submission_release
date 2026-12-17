%% CSP_PLOT_SYNTHETIC_GATE Fixed latency or fixed phase: the test that has to come first.
%
%   figHandle = csp_plot_synthetic_gate(demo, style)
%
% DEMO is the struct csp_demo_synthetic_encoding returns, so the answer for every
% neuron drawn here is known in advance.
%
% (a) and (b) THE PAIR THE WHOLE DESIGN TURNS ON. Two simulated neurons with the
%     SAME mean latency from R swing -- one built with a fixed 200 ms delay, the
%     other locked to a fixed fraction of the cycle that happens to equal 200 ms
%     at the median cycle duration. No lag-based analysis can separate them,
%     because on average they are the same response.
%
%     Each panel shows that neuron's mean rate aligned to R swing, computed
%     separately over cycles shorter and longer than the median. The fixed-latency
%     neuron's two curves peak together. The phase-locked neuron's peak moves
%     later in long cycles, by very nearly the amount the cycle itself lengthened.
%     That displacement is the entire evidence, and it exists only because cycle
%     duration varies.
%
% (c) THE SAME TEST FOR EVERY NEURON. The stretch index is the observed
%     displacement as a fraction of the displacement a purely phase-locked
%     response would have shown: 0 is a fixed latency, 1 is a fixed phase.
%     Markers are filled where the model explains enough of the neuron for the
%     test to mean anything, and the true category is written beside each bar.
%
% WHY IT GATES RATHER THAN CONFIRMS. csp_run_event_kernel fits kernels in
% absolute time, so it ASSUMES a fixed latency. For a phase-locked neuron that
% assumption is wrong, and the large shared term it returns is the right
% conclusion -- no channel is the answer -- reached for the wrong reason. Decide
% the category first; read a channel attribution only for the time-locked ones.
%
% And note what both rest on: with every cycle the same length there is no
% short-against-long contrast, the index is undefined, and the partition
% collapses to shared at the same moment. Their agreement on real data is not
% independent confirmation.
%
% Author: Charlotte Bichara, Antoine Valera

function figHandle = csp_plot_synthetic_gate(demo, style)
    arguments
        demo struct
        style struct = csp_figure_style()
    end

    truth = demo.truth;
    gate = demo.gate;

    %% the tie: the last fixed-latency neuron and the phase neuron built to match it
    pair = local_matched_pair(truth);

    figHandle = csp_new_figure(style, 'Synthetic: the phase/time gate', 'double', 0.40);
    layout = tiledlayout(figHandle, 1, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

    shortColor = [0.20 0.45 0.70];
    longColor  = [0.85 0.33 0.10];

    axes_ = gobjects(1, 2);
    for k = 1:numel(pair)
        axes_(k) = nexttile(layout);
        local_plot_aligned(axes_(k), demo, pair(k), shortColor, longColor, style);
        if k == 1
            ylabel(axes_(k), 'mean rate (Hz)');
            legend(axes_(k), ...
                {sprintf('short cycles (%.0f ms)', gate.mean_duration_ms(1)), ...
                 sprintf('long cycles (%.0f ms)', gate.mean_duration_ms(2))}, ...
                'Location', 'northeast', 'Box', 'off', ...
                'FontSize', max(5, style.font_size - 2));
        end
    end
    linkaxes(axes_, 'xy');

    %% (c) the index for every neuron
    ax = nexttile(layout);
    local_plot_index(ax, demo, style);

    sgtitle(layout, ['A phase-locked response moves with the cycle; a ' ...
        'fixed-latency one does not.'], 'FontSize', style.title_font_size);
end

%% LOCAL_MATCHED_PAIR The fixed-latency neuron and the phase neuron that ties with it.
%
% Found rather than hard-coded, so changing cycle_ms or the neuron list in the
% demo cannot silently make this figure draw the wrong two panels.
function pair = local_matched_pair(truth)
    spec = truth.spec;
    isEvent = strcmp({spec.locking}, 'time');
    isPhase = strcmp({spec.locking}, 'phase');

    latency = nan(1, numel(spec));
    latency(isEvent) = [spec(isEvent).latency_s] * 1000;
    medianCycle = median(truth.cycle_lengths) / truth.sr * 1000;
    latency(isPhase) = [spec(isPhase).phase] * medianCycle;

    %% the closest time/phase pair by mean latency
    eventIdx = find(isEvent);
    phaseIdx = find(isPhase);
    best = inf;
    pair = [eventIdx(1), phaseIdx(1)];
    for e = eventIdx
        for p = phaseIdx
            gap = abs(latency(e) - latency(p));
            if gap < best
                best = gap;
                pair = [e, p];
            end
        end
    end
end

%% LOCAL_PLOT_ALIGNED One neuron's mean rate aligned to the reference event, short against long cycles.
function local_plot_aligned(ax, demo, neuronIdx, shortColor, longColor, style)
    truth = demo.truth;
    hold(ax, 'on');

    % Each neuron is shown against the reference the gate chose for it. Forcing a
    % common reference would reproduce the mistake the gate exists to avoid.
    reference = demo.gate.reference(neuronIdx);
    if ~isfinite(reference); reference = 1; end

    [lagMs, curves] = local_aligned_curves(truth, demo.X, neuronIdx, reference);
    plot(ax, lagMs, curves(:, 1), '-', 'Color', shortColor, ...
        'LineWidth', 1.6 * style.line_width);
    plot(ax, lagMs, curves(:, 2), '-', 'Color', longColor, ...
        'LineWidth', 1.6 * style.line_width);

    %% mark where each group peaked, which is what the index measures
    colors = {shortColor, longColor};
    for g = 1:2
        peak = demo.gate.peak_ms(g, neuronIdx);
        if ~isfinite(peak); continue; end
        xline(ax, peak, '--', 'Color', colors{g}, 'LineWidth', 0.9, ...
            'HandleVisibility', 'off');
    end

    xlim(ax, [lagMs(1), lagMs(end)]);
    xlabel(ax, sprintf('time from %s (ms)', truth.behaviours{reference}));
    title(ax, sprintf('%s\ntruth: %s-locked, index %.2f', ...
        truth.neuron_names{neuronIdx}, truth.neuron_locking{neuronIdx}, ...
        demo.gate.index(neuronIdx)), 'FontWeight', 'normal', ...
        'Interpreter', 'none', 'FontSize', style.font_size);
    box(ax, 'off');
end

%% LOCAL_ALIGNED_CURVES Mean rate over one cycle after each reference onset, per duration group.
%
% Rebuilt here from the same rows the gate used rather than stored, because the
% curve is only the picture of a number the demo already computed and carrying a
% copy of it in the results struct would let the two drift apart.
function [lagMs, curves] = local_aligned_curves(truth, X, neuronIdx, reference)
    onsets = truth.cycle_onsets(:, reference);
    durations = truth.cycle_lengths;
    usable = isfinite(onsets);
    onsets = onsets(usable);
    durations = durations(usable);

    split = median(durations);
    groups = {durations <= split, durations > split};
    lagAxis = (0:max(durations))';
    lagMs = lagAxis / truth.sr * 1000;

    curves = nan(numel(lagAxis), 2);
    for g = 1:2
        accumulated = zeros(numel(lagAxis), 1);
        used = 0;
        for k = find(groups{g})'
            idx = onsets(k) + lagAxis;
            if idx(end) > size(X, 1); continue; end
            if any(truth.segment_id(idx) ~= truth.segment_id(onsets(k))); continue; end
            accumulated = accumulated + X(idx, neuronIdx);
            used = used + 1;
        end
        if used > 0
            curves(:, g) = accumulated / used;
        end
    end
end

%% LOCAL_PLOT_INDEX The stretch index for every neuron, against the two hypotheses.
function local_plot_index(ax, demo, style)
    gate = demo.gate;
    truth = demo.truth;
    N = numel(truth.neuron_names);
    hold(ax, 'on');

    %% the two hypotheses as reference lines, so a bar is read against them
    xline(ax, 0, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 1);
    xline(ax, 1, '-', 'Color', [0.55 0.55 0.55], 'LineWidth', 1);
    xline(ax, 0.5, ':', 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);

    for n = 1:N
        index = gate.index(n);
        if ~isfinite(index)
            text(ax, 0.5, n, 'undecided', 'HorizontalAlignment', 'center', ...
                'FontSize', max(5, style.font_size - 2), 'Color', [0.6 0.6 0.6]);
            continue
        end
        % Colour by the TRUE category and fill by whether the test was allowed to
        % decide, so a wrong call is visible as a filled marker on the wrong side.
        if strcmp(truth.neuron_locking{n}, 'phase')
            color = [0.55 0.20 0.65];
        else
            color = [0.15 0.15 0.15];
        end
        face = 'none';
        if gate.decided(n); face = color; end

        plot(ax, [0, index], [n n], '-', 'Color', [color, 0.5], 'LineWidth', 1.2);
        plot(ax, index, n, 'o', 'MarkerSize', style.marker_size + 1, ...
            'MarkerEdgeColor', color, 'MarkerFaceColor', face);
    end

    set(ax, 'YTick', 1:N, 'YTickLabel', truth.neuron_names, 'YDir', 'reverse', ...
        'TickLabelInterpreter', 'none', 'FontSize', max(5, style.font_size - 1));
    ylim(ax, [0.4, N + 0.6]);
    xlim(ax, [-0.45, 1.45]);
    set(ax, 'XTick', [0 0.5 1], 'XTickLabel', {'0 = time', '', '1 = phase'});
    xlabel(ax, 'stretch index');
    title(ax, '(c) filled = the test could decide', 'FontWeight', 'normal');
    box(ax, 'off');
end

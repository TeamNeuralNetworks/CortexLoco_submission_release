%% CSP_PLOT_SYNTHETIC_TRAP One simulated cause, four apparent associations.
%
%   figHandle = csp_plot_synthetic_trap(demo, style)
%
% DEMO is the struct csp_demo_synthetic_encoding returns, so everything drawn
% here has a known right answer.
%
% TOP. A few seconds of the simulated gait: the four step channels as ticks, and
% under them the true firing rate of the two neurons the demo builds as a
% deliberate tie. One fires at a fixed 200 ms after every R swing. The other
% fires at a fixed PHASE of the cycle which, at the median cycle duration, is
% also 200 ms after R swing. Their latency differs only in proportion to how
% much each individual cycle departs from the median, which on the page is
% almost nothing.
%
% BOTTOM. What the per-neuron lag scan says about each of them. Both get a
% confident preferred channel and a plausible lag, and for the phase-locked
% neuron that channel is an artefact: no channel is its answer. Note also that
% every driven neuron produces respectable peaks on all four channels at shifted
% lags, because the gait visits them in a fixed order -- reading the winner is
% defensible, reading the other three as evidence is not, and all four are
% equally significant against a shuffled null.
%
% The separation these panels cannot make is made in csp_plot_synthetic_gate,
% and the attribution they cannot make is made in csp_plot_synthetic_verdict.
%
% Author: Charlotte Bichara, Antoine Valera

function figHandle = csp_plot_synthetic_trap(demo, style)
    arguments
        demo struct
        style struct = csp_figure_style()
    end

    truth = demo.truth;
    behaviours = truth.behaviours;
    colors = csp_behaviour_colors(behaviours, style);

    figHandle = csp_new_figure(style, 'Synthetic: the trap', 'double', 0.62);
    layout = tiledlayout(figHandle, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% the tied pair, found from the simulation rather than hard-coded
    pair = local_matched_pair(truth);
    fixedIdx = pair(1);
    phaseIdx = pair(2);

    %% top: the simulation, with two neurons that look alike and are not
    ax = nexttile(layout, 1, [1 2]);
    local_plot_simulation(ax, truth, colors, style, pair);

    %% bottom: the lag scan on each of them
    ax1 = nexttile(layout, 3);
    local_plot_lag_curves(ax1, demo, fixedIdx, colors, style, ...
        1000 * truth.spec(fixedIdx).latency_s);
    ylabel(ax1, 'Held-out EV');

    ax2 = nexttile(layout, 4);
    local_plot_lag_curves(ax2, demo, phaseIdx, colors, style, NaN);

    linkaxes([ax1 ax2], 'y');
    legend(ax2, behaviours, 'Location', 'northeast', 'Box', 'off', ...
        'Interpreter', 'none', 'FontSize', max(5, style.font_size - 2));

    sgtitle(layout, sprintf(['Simulated gait: %d ms cycle +/- %.0f%%, ' ...
        '%g ms event jitter'], demo.opts.cycle_ms, 100 * demo.opts.cycle_cv, ...
        demo.opts.jitter_ms), 'FontSize', style.title_font_size);
end

%% LOCAL_PLOT_SIMULATION Event ticks over the true rates of the fixed-latency and phase neurons.
function local_plot_simulation(ax, truth, colors, style, pair)
    hold(ax, 'on');

    %% show one bout's worth, starting at the third cycle so the pad is off screen
    startSample = max(1, truth.cycle_starts(3) - round(0.1 * truth.sr));
    stopSample = min(numel(truth.time), startSample + round(2.6 * truth.sr));
    view = startSample:stopSample;
    t = truth.time(view);

    %% the two rates that are meant to be indistinguishable
    fixedRate = truth.rate(view, pair(1));
    phaseRate = truth.rate(view, pair(2));
    top = max([fixedRate; phaseRate]) * 1.05;

    plot(ax, t, fixedRate, '-', 'Color', [0.10 0.10 0.10], 'LineWidth', style.line_width);
    plot(ax, t, phaseRate, '-', 'Color', [0.55 0.20 0.65], 'LineWidth', style.line_width);

    %% the events that generated them, as ticks above the traces
    % Room is opened to the left of the data so the channel names sit inside the
    % axes instead of over the y tick labels.
    B = numel(truth.behaviours);
    span = t(end) - t(1);
    tickBase = top * 1.06;
    tickHeight = top * 0.075;
    for b = 1:B
        hits = view(truth.events(view, b) > 0);
        if isempty(hits); continue; end
        x = [truth.time(hits)'; truth.time(hits)'; nan(1, numel(hits))];
        y0 = tickBase + (B - b) * tickHeight;
        y = repmat([y0; y0 + tickHeight * 0.8; NaN], 1, numel(hits));
        plot(ax, x(:), y(:), '-', 'Color', colors(b, :), 'LineWidth', 1.4, ...
            'HandleVisibility', 'off');
        text(ax, t(1) - 0.015 * span, y0 + tickHeight * 0.4, ...
            truth.behaviours{b}, 'HorizontalAlignment', 'right', ...
            'Color', colors(b, :), 'FontSize', max(5, style.font_size - 2));
    end

    % Cycle boundaries make the varying duration visible; without them the phase
    % neuron's stretching latency reads as jitter rather than as the systematic
    % thing it is.
    starts = truth.cycle_starts(truth.cycle_starts >= view(1) & truth.cycle_starts <= view(end));
    for s = starts(:)'
        xline(ax, truth.time(s), ':', 'Color', [0.75 0.75 0.75], 'HandleVisibility', 'off');
    end

    xlim(ax, [t(1) - 0.11 * span, t(end)]);
    ylim(ax, [0, tickBase + B * tickHeight]);
    xlabel(ax, 'Time (s)');
    ylabel(ax, 'True rate (Hz)');
    % Outside the axes: the channel ticks occupy the top of the panel and the
    % traces fill the rest, so any inside placement lands on data.
    legend(ax, {sprintf('%s (fixed latency)', truth.neuron_names{pair(1)}), ...
                sprintf('%s (fixed phase)', truth.neuron_names{pair(2)})}, ...
        'Location', 'eastoutside', 'Box', 'off', 'FontSize', max(5, style.font_size - 2), ...
        'Interpreter', 'none');
    title(ax, ['Dotted lines are cycle boundaries. The two neurons were built ' ...
        'by different rules and look alike.'], 'FontWeight', 'normal');
    box(ax, 'off');
end

%% LOCAL_MATCHED_PAIR The fixed-latency neuron and the phase neuron that ties with it.
%
% Found from the simulation rather than hard-coded, so changing cycle_ms or the
% neuron list cannot silently make this figure draw the wrong two panels.
function pair = local_matched_pair(truth)
    spec = truth.spec;
    isEvent = strcmp({spec.locking}, 'time');
    isPhase = strcmp({spec.locking}, 'phase');
    medianCycle = median(truth.cycle_lengths) / truth.sr * 1000;

    latency = nan(1, numel(spec));
    latency(isEvent) = [spec(isEvent).latency_s] * 1000;
    latency(isPhase) = [spec(isPhase).phase] * medianCycle;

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

%% LOCAL_PLOT_LAG_CURVES Held-out EV against lag, one line per channel, with the true answer marked.
function local_plot_lag_curves(ax, demo, neuronIdx, colors, style, trueLagMs)
    hold(ax, 'on');
    lags = demo.raw.lags_ms;
    B = numel(demo.truth.behaviours);

    for b = 1:B
        curve = reshape(demo.raw.ev(neuronIdx, b, :), 1, []);
        plot(ax, lags, curve, '-', 'Color', colors(b, :), 'LineWidth', style.line_width);
        [peak, at] = max(curve, [], 'omitnan');
        plot(ax, lags(at), peak, 'o', 'MarkerSize', style.marker_size, ...
            'MarkerFaceColor', colors(b, :), 'MarkerEdgeColor', 'none', ...
            'HandleVisibility', 'off');
    end

    yline(ax, 0, ':', 'Color', [0.7 0.7 0.7], 'HandleVisibility', 'off');
    if isfinite(trueLagMs)
        xline(ax, trueLagMs, '--', 'Color', [0.2 0.2 0.2], 'LineWidth', 1, ...
            'HandleVisibility', 'off');
    end

    xlim(ax, [lags(1), lags(end)]);
    xlabel(ax, 'Lag (ms)   \leftarrow leads   follows \rightarrow');
    nHit = demo.verdict.lagScanNHit(neuronIdx);
    % Two lines: on one, the neuron name and its true answer run into the
    % neighbouring panel's title.
    title(ax, sprintf('%s\ntrue: %s  --  %d of %d channels hit', ...
        demo.truth.neuron_names{neuronIdx}, demo.truth.neuron_answer{neuronIdx}, ...
        nHit, B), 'FontWeight', 'normal', 'Interpreter', 'none', ...
        'FontSize', style.font_size);
    box(ax, 'off');
end

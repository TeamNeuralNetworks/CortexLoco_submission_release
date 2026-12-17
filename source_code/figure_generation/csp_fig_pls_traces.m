%% CSP_FIG_PLS_TRACES Observed behaviour against what each population model predicted for it.
%
%   figHandle = csp_fig_pls_traces(results, style)
%
% One tile per behaviour, over a real, continuous stretch of time: the
% observed trace in black, against the held-out prediction from each of the
% three population models (zero-lag, optimal-lag, all-lag). This is
% csp_fig_kernel_traces's counterpart for PLS, on the side of the data PLS is
% actually about: the behaviour, not the neuron. Where event_kernel decomposes
% one neuron's rate into per-channel bands, PLS predicts one behaviour jointly
% from every neuron's activity, so there is no analogous per-neuron
% decomposition here -- what there IS to compare directly is how much closer
% the prediction tracks the data as delay is added (zero -> optimal -> all).
%
% The behaviours shown are the ones the all-lag model explains best (up to 4),
% since a behaviour the population model has nothing to say about makes an
% empty panel.
%
% The view is the busiest window of the longest UNBROKEN run of analysis rows,
% by total (z-scored) activity across the shown behaviours. Concatenating
% across a segment boundary would draw a continuous walk that never happened,
% so the figure declines to, the same rule csp_fig_kernel_traces follows.
%
% Author: Antoine Valera

function figHandle = csp_fig_pls_traces(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    windowS = 4;
    maxBehaviours = 4;

    %% choose which behaviours to show and the stretch of time to show
    [~, order] = sort(results.population.all_lag_ev, 'descend', 'MissingPlacement', 'last');
    shown = order(1:min(maxBehaviours, numel(order)));
    colors = csp_behaviour_colors(results.behaviours, style);
    view = local_view_rows(results, shown, windowS);
    t = results.analysis_time(view);

    nTiles = numel(shown);
    figHandle = csp_new_figure(style, 'PLS population traces', 'double', 0.22 * nTiles + 0.10);
    layout = tiledlayout(figHandle, nTiles, 1, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% one tile per behaviour: observed against each model's held-out prediction
    axes_ = gobjects(nTiles, 1);
    for k = 1:numel(shown)
        axes_(k) = nexttile(layout);
        local_plot_behaviour(axes_(k), t, results, shown(k), view, colors(shown(k), :), style);
    end

    linkaxes(axes_, 'x');
    xlim(axes_(1), [t(1), t(end)]);
    set(axes_(1:end-1), 'XTickLabel', []);
    xlabel(axes_(end), 'Concatenated analysis time (s)');

    sgtitle(layout, sprintf('%s -- population model, observed vs held-out predicted behaviour', ...
        results.dataset_id), 'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_VIEW_ROWS The busiest window inside the longest unbroken run of analysis rows.
%
% analysis_rows skips the margin at both ends of every behaviour segment, so
% the stored rows are contiguous only in runs. Plotting across a break would
% join two moments that are seconds apart in the recording.
function view = local_view_rows(results, shown, windowS)
    rows = results.analysis_rows(:);
    breaks = [0; find(diff(rows) > 1); numel(rows)];
    [~, longest] = max(diff(breaks));
    runStart = breaks(longest) + 1;
    runStop = breaks(longest + 1);
    run = (runStart:runStop)';

    %% inside that run, centre on the stretch where the shown behaviours move the most
    sr = 1 / median(diff(results.analysis_time(run)));
    win = max(1, round(windowS * sr));
    if numel(run) <= win
        view = run;
        return
    end
    Y = results.observed_behaviour(run, shown);
    % z-scored per behaviour first, so a large-units target (e.g. a position
    % trace) cannot dominate the window choice over a small-units one (e.g. a
    % binary event channel).
    Yz = (Y - mean(Y, 1, 'omitnan')) ./ max(std(Y, 0, 1, 'omitnan'), eps);
    activity = sum(abs(Yz), 2, 'omitnan');
    score = movsum(activity, [win - 1, 0]);
    [~, stopIdx] = max(score);
    startIdx = max(1, stopIdx - win + 1);
    view = run(startIdx:min(numel(run), startIdx + win - 1));
end

%% LOCAL_PLOT_BEHAVIOUR One behaviour's observed trace with each model's held-out prediction.
function local_plot_behaviour(ax, t, results, b, view, color, style)
    hold(ax, 'on');
    observed = results.observed_behaviour(view, b);
    zeroPred = results.predicted_behaviour_zero_lag(view, b);
    optPred  = results.predicted_behaviour_optimal_lag(view, b);
    allPred  = results.predicted_behaviour_all_lag(view, b);

    % Three model predictions at one identical colour, told apart only by line
    % style (dotted/dashed/solid), read as barely distinguishable once lines
    % overlap -- shade them light -> dark instead so each is legible on its
    % own, while staying recognizably this behaviour's own colour.
    shades = csp_color_shades(color, 3);

    handles = gobjects(1, 4);
    labels = cell(1, 4);
    handles(1) = plot(ax, t, observed, '-', 'Color', [0.10 0.10 0.10], ...
        'LineWidth', style.line_width);
    labels{1} = 'observed';
    handles(2) = plot(ax, t, zeroPred, ':', 'Color', shades(1, :), 'LineWidth', style.line_width);
    labels{2} = sprintf('zero-lag (EV=%.3f)', results.population.zero_lag_ev(b));
    handles(3) = plot(ax, t, optPred, '--', 'Color', shades(2, :), 'LineWidth', style.line_width);
    labels{3} = sprintf('optimal-lag (EV=%.3f)', results.population.optimal_lag_ev(b));
    handles(4) = plot(ax, t, allPred, '-', 'Color', shades(3, :), 'LineWidth', 1.6 * style.line_width);
    labels{4} = sprintf('all-lag (EV=%.3f)', results.population.all_lag_ev(b));

    ylabel(ax, results.behaviours{b}, 'Interpreter', 'none');
    title(ax, results.behaviours{b}, 'FontWeight', 'normal', 'Interpreter', 'none');
    box(ax, 'off');

    legend(ax, handles, labels, 'Location', 'eastoutside', 'Box', 'off', ...
        'Interpreter', 'none', 'FontSize', max(5, style.font_size - 2));
end

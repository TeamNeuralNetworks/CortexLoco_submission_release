%% CSP_FIG_QUIET_BOUT_ANTICIPATION Overlaid excess firing before first steps.
%
% Every eligible unit x quiet-onset bout becomes one smoothed firing-rate
% trace. Its far-quiet mean is subtracted, so zero means the unit's own quiet
% firing rate and positive values are an excess. Thin traces are observations;
% thick coloured traces and bands are event-specific mean +/- SEM. The heatmap
% shows the same traces individually, with diamonds at their expected PSTH
% latency. The bottom panel overlays foot positions from every qualifying bout.
%
% Unit selection and the expected latency come from the across-event PSTH, so
% this remains a diagnostic view of constituent bouts, not independent proof.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_quiet_bout_anticipation(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    if ~isfield(results, 'quiet_bouts')
        error('csp_fig_quiet_bout_anticipation:staleResults', ...
            'Results have no quiet-bout data; run csp_run_psth_bouts first.');
    end
    bouts = results.quiet_bouts.onset;
    records = local_records(bouts);

    figHandle = csp_new_figure(style, ...
        sprintf('Quiet-bout anticipation: %s', results.dataset_id), 'double', 0.88);
    if isempty(records)
        local_empty_figure(figHandle, results);
        return
    end

    colors = csp_behaviour_colors(results.events, style);
    [timeS, excessHz] = local_excess_rates(records, bouts, 50);
    [~, order] = sort([records.expected_lag_ms]);
    records = records(order);
    excessHz = excessHz(order, :);

    tl = tiledlayout(3, 1, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% panel 1: population overlay, thin per-observation traces plus per-event mean +/- SEM
    ax = nexttile(tl, 1); hold(ax, 'on');
    xline(ax, 0, 'k-', 'LineWidth', 0.8);
    yline(ax, 0, '-', 'Color', [0.72 0.72 0.72], 'LineWidth', 0.6);
    eventIndex = [records.event_index]';
    for r = 1:numel(records)
        col = 0.58 * colors(eventIndex(r), :) + 0.42;
        plot(ax, 1000 * timeS, excessHz(r, :), '-', 'Color', col, ...
            'LineWidth', 0.45, 'HandleVisibility', 'off');
    end
    shownEvents = unique(eventIndex(:)');
    legendHandles = gobjects(1, numel(shownEvents));
    legendLabels = cell(1, numel(shownEvents));
    for j = 1:numel(shownEvents)
        e = shownEvents(j);
        use = eventIndex == e;
        mu = mean(excessHz(use, :), 1, 'omitnan');
        sem = std(excessHz(use, :), 0, 1, 'omitnan') / sqrt(nnz(use));
        local_band(ax, 1000 * timeS, mu - sem, mu + sem, colors(e, :));
        legendHandles(j) = plot(ax, 1000 * timeS, mu, '-', ...
            'Color', colors(e, :), 'LineWidth', 1.8);
        legendLabels{j} = sprintf('%s mean (n=%d)', results.events{e}, nnz(use));
    end
    xlim(ax, 1000 * timeS([1 end])); box(ax, 'off');
    ylabel(ax, sprintf('Excess rate (Hz)\nvs far quiet'));
    set(ax, 'XTickLabel', []);
    legend(ax, legendHandles, legendLabels, 'Location', 'eastoutside', ...
        'Box', 'off', 'Interpreter', 'none', 'FontSize', style.font_size - 1);
    title(ax, sprintf('%d unit-bout observations; thin = individual, thick/band = mean +/- SEM', ...
        numel(records)), 'FontWeight', 'normal', 'FontSize', style.font_size);

    %% panel 2: individual density heatmap, with each row's expected PSTH latency marked
    ax = nexttile(tl, 2); hold(ax, 'on');
    imagesc(ax, 1000 * timeS, 1:numel(records), excessHz);
    set(ax, 'YDir', 'normal');
    finite = abs(excessHz(isfinite(excessHz)));
    limit = prctile(finite, 98);
    if ~isfinite(limit) || limit <= 0; limit = 1; end
    clim(ax, [-limit, limit]); colormap(ax, local_diverging_map(256));
    xline(ax, 0, 'k-', 'LineWidth', 0.8);
    for r = 1:numel(records)
        plot(ax, records(r).expected_lag_ms, r, 'd', 'MarkerSize', 3.5, ...
            'MarkerFaceColor', 'w', 'MarkerEdgeColor', 'k', 'LineWidth', 0.55);
    end
    xlim(ax, 1000 * timeS([1 end])); ylim(ax, [0.5, numel(records) + 0.5]);
    labels = arrayfun(@(x) sprintf('%d / t%d', x.cluster_id, x.trial), ...
        records, 'UniformOutput', false);
    set(ax, 'YTick', 1:numel(records), 'YTickLabel', labels, ...
        'FontSize', max(4, style.font_size - 2), 'XTickLabel', []);
    ylabel(ax, 'Cluster / trial'); box(ax, 'off');
    cb = colorbar(ax); cb.Label.String = 'Excess firing rate (Hz)';
    title(ax, 'Individual densities; diamond = expected PSTH latency', ...
        'FontWeight', 'normal', 'FontSize', style.font_size);

    %% panel 3: overlaid foot-position traces from every qualifying bout
    ax = nexttile(tl, 3); hold(ax, 'on');
    xline(ax, 0, 'k-', 'LineWidth', 0.8);
    [right, left] = local_behaviour_overlay(bouts, timeS);
    for b = 1:size(right, 1)
        plot(ax, 1000 * timeS, right(b, :), '-', ...
            'Color', 0.58 * colors(1, :) + 0.42, 'LineWidth', 0.55, ...
            'HandleVisibility', 'off');
        leftEvent = min(3, size(colors, 1));
        plot(ax, 1000 * timeS, left(b, :), '-', ...
            'Color', 0.58 * colors(leftEvent, :) + 0.42, 'LineWidth', 0.55, ...
            'HandleVisibility', 'off');
    end
    hR = plot(ax, 1000 * timeS, mean(right, 1, 'omitnan'), '-', ...
        'Color', colors(1, :), 'LineWidth', 1.7);
    leftEvent = min(3, size(colors, 1));
    hL = plot(ax, 1000 * timeS, mean(left, 1, 'omitnan'), '-', ...
        'Color', colors(leftEvent, :), 'LineWidth', 1.7);
    xlim(ax, 1000 * timeS([1 end])); box(ax, 'off');
    xlabel(ax, 'Time from first step (ms)');
    ylabel(ax, 'Foot x relative to body');
    legend(ax, [hR hL], {'R foot mean', 'L foot mean'}, ...
        'Location', 'eastoutside', 'Box', 'off');
    title(ax, sprintf('%d quiet-onset bouts overlaid; thin = bout, thick = mean', ...
        numel(bouts)), 'FontWeight', 'normal', 'FontSize', style.font_size);

    title(tl, sprintf('%s -- quiet-onset excess firing%s\n%s', results.dataset_id, ...
        local_count_note(results.quiet_bouts), local_criteria(results.quiet_bouts)), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_RECORDS Flatten bouts into one row per (bout, anticipatory unit).
function records = local_records(bouts)
    records = struct('bout_index', {}, 'trial', {}, 'cluster_id', {}, ...
        'event_index', {}, 'expected_lag_ms', {}, 'spikes_s', {});
    for b = 1:numel(bouts)
        for n = 1:numel(bouts(b).cluster_ids)
            records(end+1) = struct('bout_index', b, 'trial', bouts(b).trial, ...
                'cluster_id', bouts(b).cluster_ids(n), ...
                'event_index', bouts(b).anticipatory_event_index(n), ...
                'expected_lag_ms', bouts(b).expected_lag_ms(n), ...
                'spikes_s', bouts(b).spikes_relative_s{n}(:)); %#ok<AGROW>
        end
    end
end

%% LOCAL_EXCESS_RATES Smoothed firing rate per record, minus its own far-quiet baseline.
function [t, excess] = local_excess_rates(records, bouts, sigmaMs)
    dt = median(diff(bouts(1).time_s));
    startS = max(arrayfun(@(b) b.time_s(1), bouts));
    stopS = min(arrayfun(@(b) b.time_s(end), bouts));
    t = startS:dt:stopS;
    edges = [t - dt / 2, t(end) + dt / 2];
    sigmaBins = max(1, sigmaMs / 1000 / dt);
    half = ceil(4 * sigmaBins);
    x = -half:half;
    kernel = exp(-0.5 * (x / sigmaBins).^2); kernel = kernel / sum(kernel);
    excess = nan(numel(records), numel(t));
    for r = 1:numel(records)
        counts = histcounts(records(r).spikes_s, edges);
        rate = conv(counts / dt, kernel, 'same');
        bout = bouts(records(r).bout_index);
        quiet = bout.quiet_interval_s;
        visibleQuiet = [max(quiet(1), t(1)), min(quiet(2), t(end))];
        farQuietEnd = visibleQuiet(1) + 0.5 * diff(visibleQuiet);
        baseline = t >= visibleQuiet(1) & t <= farQuietEnd;
        if nnz(baseline) < 5
            baseline = t < min(-0.6, records(r).expected_lag_ms / 1000 - 0.3);
        end
        excess(r, :) = rate - mean(rate(baseline), 'omitnan');
    end
end

%% LOCAL_BEHAVIOUR_OVERLAY Interpolate each bout's foot-position traces onto the shared time grid.
function [right, left] = local_behaviour_overlay(bouts, t)
    right = nan(numel(bouts), numel(t)); left = right;
    for b = 1:numel(bouts)
        right(b, :) = interp1(bouts(b).time_s, bouts(b).right_foot_x, t, 'linear', NaN);
        left(b, :) = interp1(bouts(b).time_s, bouts(b).left_foot_x, t, 'linear', NaN);
    end
end

%% LOCAL_BAND Draw a shaded +/- band (e.g. SEM) behind a mean trace.
function local_band(ax, x, lo, hi, color)
    valid = isfinite(x) & isfinite(lo) & isfinite(hi);
    if ~any(valid); return; end
    patch(ax, [x(valid), fliplr(x(valid))], [lo(valid), fliplr(hi(valid))], ...
        color, 'FaceAlpha', 0.16, 'EdgeColor', 'none', 'HandleVisibility', 'off');
end

%% LOCAL_DIVERGING_MAP Blue-white-red diverging colormap with n samples.
function map = local_diverging_map(n)
    anchor = [0.10 0.30 0.75; 1 1 1; 0.80 0.15 0.10];
    x = linspace(0, 1, size(anchor, 1));
    map = interp1(x, anchor, linspace(0, 1, n));
end

%% LOCAL_EMPTY_FIGURE A placeholder panel when no bout has a qualifying anticipatory unit.
function local_empty_figure(figHandle, results)
    ax = axes(figHandle); axis(ax, 'off');
    % Not labelled "FWER-significant": the underlying decision is whatever
    % that PSTH run's own null called significant (results.significant, or
    % p_value_fwer < alpha as a fallback -- see csp_psth_quiet_bouts.m's
    % LOCAL_ANTICIPATORY), which is max-stat FWER under modern PSTH but an
    % uncorrected peak-vs-percentile call under legacy_cleanup_v2.
    text(ax, 0.5, 0.60, sprintf(['%s\n%d quiet-before and %d quiet-after bouts; ' ...
        'no positive pre-zero significant unit for their first event.'], ...
        results.dataset_id, results.quiet_bouts.n_quiet_before, ...
        results.quiet_bouts.n_quiet_after), 'HorizontalAlignment', 'center', ...
        'FontSize', 9, 'Interpreter', 'none');
    text(ax, 0.5, 0.42, local_criteria(results.quiet_bouts), ...
        'HorizontalAlignment', 'center', 'Interpreter', 'none');
end

%% LOCAL_COUNT_NOTE Bout and segment counts, for the figure title.
function s = local_count_note(quiet)
    s = sprintf(' (%d before, %d after; %d segments searched)', ...
        quiet.n_quiet_before, quiet.n_quiet_after, quiet.n_segments);
end

%% LOCAL_CRITERIA The quiet-bout qualifying criteria, for the figure title.
function s = local_criteria(quiet)
    c = quiet.criteria;
    s = sprintf(['quiet < %.3g for >= %.2f s; gap <= %.2f s; ' ...
        'density sigma 50 ms; diagnostic, not independent validation'], ...
        c.speed_threshold, c.quiet_min_s, c.quiet_max_event_gap_s);
end

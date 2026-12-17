%% CSP_FIG_PSTH_LAG_STRUCTURE Peak PSTH lag per event, connected within neuron.
%
%   figHandle = csp_fig_psth_lag_structure(results, style)
%
% The original cleanup_v2 dot plot, ported onto the current PSTH Results
% schema. Each row is one neuron; the four event-channel peak lags are joined
% by a thin grey line. Filled markers are significant under the PSTH null,
% sized by |z| (same scheme as csp_fig_neuron_roster's EV-proportional sizing);
% open markers are displayed but did not cross the threshold, with a thin
% edge so they read as background rather than competing with the filled ones.
%
% The point of the figure is not "which event won". It is whether a neuron's
% four event-locked peaks sit in the expected gait order, which is the visual
% signature of generic gait coupling rather than event-specific timing.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_psth_lag_structure(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    lags = local_lag_matrix(results);
    colors = csp_behaviour_colors(results.events, style);
    nNeurons = numel(results.cluster_ids);
    shown = find(any(isfinite(lags), 2));
    if isempty(shown)
        error('csp_fig_psth_lag_structure:noFiniteLags', ...
            'The PSTH results contain no finite peak lag values to plot.');
    end

    %% keep the original cluster-by-cluster display, but order rows to reduce crossing clutter
    pref = local_preferred_lag(results, lags);
    [~, orderWithinShown] = sort(pref(shown), 'ascend', 'MissingPlacement', 'last');
    order = shown(orderWithinShown);
    nRows = numel(order);

    figHandle = csp_new_figure(style, ...
        sprintf('Fig. 3G PSTH lag summary: %s', results.dataset_id), 'single', 1.15);
    ax = axes(figHandle);
    hold(ax, 'on');

    xline(ax, 0, '--', 'Color', [0.4 0.4 0.4], 'LineWidth', 1.0);

    % Significant markers sized by |z|, same scheme as csp_fig_neuron_roster's
    % EV-proportional sizing, so strength of modulation reads at a glance
    % rather than every significant peak looking equally strong.
    maxAbsZ = max(results.peak_abs_z(:), [], 'omitnan');
    if ~isfinite(maxAbsZ) || maxAbsZ <= 0; maxAbsZ = 1; end

    for row = 1:nRows
        neuron = order(row);
        rowLags = lags(neuron, :);
        valid = isfinite(rowLags);
        if any(valid)
            plot(ax, [min(rowLags(valid)), max(rowLags(valid))], [row, row], '-', ...
                'Color', [0.6 0.6 0.6], 'LineWidth', 0.7, 'HandleVisibility', 'off');
        end
        for eventIndex = 1:numel(results.events)
            if ~valid(eventIndex)
                continue
            end
            if results.significant(neuron, eventIndex)
                sz = 10 + 90 * (results.peak_abs_z(neuron, eventIndex) / maxAbsZ);
                scatter(ax, rowLags(eventIndex), row, sz, colors(eventIndex, :), ...
                    'filled', 'MarkerFaceAlpha', style.significant_alpha, ...
                    'HandleVisibility', 'off');
            else
                plot(ax, rowLags(eventIndex), row, 'o', ...
                    'MarkerEdgeColor', colors(eventIndex, :), ...
                    'MarkerFaceColor', 'w', ...
                    'MarkerSize', style.marker_size + 1, ...
                    'LineWidth', 0.6, ...
                    'HandleVisibility', 'off');
            end
        end
    end

    xlim(ax, [min(results.time_ms), max(results.time_ms)]);
    ylim(ax, [0.5, nRows + 0.5]);
    set(ax, 'YTick', 1:nRows, 'YTickLabel', results.cluster_ids(order), ...
        'FontSize', max(4, style.font_size - 2));
    xlabel(ax, 'Peak lag (ms)');
    ylabel(ax, 'Cluster ID');
    box(ax, 'off');

    legendHandles = local_legend_handles(ax, results.events, colors, style);
    legend(ax, legendHandles, results.events, 'Location', 'southoutside', ...
        'NumColumns', min(4, numel(results.events)), 'Box', 'off', ...
        'Interpreter', 'none', 'FontSize', style.font_size - 1);

    title(ax, sprintf(['%s -- %d/%d neurons with finite PSTH lags; filled = significant, ' ...
        'size proportional to |z|'], results.dataset_id, nRows, nNeurons), 'Interpreter', 'none', ...
        'FontSize', style.title_font_size, 'FontWeight', 'normal');
end

%% LOCAL_LAG_MATRIX Prefer the explicit reported lag, otherwise fall back to the stored estimators.
function lags = local_lag_matrix(results)
    for field = {'peak_lag_ms', 'z_peak_lag_ms', 'median_centered_psth_peak_lag_ms'}
        if isfield(results, field{1}) && ~isempty(results.(field{1}))
            lags = results.(field{1});
            return
        end
    end
    error('csp_fig_psth_lag_structure:missingLagField', ...
        'Expected one of peak_lag_ms, z_peak_lag_ms, or median_centered_psth_peak_lag_ms.');
end

%% LOCAL_PREFERRED_LAG Row ordering key: the strongest event's lag, then NaN last.
function pref = local_preferred_lag(results, lags)
    strength = abs(results.peak_abs_z);
    strength(~isfinite(lags)) = -Inf;
    [~, bestEvent] = max(strength, [], 2);
    pref = nan(size(bestEvent));
    for neuron = 1:numel(bestEvent)
        if isfinite(strength(neuron, bestEvent(neuron)))
            pref(neuron) = lags(neuron, bestEvent(neuron));
        end
    end
end

%% LOCAL_LEGEND_HANDLES Open markers in the original event colours for the legend.
function handles = local_legend_handles(ax, events, colors, style)
    handles = gobjects(1, numel(events));
    for eventIndex = 1:numel(events)
        handles(eventIndex) = plot(ax, NaN, NaN, 'o', ...
            'MarkerEdgeColor', colors(eventIndex, :), ...
            'MarkerFaceColor', 'w', ...
            'MarkerSize', style.marker_size + 1, ...
            'LineWidth', 1.1);
    end
end

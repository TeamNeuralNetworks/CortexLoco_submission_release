%% CSP_FIG_PSTH_PEAK_GRID Peak PSTH |z| per neuron and event, with lag labels.
%
%   figHandle = csp_fig_psth_peak_grid(results, style)
%
% Compact summary of the event-lock output: colour is the peak absolute PSTH
% z-score for each neuron x event pair, and each cell is annotated with the
% value and the corresponding peak lag in milliseconds. Rows are restricted to
% neurons with at least one significant event when available; otherwise the
% strongest rows are shown.
%
% This ports the legacy table-like z-score summary into the restructured figure
% layer without reusing the old workspace tables.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_psth_peak_grid(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    peakZ = local_peak_z(results);
    peakLag = local_peak_lags(results);
    order = local_row_order(results, peakZ);
    peakZ = peakZ(order, :);
    peakLag = peakLag(order, :);
    significant = local_significance(results, size(peakZ));
    significant = significant(order, :);
    clusterIds = results.cluster_ids(order);

    nRows = size(peakZ, 1);
    nEvents = numel(results.events);
    finite = peakZ(isfinite(peakZ));
    if isempty(finite)
        error('csp_fig_psth_peak_grid:noData', ...
            'The PSTH results contain no finite peak z-score values.');
    end
    lim = max(prctile(finite, 98), 1);

    figHandle = csp_new_figure(style, ...
        sprintf('Fig. 3E PSTH peak grid: %s', results.dataset_id), 'single', 1.20);
    ax = axes(figHandle);
    imagesc(ax, peakZ, [0, lim]);
    colormap(ax, parula(256));
    hold(ax, 'on');

    for eventIndex = 1:nEvents + 1
        x = eventIndex - 0.5;
        plot(ax, [x, x], [0.5, nRows + 0.5], '-', 'Color', [1 1 1], 'LineWidth', 0.5, ...
            'HandleVisibility', 'off');
    end
    for row = 1:nRows + 1
        y = row - 0.5;
        plot(ax, [0.5, nEvents + 0.5], [y, y], '-', 'Color', [1 1 1], 'LineWidth', 0.5, ...
            'HandleVisibility', 'off');
    end

    for row = 1:nRows
        for eventIndex = 1:nEvents
            zValue = peakZ(row, eventIndex);
            lagValue = peakLag(row, eventIndex);
            if ~isfinite(zValue)
                continue
            end
            color = local_text_color(zValue, lim);
            weight = 'normal';
            if significant(row, eventIndex)
                weight = 'bold';
            end
            text(ax, eventIndex, row - 0.13, sprintf('%.1f', zValue), ...
                'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                'FontSize', local_font_size(style, nRows, 0), 'FontWeight', weight, ...
                'Color', color);
            if isfinite(lagValue)
                text(ax, eventIndex, row + 0.18, sprintf('%+d ms', round(lagValue)), ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                    'FontSize', local_font_size(style, nRows, -1), 'Color', 0.85 * color);
            end
        end
    end

    set(ax, 'XTick', 1:nEvents, 'YTick', 1:nRows, 'YTickLabel', clusterIds, ...
        'YDir', 'normal', 'TickLength', [0 0], 'FontSize', max(4, style.font_size - 1));
    xlabel(ax, 'Event');
    ylabel(ax, 'Cluster ID');
    box(ax, 'off');
    xlim(ax, [0.5, nEvents + 0.5]);
    ylim(ax, [0.5, nRows + 0.5]);
    local_color_xticklabels(ax, results.events, style);

    cb = colorbar(ax);
    cb.Label.String = 'Peak |z|';

    title(ax, sprintf('%s -- bold = significant, text = peak |z| and lag', results.dataset_id), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size, 'FontWeight', 'normal');
end

%% LOCAL_PEAK_Z Prefer the explicit matrix, otherwise derive it from the PSTH profile.
function peakZ = local_peak_z(results)
    if isfield(results, 'peak_abs_z') && ~isempty(results.peak_abs_z)
        peakZ = results.peak_abs_z;
        return
    end
    if isfield(results, 'psth_null_z') && ~isempty(results.psth_null_z)
        peakZ = max(abs(results.psth_null_z), [], 3, 'omitnan');
        return
    end
    error('csp_fig_psth_peak_grid:missingPeakZ', ...
        'Expected peak_abs_z or psth_null_z in the PSTH results.');
end

%% LOCAL_PEAK_LAGS Prefer the explicit reported lag matrix.
function peakLag = local_peak_lags(results)
    for field = {'peak_lag_ms', 'z_peak_lag_ms', 'median_centered_psth_peak_lag_ms'}
        if isfield(results, field{1}) && ~isempty(results.(field{1}))
            peakLag = results.(field{1});
            return
        end
    end
    error('csp_fig_psth_peak_grid:missingLag', ...
        'Expected peak_lag_ms, z_peak_lag_ms, or median_centered_psth_peak_lag_ms.');
end

%% LOCAL_SIGNIFICANCE Use the stored significance mask when available; else show all cells as descriptive.
function significant = local_significance(results, sizeLike)
    if isfield(results, 'significant') && ~isempty(results.significant)
        significant = results.significant;
    else
        significant = false(sizeLike);
    end
end

%% LOCAL_ROW_ORDER Restrict to the readable subset and put strongest rows first.
function order = local_row_order(results, peakZ)
    maxRows = 24;
    if isfield(results, 'significant') && any(results.significant(:))
        candidates = find(any(results.significant, 2));
    else
        candidates = (1:size(peakZ, 1))';
    end
    rowStrength = max(peakZ(candidates, :), [], 2, 'omitnan');
    [~, localOrder] = sort(rowStrength, 'descend', 'MissingPlacement', 'last');
    order = candidates(localOrder);
    order = order(1:min(maxRows, numel(order)));
end

%% LOCAL_TEXT_COLOR White on dark cells, black on light ones.
function color = local_text_color(zValue, lim)
    if zValue >= 0.58 * lim
        color = [1 1 1];
    else
        color = [0.10 0.10 0.10];
    end
end

%% LOCAL_FONT_SIZE Shrink annotations as more rows are shown.
function fontSize = local_font_size(style, nRows, delta)
    fontSize = max(4, style.font_size - 0.10 * max(0, nRows - 10) + delta);
end

%% LOCAL_COLOR_XTICKLABELS Apply the standard event colours to the x-axis labels.
function local_color_xticklabels(ax, events, style)
    ax.XTickLabel = events;
    drawnow('nocallbacks');
    colors = csp_behaviour_colors(events, style);
    labels = findall(ax, 'Type', 'text');
    for labelIndex = 1:numel(labels)
        label = labels(labelIndex);
        if any(strcmp(label.String, events))
            eventIndex = find(strcmp(events, label.String), 1);
            if ~isempty(eventIndex)
                label.Color = colors(eventIndex, :);
            end
        end
    end
end

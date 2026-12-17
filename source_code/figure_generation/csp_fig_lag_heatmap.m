%% CSP_FIG_LAG_HEATMAP EV across neurons and lags, one heatmap per behaviour.
%
%   figHandle = csp_fig_lag_heatmap(results, style)
%
% Rows are neurons in a common order across panels, columns are lags. Colour is
% held-out EV on a shared scale so panels are comparable. Two different
% questions get two different markers, both from csp_pls2_null.m:
%   filled white dot   this neuron x behaviour's FULL joint model clears the
%                       null (results.null.p_value), marked at its peak lag --
%                       "this neuron predicts something here at all."
%   open white ring     THIS lag individually clears its own per-lag null
%                       (results.null.lag.p_value, family = lags, not
%                       neurons) -- "this specific lag beats the best of this
%                       neuron's own noise." A neuron can carry several rings
%                       (see csp_pls2_null.m's caveat: neighbouring lags are
%                       collinear, so more than one nearby ring is expected,
%                       not a contradiction), with or without the filled dot.
%
% Neurons are ordered once, by the preferred lag of their best behaviour, and
% that order is reused in every panel -- otherwise a row means a different
% neuron in each one and the panels cannot be compared.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_lag_heatmap(results, style)
    arguments
        results struct
        style struct = csp_figure_style()
    end

    behaviours = results.behaviours;
    nBeh = numel(behaviours);
    nNeurons = numel(results.cluster_ids);
    lags = results.lags_ms;
    hasNull = results.null.computed;
    hasLagNull = hasNull && isfield(results.null, 'lag') && results.null.lag.computed;

    %% one shared neuron order, and one shared colour scale, across every panel
    if hasNull
        [~, preferred] = csp_preferred_behaviour_index(results.best_ev, ...
            results.null.p_value < results.null.alpha);
    else
        preferred = results.preferred;
    end
    prefLag = nan(nNeurons, 1);
    for n = 1:nNeurons
        if isfinite(preferred(n))
            prefLag(n) = results.best_lag_ms(n, preferred(n));
        end
    end
    [~, order] = sort(prefLag);

    evPct = 100 * results.ev;
    finite = evPct(isfinite(evPct));
    if isempty(finite)
        error('csp_fig_lag_heatmap:noData', 'results.ev contains no finite values.');
    end
    % Clip at the 98th percentile. A single strongly-encoding neuron otherwise
    % takes the whole colour range and every other row reads as flat, which hides
    % exactly the structure this figure exists to show. The clip is stated in the
    % title so nobody mistakes it for the data range.
    clim = [max(0, min(finite)), prctile(finite, 98)];
    if diff(clim) <= 0; clim = [min(finite), max(finite)]; end
    if diff(clim) <= 0; clim = clim(1) + [-0.01, 0.01]; end

    nCols = min(4, nBeh);
    nRows = ceil(nBeh / nCols);
    figHandle = csp_new_figure(style, sprintf('Fig. 5S1C lag heatmaps: %s', results.dataset_id), ...
        'double', 0.36 * nRows + 0.19);
    tiledlayout(nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'normal');

    %% one heatmap panel per behaviour
    for b = 1:nBeh
        ax = nexttile;
        hold(ax, 'on');
        M = squeeze(evPct(order, b, :));
        imagesc(ax, lags, 1:nNeurons, M);
        set(ax, 'CLim', clim, 'YDir', 'reverse');
        colormap(ax, parula);

        xline(ax, 0, 'Color', [1 1 1 0.5], 'LineWidth', 0.6);

        for row = 1:nNeurons
            n = order(row);
            if hasLagNull
                sigLags = find(squeeze(results.null.lag.p_value(n, b, :)) < results.null.alpha);
                if ~isempty(sigLags)
                    plot(ax, lags(sigLags), repmat(row, size(sigLags)), 'wo', ...
                        'MarkerSize', 4, 'LineWidth', 0.75);
                end
            end
            if hasNull && results.null.p_value(n, b) < results.null.alpha
                plot(ax, results.best_lag_ms(n, b), row, 'w.', 'MarkerSize', 8);
            end
        end

        xlim(ax, [lags(1), lags(end)]);
        ylim(ax, [0.5, nNeurons + 0.5]);
        xlabel(ax, 'Lag (ms)');
        if mod(b - 1, nCols) == 0
            ylabel(ax, 'Neuron (sorted by preferred lag)');
        else
            set(ax, 'YTickLabel', []);
        end
        title(ax, behaviours{b}, 'Interpreter', 'none', 'FontSize', style.font_size);
        box(ax, 'off');
    end

    cb = colorbar(ax);
    cb.Label.String = 'Held-out EV (%)';

    sgtitle(sprintf('%s -- %d neurons, colour clipped at EV = %.1f%% (max %.1f%%)%s', ...
        results.dataset_id, nNeurons, clim(2), max(finite), local_null_note(hasNull, hasLagNull)), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_NULL_NOTE Explain the two marker types, or their absence.
function s = local_null_note(hasNull, hasLagNull)
    if ~hasNull
        s = ' (no null computed, no significance marked)';
    elseif hasLagNull
        s = ' (dot = full-model significant at its peak; ring = that lag itself is significant)';
    else
        s = ' (dot = full-model significant at its peak; no per-lag null to ring)';
    end
end

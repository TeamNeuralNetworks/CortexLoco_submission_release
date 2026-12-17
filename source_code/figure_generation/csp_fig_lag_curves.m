%% CSP_FIG_LAG_CURVES Per-neuron explained variance as a function of lag.
%
%   figHandle = csp_fig_lag_curves(results, style)
%   figHandle = csp_fig_lag_curves(results, style, 'neurons', [3 7 11])
%   figHandle = csp_fig_lag_curves(results, style, 'max_neurons', 12)
%
% One panel per neuron: EV against lag, one line per behaviour. The dashed line
% is the permutation threshold when a null was computed. A vertical rule marks
% zero lag.
%
% Negative lag = the neuron LEADS the movement (preparatory / motor);
% positive = it FOLLOWS (sensory / reafferent).
%
% Every SIGNIFICANT behaviour gets its own peak marker (a filled triangle, in
% that behaviour's colour) -- not just the one csp_preferred_behaviour_index
% picks as "the" peak, which is additionally ringed in black so it can still
% be told apart. A neuron significant on several channels shows several
% markers here: the curves already plot every behaviour, so hiding all but
% one peak marker threw away exactly what the caution below asks you to look
% for.
%
% Neurons are chosen by peak EV unless named explicitly.
%
% READ THE PEAK WITH CARE. Neighbouring lags are highly correlated -- the causal
% kernel is wider than the lag step -- so a curve can be broad or bimodal, and
% the argmax is then a weak summary rather than a measurement. The shape of the
% curve carries more than its peak.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_lag_curves(results, style, varargin)
    arguments
        results struct
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end

    opts = local_parse(varargin{:});
    neurons = local_pick_neurons(results, opts);

    lags = results.lags_ms;
    colors = csp_behaviour_colors(results.behaviours, style);
    hasNull = results.null.computed;
    if hasNull
        [~, preferred] = csp_preferred_behaviour_index(results.best_ev, ...
            results.null.p_value < results.null.alpha);
    else
        preferred = results.preferred;
    end

    %% one shared y-limit across every panel
    nPanels = numel(neurons);
    nCols = min(4, nPanels);
    nRows = ceil(nPanels / nCols);

    plotValues = 100 * results.ev(neurons, :, :);
    if hasNull
        nullValues = 100 * results.null.threshold(neurons, :);
        plotValues = [plotValues(:); nullValues(:)];
    else
        plotValues = plotValues(:);
    end
    plotValues = plotValues(isfinite(plotValues));
    yLim = [min([plotValues; 0]), max([plotValues; 5])];
    pad = max(1, 0.06 * diff(yLim));
    yLim = yLim + [-pad, pad];

    figHandle = csp_new_figure(style, sprintf('Fig. 5D lag curves: %s', results.dataset_id), ...
        'double', 0.22 * nRows + 0.12);
    tiledlayout(nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'normal');

    %% one panel per neuron: EV vs lag for every behaviour, plus its peak marker
    for k = 1:nPanels
        n = neurons(k);
        ax = nexttile;
        hold(ax, 'on');
        xline(ax, 0, 'Color', [0.8 0.8 0.8], 'LineWidth', 0.5);

        for b = 1:numel(results.behaviours)
            plot(ax, lags, 100 * squeeze(results.ev(n, b, :)), '-', ...
                'Color', colors(b, :), 'LineWidth', style.line_width);
        end

        if hasNull
            yline(ax, 100 * max(results.null.threshold(n, :)), '--', ...
                'Color', style.null_color, 'LineWidth', 0.6);
        end

        % Every significant behaviour gets its own peak marker, in its own
        % colour -- not just the single one csp_preferred_behaviour_index
        % picks as "the" peak (that one is additionally ringed in black so it
        % can still be told apart from this neuron's other significant peaks).
        if hasNull
            sigB = find(results.null.p_value(n, :) < results.null.alpha);
        else
            sigB = [];
        end
        for b = sigB
            plot(ax, results.best_lag_ms(n, b), 100 * results.best_ev(n, b), 'v', ...
                'MarkerSize', 5, 'MarkerFaceColor', colors(b, :), 'MarkerEdgeColor', colors(b, :));
        end

        bestB = preferred(n);
        if isfinite(bestB)
            if hasNull
                plot(ax, results.best_lag_ms(n, bestB), 100 * results.best_ev(n, bestB), 'ko', ...
                    'MarkerSize', 8, 'LineWidth', 1);
            else
                plot(ax, results.best_lag_ms(n, bestB), 100 * results.best_ev(n, bestB), 'kv', ...
                    'MarkerSize', 5, 'MarkerFaceColor', 'k');
            end
            peakLabel = sprintf('%s\n@ %+.0f ms', ...
                results.behaviours{bestB}, results.best_lag_ms(n, bestB));
        else
            peakLabel = 'not significant';
        end
        title(ax, sprintf('cluster %d\n%s', results.cluster_ids(n), peakLabel), ...
            'Interpreter', 'none', 'FontSize', style.font_size - 1, 'FontWeight', 'normal');
        xlim(ax, [lags(1), lags(end)]);
        ylim(ax, yLim);
        box(ax, 'off');
        if k > nPanels - nCols; xlabel(ax, 'Lag (ms)'); end
        if mod(k - 1, nCols) == 0; ylabel(ax, 'Held-out EV (%)'); end
    end

    legendLabels = results.behaviours;
    lg = legend(ax, findobj(ax, 'Type', 'line', 'LineStyle', '-'), ...
        'Box', 'off', 'Interpreter', 'none');
    % Layout.Tile (not 'Location','eastoutside') anchors the legend to the whole
    % tiledlayout rather than to whichever axes the loop happened to end on. With
    % 'eastoutside', a neuron count that does not fill the grid leaves that last
    % axes short of the layout's right edge, and tiledlayout then squeezes every
    % tile down to make room -- narrow enough that MATLAB silently drops all but
    % one tick label per axis.
    lg.Layout.Tile = 'east';
    try
        lg.String = flip(legendLabels);   % lines are added in reverse draw order
    catch
    end

    sgtitle(sprintf('%s -- lag curves, %d of %d neurons%s', results.dataset_id, ...
        nPanels, numel(results.cluster_ids), local_null_note(results)), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_PARSE Name/value options: 'neurons', 'max_neurons'.
function opts = local_parse(varargin)
    opts = struct('neurons', [], 'max_neurons', 8);
    opts = csp_parse_options(opts, 'csp_fig_lag_curves', varargin);
end

%% LOCAL_PICK_NEURONS Explicit neurons if given, else the top peak-EV neurons.
function neurons = local_pick_neurons(results, opts)
    if ~isempty(opts.neurons)
        neurons = opts.neurons(:)';
        return
    end
    peak = max(results.best_ev, [], 2, 'omitnan');
    [~, order] = sort(peak, 'descend');
    neurons = sort(order(1:min(opts.max_neurons, numel(order)))');
end

%% LOCAL_NULL_NOTE Explain the dashed threshold line, or its absence.
function s = local_null_note(results)
    if results.null.computed
        s = sprintf(' (dashed = 95th pct of %d shuffles)', results.null.n_shuffle);
    else
        s = ' (no null computed)';
    end
end

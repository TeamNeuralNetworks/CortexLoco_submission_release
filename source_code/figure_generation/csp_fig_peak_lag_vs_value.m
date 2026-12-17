%% CSP_FIG_PEAK_LAG_VS_VALUE Peak lag against reliability or delta FR of the best event.
%
%   figHandle = csp_fig_peak_lag_vs_value(summary, style)
%   figHandle = csp_fig_peak_lag_vs_value(summary, style, 'value', 'delta_fr')
%   figHandle = csp_fig_peak_lag_vs_value(summary, style, 'mode', 'events')
%
% SUMMARY is the output of csp_peak_lag_summary (this function only draws).
% One panel per behaviour, one point per neuron with a significant event, at the
% lag of its best event and coloured by that event.
%
% OPTIONS
%   'value'  'reliability' (default, %) | 'delta_fr' (mean delta firing rate)
%   'mode'   'neurons' (default): one dot per neuron
%            'events': one bubble per best event, at the mean lag and mean value
%            with SEM bars, its area proportional to the share of neurons
%
% Author: Charlotte Bichara

function figHandle = csp_fig_peak_lag_vs_value(summary, style, varargin)
    arguments
        summary struct
        style struct
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('value', 'reliability', 'mode', 'neurons'), ...
        'csp_fig_peak_lag_vs_value', varargin);
    opts.value = validatestring(opts.value, {'reliability', 'delta_fr'});
    opts.mode = validatestring(opts.mode, {'neurons', 'events'});

    c = style.behaviour_colors;
    colors = [c.R_swing; c.R_stance; c.L_swing; c.L_stance];
    if strcmp(opts.value, 'reliability')
        yLabel = 'Reliability ratio (%)';
    else
        yLabel = 'Mean delta FR';
    end

    figHandle = csp_new_figure(style, sprintf('Peak lag vs %s', opts.value), 'double', 0.45);
    tiledlayout(figHandle, 1, numel(summary.behaviours), 'TileSpacing', 'compact', ...
        'Padding', 'compact');

    axesList = gobjects(0, 1);
    for b = 1:numel(summary.behaviours)
        ax = nexttile;
        hold(ax, 'on');
        axesList(end+1, 1) = ax; %#ok<AGROW>

        %% neurons with a best event, a lag and a value
        N = summary.neurons(strcmp(summary.neurons.condition, summary.behaviours{b}) & ...
            ~isnan(summary.neurons.best_event) & isfinite(summary.neurons.best_lag_ms) & ...
            isfinite(summary.neurons.(opts.value)), :);

        if strcmp(opts.mode, 'neurons')
            for i = 1:height(N)
                plot(ax, N.best_lag_ms(i), N.(opts.value)(i), '.', ...
                    'Color', colors(N.best_event(i), :), 'MarkerSize', 14);
            end
        else
            local_bubbles(ax, N, opts.value, colors);
        end

        xline(ax, 0, 'k:', 'LineWidth', 1);
        xlim(ax, [-400 400]);
        xlabel(ax, 'Peak lag (ms)');
        ylabel(ax, yLabel);
        title(ax, sprintf('%s (n = %d)', summary.behaviours{b}, height(N)), ...
            'FontSize', style.title_font_size);
        box(ax, 'off');
    end
    if numel(axesList) > 1
        linkaxes(axesList, 'y');
    end
end

%% LOCAL_BUBBLES One bubble per best event: mean lag and value, SEM bars, area by share of neurons.
function local_bubbles(ax, N, valueName, colors)
    total = height(N);
    for e = 1:4
        in = N.best_event == e;
        n = nnz(in);
        if n == 0
            continue
        end
        lagMean = mean(N.best_lag_ms(in));
        valMean = mean(N.(valueName)(in));
        lagSem = 0; valSem = 0;
        if n > 1
            lagSem = std(N.best_lag_ms(in)) / sqrt(n);
            valSem = std(N.(valueName)(in)) / sqrt(n);
        end
        errorbar(ax, lagMean, valMean, valSem, valSem, lagSem, lagSem, ...
            'LineStyle', 'none', 'Color', colors(e, :), 'LineWidth', 1);
        scatter(ax, lagMean, valMean, 1800 * n / total, 'MarkerFaceColor', colors(e, :), ...
            'MarkerEdgeColor', colors(e, :), 'MarkerFaceAlpha', 0.35, 'LineWidth', 1);
    end
end

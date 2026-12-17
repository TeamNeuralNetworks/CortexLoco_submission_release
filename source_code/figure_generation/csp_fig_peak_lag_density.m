%% CSP_FIG_PEAK_LAG_DENSITY Density of significant peak lags per event, best event against the others.
%
%   figHandle = csp_fig_peak_lag_density(summary, style)
%
% SUMMARY is the output of csp_peak_lag_summary (this function only draws).
% One panel per behaviour, one pair of curves per step event: solid for the
% neurons whose BEST event it is, dashed for the neurons where it is significant
% but not the best. Kernel density with a 25 ms bandwidth on a 1 ms grid; an
% event with fewer than two lags has no curve, its legend entry still reports n.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_peak_lag_density(summary, style)
    arguments
        summary struct
        style struct
    end

    c = style.behaviour_colors;
    colors = [c.R_swing; c.R_stance; c.L_swing; c.L_stance];
    names = summary.event_names;
    grid = -400:1:400;

    figHandle = csp_new_figure(style, 'Peak lag density', 'double', 0.45);
    tiledlayout(figHandle, 1, numel(summary.behaviours), 'TileSpacing', 'compact', ...
        'Padding', 'compact');

    for b = 1:numel(summary.behaviours)
        ax = nexttile;
        hold(ax, 'on');
        N = summary.neurons(strcmp(summary.neurons.condition, summary.behaviours{b}), :);

        handles = gobjects(2 * numel(names), 1);
        labels = cell(2 * numel(names), 1);
        for k = 1:numel(names)
            lags = N.lag_ms(:, k);
            best = lags(N.is_best(:, k) & ~isnan(lags));
            other = lags(N.sig(:, k) & ~N.is_best(:, k) & ~isnan(lags));

            % dashed: significant but not the best event of that neuron
            handles(2*k-1) = local_curve(ax, other, grid, '--', 2, colors(k, :));
            labels{2*k-1} = sprintf('%s - other sig (n=%d)', names{k}, numel(other));
            % solid: this event is the neuron's best
            handles(2*k) = local_curve(ax, best, grid, '-', 2.5, colors(k, :));
            labels{2*k} = sprintf('%s - best (n=%d)', names{k}, numel(best));
        end

        xline(ax, 0, 'k:', 'LineWidth', 1);
        xlim(ax, [-400 400]);
        xlabel(ax, 'Peak lag (ms)');
        ylabel(ax, 'Density');
        title(ax, summary.behaviours{b}, 'FontSize', style.title_font_size);
        legend(ax, handles, labels, 'Location', 'best', 'Box', 'off', 'FontSize', 6);
        box(ax, 'on');
    end
end

%% LOCAL_CURVE Kernel density of the lags, or an empty handle carrying the legend style when there are too few.
function h = local_curve(ax, lags, grid, lineStyle, lineWidth, color)
    if numel(lags) > 1
        h = plot(ax, grid, ksdensity(lags, grid, 'Bandwidth', 25), lineStyle, ...
            'Color', color, 'LineWidth', lineWidth);
    else
        h = plot(ax, NaN, NaN, lineStyle, 'Color', color, 'LineWidth', lineWidth);
    end
end

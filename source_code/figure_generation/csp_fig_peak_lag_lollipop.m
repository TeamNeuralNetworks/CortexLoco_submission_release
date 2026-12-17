%% CSP_FIG_PEAK_LAG_LOLLIPOP Peak lag of each neuron's best significant event, one row per neuron.
%
%   figHandle = csp_fig_peak_lag_lollipop(summary, style)
%
% SUMMARY is the output of csp_peak_lag_summary (this function only draws).
% One panel per behaviour. Every neuron with a significant event is a dot at the
% lag of its best event, coloured by that event. Rows are grouped swing events at
% the bottom and stance events above, and inside each group ordered from the most
% negative to the most positive lag; the black line marks the boundary.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_peak_lag_lollipop(summary, style)
    arguments
        summary struct
        style struct
    end

    %% event colours, in event order
    colors = local_event_colors(style);
    names = summary.event_names;

    figHandle = csp_new_figure(style, 'Peak lag of the best event', 'double', 0.9);
    tiledlayout(figHandle, 1, numel(summary.behaviours), 'TileSpacing', 'compact', ...
        'Padding', 'compact');

    for b = 1:numel(summary.behaviours)
        ax = nexttile;
        hold(ax, 'on');

        %% neurons of this behaviour that have a best event with a defined lag
        N = summary.neurons(strcmp(summary.neurons.condition, summary.behaviours{b}) & ...
            ~isnan(summary.neurons.best_event) & ~isnan(summary.neurons.best_lag_ms), :);
        isStance = ismember(N.best_event, [2 4]);
        [~, order] = sortrows([double(isStance), N.best_lag_ms], [1 2]);
        N = N(order, :);

        %% one dot per neuron
        for i = 1:height(N)
            plot(ax, N.best_lag_ms(i), i, 'o', 'MarkerEdgeColor', colors(N.best_event(i), :), ...
                'MarkerFaceColor', colors(N.best_event(i), :), 'MarkerSize', style.marker_size);
        end

        %% swing / stance boundary and zero line
        firstStance = find(ismember(N.best_event, [2 4]), 1, 'first');
        if ~isempty(firstStance)
            yline(ax, firstStance - 0.5, 'k-', 'LineWidth', 1.0);
        end
        xline(ax, 0, 'k:', 'LineWidth', 1);

        %% labels and legend
        legendHandles = gobjects(numel(names), 1);
        for e = 1:numel(names)
            legendHandles(e) = plot(ax, NaN, NaN, 'o', 'MarkerEdgeColor', colors(e, :), ...
                'MarkerFaceColor', colors(e, :), 'MarkerSize', style.marker_size);
        end
        xlim(ax, [-400 400]);
        ylim(ax, [0.5, max(height(N), 1) + 0.5]);
        yticks(ax, 1:height(N));
        yticklabels(ax, compose('R%d-C%d', N.recording, N.cluster_id));
        set(ax, 'YTickLabel', get(ax, 'YTickLabel'), 'FontSize', 5);
        xlabel(ax, 'Peak lag (ms)');
        ylabel(ax, 'Recording - cluster');
        title(ax, sprintf('%s (n = %d)', summary.behaviours{b}, height(N)), ...
            'FontSize', style.title_font_size);
        legend(ax, legendHandles, names, 'Location', 'southeast', 'Box', 'off');
        box(ax, 'on');
    end
end

%% LOCAL_EVENT_COLORS The four step-event colours of the figure style, as a 4 x 3 matrix.
function colors = local_event_colors(style)
    c = style.behaviour_colors;
    colors = [c.R_swing; c.R_stance; c.L_swing; c.L_stance];
end

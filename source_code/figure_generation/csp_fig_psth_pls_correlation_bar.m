%% CSP_FIG_PSTH_PLS_CORRELATION_BAR Fig. 5d bars: strength of PSTH/PLS agreement, runway and ladder.
%
%   figHandle = csp_fig_psth_pls_correlation_bar(T, style)
%
% T is csp_psth_pls_correlations()'s table. Two groups of bars, each with a
% runway and a ladder bar: PSTH |null z| against PLS EV over all pairs, and
% over the pairs significant under both methods. Each bar is labelled with r,
% n and p.
%
% Author: Matilde Cordero-Erausquin

function figHandle = csp_fig_psth_pls_correlation_bar(T, style)
    arguments
        T table
        style struct = csp_figure_style()
    end

    measures = {'effect_all_pairs', 'effect_both_significant'};
    groupLabels = {'All pairs (EV vs |z|)', 'Significant under both methods (EV vs |z|)'};
    conditions = {'runway', 'ladder'};
    tc = style.task_colors;

    figHandle = csp_new_figure(style, 'PSTH vs PLS correlation strength', 'double', 0.55);
    ax = axes(figHandle);
    ax.Position = [0.09 0.16 0.88 0.62];
    hold(ax, 'on');

    %% one bar per condition within each measure group
    groupSpacing = 2;
    barWidth = 0.6;
    xCenters = groupSpacing * (1:numel(measures));
    handles = gobjects(1, numel(conditions));
    for i = 1:numel(conditions)
        xOffset = (i - (numel(conditions) + 1) / 2) * (barWidth + 0.15);
        for k = 1:numel(measures)
            row = T(strcmp(T.measure, measures{k}) & strcmp(T.condition, conditions{i}), :);
            x = xCenters(k) + xOffset;
            h = bar(ax, x, row.r, barWidth, 'FaceColor', tc.(conditions{i}), 'EdgeColor', 'none');
            if k == 1
                handles(i) = h;
            end
            text(ax, x, row.r + 0.035, sprintf('r=%.3f', row.r), ...
                'HorizontalAlignment', 'center', 'FontSize', style.font_size);
            text(ax, x, row.r + 0.15, sprintf('n=%d\np=%.2g', row.n, row.p), ...
                'HorizontalAlignment', 'center', 'FontSize', style.font_size - 2, ...
                'Color', [0.35 0.35 0.35]);
        end
    end

    %% axes
    set(ax, 'XTick', xCenters, 'XTickLabel', groupLabels);
    xlim(ax, [xCenters(1) - groupSpacing / 2, xCenters(end) + groupSpacing / 2]);
    ylim(ax, [0, 1.05]);
    ylabel(ax, 'Pearson r');
    box(ax, 'off');
    legend(ax, handles, {'Runway', 'Ladder'}, 'Location', 'southoutside', ...
        'Orientation', 'horizontal', 'Box', 'off', 'FontSize', style.font_size - 1);
end

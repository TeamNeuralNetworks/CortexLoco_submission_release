%% CSP_FIG_PHASE_PROPORTIONS Share of phase-locked neurons in each task, over all neurons and over optotagged neurons.
%
%   figHandle = csp_fig_phase_proportions(out, style)
%
% OUT is the output of csp_phase_comparison (this function only draws). Two panels,
% each a pair of bars (runway, ladder) with the chi-square result between them
% (*** p < 0.001, ** p < 0.01, * p < 0.05, ns otherwise) and the counts in the labels.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_proportions(out, style)
    arguments
        out struct
        style struct
    end

    P = out.proportions;
    panelTitle = {'All neurons', 'Optotagged neurons'};

    figHandle = csp_new_figure(style, 'Phase-locked share', 'double', 0.4);
    tiledlayout(figHandle, 1, height(P), 'TileSpacing', 'compact', 'Padding', 'compact');

    for i = 1:height(P)
        ax = nexttile;
        hold(ax, 'on');

        %% one bar per task, in the task's colour
        pct = 100 * [P.runway_locked(i) / P.runway_total(i), P.ladder_locked(i) / P.ladder_total(i)];
        bar(ax, 1, pct(1), 0.6, 'FaceColor', style.task_colors.runway);
        bar(ax, 2, pct(2), 0.6, 'FaceColor', style.task_colors.ladder);

        %% significance above the bars
        top = max(pct) * 1.15;
        ylim(ax, [0, max(top * 1.2, 1)]);
        text(ax, 1.5, top, local_stars(P.p_chi2(i)), 'HorizontalAlignment', 'center', ...
            'FontWeight', 'bold');
        tickLabels = {sprintf('Runway (%d/%d)', P.runway_locked(i), P.runway_total(i)), ...
                      sprintf('Ladder (%d/%d)', P.ladder_locked(i), P.ladder_total(i))};
        set(ax, 'XTick', 1:2, 'XTickLabel', tickLabels);
        xlim(ax, [0.4 2.6]);
        ylabel(ax, 'Phase-locked neurons (%)');
        title(ax, sprintf('%s (p = %.3f)', panelTitle{i}, P.p_chi2(i)), 'FontSize', style.title_font_size);
        box(ax, 'off');
    end
end

%% LOCAL_STARS Significance label for a p value.
function s = local_stars(p)
    if p < 0.001
        s = '***';
    elseif p < 0.01
        s = '**';
    elseif p < 0.05
        s = '*';
    else
        s = 'ns';
    end
end

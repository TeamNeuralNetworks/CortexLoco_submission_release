%% CSP_FIG_PHASE_VENN Overlap of the stride-modulated, phase-locked and event-locked neurons, per task.
%
%   figHandle = csp_fig_phase_venn(out, style)
%
% OUT is the output of csp_phase_comparison (this function only draws). One
% area-proportional diagram per task: three circles (stride modulated, phase locked,
% event locked) whose areas follow the set sizes, each of the seven regions labelled
% with its exclusive neuron count. The layout is computed by venn.m (kept in this
% folder's private/ directory, copied unchanged from legacy_code/functions).
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_venn(out, style)
    arguments
        out struct
        style struct
    end

    tasks = {'runway', 'ladder'};
    labels = {'Runway', 'Ladder'};
    fill = {[0.60 0.50 0.95], [0.30 0.80 0.65], [0.98 0.72 0.25]};
    edge = {[0.40 0.30 0.75], [0.10 0.60 0.45], [0.75 0.50 0.10]};
    names = {'Stride modulated', 'Phase locked', 'Event locked'};

    figHandle = csp_new_figure(style, 'Stride, phase and event locked neurons', 'double', 0.5);
    tiledlayout(figHandle, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

    for c = 1:2
        ax = nexttile;
        hold(ax, 'on');
        axis(ax, 'equal');
        axis(ax, 'off');

        %% area-proportional circles from the seven exclusive counts
        % (venn takes them as A, B, C, AB, AC, BC, ABC; out.venn lists AB, AC, BC the same way)
        counts = out.venn.(tasks{c})';
        % venn.m cannot place circles around an empty region (its fit returns Inf), so
        % the layout uses 0.1 neuron there; the labels below keep the true counts
        layoutCounts = counts;
        layoutCounts(layoutCounts == 0) = 0.1;
        [circles, S] = venn(layoutCounts, 'FaceColor', fill, 'FaceAlpha', {0.45, 0.45, 0.45}, ...
            'EdgeColor', edge, 'LineWidth', 1.5);

        %% count of every non-empty region, at its centroid
        for r = 1:7
            if counts(r) > 0
                text(ax, S.ZoneCentroid(r, 1), S.ZoneCentroid(r, 2), sprintf('%d', counts(r)), ...
                    'HorizontalAlignment', 'center', 'FontWeight', 'bold');
            end
        end

        %% circle names as a legend under the diagram
        legend(ax, circles, names, 'Location', 'southoutside', 'Box', 'off', ...
            'Orientation', 'horizontal');
        title(ax, labels{c}, 'FontSize', style.title_font_size);
    end
end

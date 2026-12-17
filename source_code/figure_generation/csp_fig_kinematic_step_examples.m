%% CSP_FIG_KINEMATIC_STEP_EXAMPLES Real vs held-out-predicted trace, one clean example of each story.
%
%   figHandle = csp_fig_kinematic_step_examples(examples, style)
%
% EXAMPLES is a 2-element struct array (see csp_run_kinematic_step_amplitude,
% which builds it from csp_kinematic_step_examples' picks and
% csp_kinematic_step_trace's windowed traces), each with fields: label
% ('good' or 'rhythm'), dataset_id, cluster_id, behaviour, ev, r, p_value,
% time_ms, real, predicted, step_boundaries_ms.
%
% One panel per example: real and predicted traces overlaid over the
% neuron's most step-to-step-varied contiguous window (so real variation is
% actually visible), with a vertical line at every step boundary. The 'good'
% panel should show the predicted trace visibly rising and falling WITH the
% real one; the 'rhythm' panel should show a predicted trace that barely
% moves regardless of how much the real trace does -- confident EV, no real
% tracking.
%
% Author: Antoine Valera

function figHandle = csp_fig_kinematic_step_examples(examples, style)
    arguments
        examples struct
        style struct = csp_figure_style()
    end

    nPanels = numel(examples);
    figHandle = csp_new_figure(style, 'Kinematic step examples: real vs predicted trace', ...
        'double', 0.38);
    tl = tiledlayout(1, nPanels, 'Padding', 'compact', 'TileSpacing', 'normal');

    panelTitles = struct('good', 'Tracks real step-to-step variation', ...
        'rhythm', 'Confident EV, no real tracking -- looks like rhythm');

    for i = 1:nPanels
        ex = examples(i);
        ax = nexttile(tl, i);
        hold(ax, 'on');
        for b = 1:numel(ex.step_boundaries_ms)
            xline(ax, ex.step_boundaries_ms(b), 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);
        end
        hReal = plot(ax, ex.time_ms, ex.real, '-', 'Color', [0.15 0.15 0.15], ...
            'LineWidth', style.line_width + 0.3);
        hPred = plot(ax, ex.time_ms, ex.predicted, '-', 'Color', [0.85 0.20 0.20], ...
            'LineWidth', style.line_width);
        xlim(ax, [ex.time_ms(1), ex.time_ms(end)]);
        xlabel(ax, 'Time (ms)');
        if i == 1
            ylabel(ax, 'Kinematic value');
        end
        box(ax, 'off');

        storyTitle = ex.label;
        if isfield(panelTitles, ex.label)
            storyTitle = panelTitles.(ex.label);
        end
        % Three short lines, not two long ones: at 'compact' tile spacing a
        % two-line title sized for one panel overflows into its neighbour's
        % tile (same failure csp_fig_psth_pls_agreement's legend had) --
        % splitting the story headline from the identity line keeps every
        % line well inside the tile width.
        title(ax, {storyTitle, sprintf('c%d %s -- %s', ex.cluster_id, ex.behaviour, ex.dataset_id), ...
            sprintf('EV = %.1f%%, step r = %.2f, p = %.3g', 100 * ex.ev, ex.r, ex.p_value)}, ...
            'Interpreter', 'none', 'FontSize', style.font_size - 2);

        if i == nPanels
            legend(ax, [hReal, hPred], {'Real', 'Predicted (held out)'}, ...
                'Location', 'best', 'Box', 'off', 'FontSize', style.font_size - 1);
        end
    end

    sgtitle('Real vs held-out-predicted kinematic trace: one clean example of each story', ...
        'FontSize', style.title_font_size);
end

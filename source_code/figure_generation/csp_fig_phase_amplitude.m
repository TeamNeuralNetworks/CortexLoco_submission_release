%% CSP_FIG_PHASE_AMPLITUDE Locking amplitude of the phase-locked neurons, runway against ladder.
%
%   figHandle = csp_fig_phase_amplitude(out, style)
%
% OUT is the output of csp_phase_comparison (this function only draws). Bars are the
% mean and the standard error of the mean of Zscore_phase_lock over the phase-locked
% neurons of each task (with the spike filter), dots are the neurons; the title gives
% the two-sample t-test between the tasks.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_amplitude(out, style)
    arguments
        out struct
        style struct
    end

    tasks = {'runway', 'ladder'};
    labels = {'Runway', 'Ladder'};

    figHandle = csp_new_figure(style, 'Locking amplitude', 'single', 0.8);
    ax = axes(figHandle);
    hold(ax, 'on');

    for c = 1:2
        %% bar, error bar and dots of the phase-locked neurons of this task
        N = out.neurons(out.neurons.condition == tasks{c} & out.neurons.phase_locked, :);
        y = N.zscore_phase_lock;
        bar(ax, c, mean(y, 'omitnan'), 0.5, 'FaceColor', style.task_colors.(tasks{c}), 'FaceAlpha', 0.5);
        errorbar(ax, c, mean(y, 'omitnan'), std(y, 'omitnan') / sqrt(numel(y)), 'k', 'LineStyle', 'none');
        scatter(ax, c + local_jitter(numel(y)), y, 10, style.task_colors.(tasks{c}), 'filled');
    end

    set(ax, 'XTick', 1:2, 'XTickLabel', labels);
    xlim(ax, [0.4 2.6]);
    ylabel(ax, 'Phase-locking z score');
    a = out.amplitude;
    title(ax, sprintf('t(%d) = %.2f, p = %.3f', a.df, a.t, a.p_ttest), 'FontSize', style.title_font_size);
    box(ax, 'off');
end

%% LOCAL_JITTER Fixed horizontal spread of n points, so the figure is identical on every run.
function j = local_jitter(n)
    % golden-ratio sequence: evenly spread in [-0.25, 0.25], no random numbers
    j = (mod((1:n)' * 0.6180339887, 1) - 0.5) * 0.5;
end

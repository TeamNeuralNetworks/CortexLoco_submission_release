%% CSP_FIG_PHASE_MODULATION Stride-modulation index per neuron, and the share of stride-modulated and phase-locked neurons.
%
%   figHandle = csp_fig_phase_modulation(out, style)
%
% OUT is the output of csp_phase_comparison (this function only draws). Left: the
% modulation index of every neuron (1 - baseline / peak firing rate, in %) per task,
% with the stride-modulation threshold. Right: the share of each task's neurons that
% are stride modulated and that are phase locked (both with the spike filter).
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_modulation(out, style)
    arguments
        out struct
        style struct
    end

    tasks = {'runway', 'ladder'};
    labels = {'Runway', 'Ladder'};

    figHandle = csp_new_figure(style, 'Stride modulation', 'double', 0.4);
    tiledlayout(figHandle, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

    %% modulation index of every neuron
    ax = nexttile;
    hold(ax, 'on');
    for c = 1:2
        N = out.neurons(out.neurons.condition == tasks{c}, :);
        scatter(ax, c + local_jitter(height(N)), N.mod_index, 8, style.task_colors.(tasks{c}), 'filled');
    end
    yline(ax, out.params.stride_mod_threshold, 'k--');
    set(ax, 'XTick', 1:2, 'XTickLabel', labels);
    xlim(ax, [0.4 2.6]);
    ylim(ax, [0 100]);
    ylabel(ax, 'Modulation index (%)');
    box(ax, 'off');

    %% share of stride-modulated and phase-locked neurons
    ax = nexttile;
    hold(ax, 'on');
    for c = 1:2
        N = out.neurons(out.neurons.condition == tasks{c}, :);
        bar(ax, c - 0.18, 100 * sum(N.stride_mod) / height(N), 0.3, 'FaceColor', style.task_colors.(tasks{c}));
        bar(ax, c + 0.18, 100 * sum(N.phase_locked) / height(N), 0.3, 'FaceColor', style.task_colors.(tasks{c}), ...
            'FaceAlpha', 0.45);
    end
    set(ax, 'XTick', [0.82 1.18 1.82 2.18], 'XTickLabel', ...
        {'Stride Runway', 'Phase Runway', 'Stride Ladder', 'Phase Ladder'});
    xlim(ax, [0.4 2.6]);
    xtickangle(ax, 30);
    ylabel(ax, 'Neurons (%)');
    box(ax, 'off');
end

%% LOCAL_JITTER Fixed horizontal spread of n points, so the figure is identical on every run.
function j = local_jitter(n)
    % golden-ratio sequence: evenly spread in [-0.25, 0.25], no random numbers
    j = (mod((1:n)' * 0.6180339887, 1) - 0.5) * 0.5;
end

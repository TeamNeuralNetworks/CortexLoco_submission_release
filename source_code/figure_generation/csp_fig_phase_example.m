%% CSP_FIG_PHASE_EXAMPLE Step-cycle view of one neuron: warped raster, rate by phase, polar vectors.
%
%   figHandle = csp_fig_phase_example(ex, style, 'title', 'name of the neuron')
%
% EX is csp_phase_example_neuron()'s output. Left: raster, one row per step, one
% dot per spike at its phase of the warped cycle. Middle: firing rate (Hz) by
% phase, with the swing-to-stance transition as a red line when 'transition'
% (phase 0-1) is given. Right: polar plot of the real spikes (outer ring, black)
% and of one shuffle (inner ring, grey), each with its mean vector.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_example(ex, style, opts)
    arguments
        ex struct
        style struct = csp_figure_style()
        opts.title char = ''
        opts.transition double = []
    end

    figHandle = csp_new_figure(style, 'Step-cycle example neuron', 'double', 0.42);
    tl = tiledlayout(figHandle, 1, 3, 'Padding', 'compact', 'TileSpacing', 'compact');
    if ~isempty(opts.title)
        title(tl, opts.title, 'Interpreter', 'none', 'FontSize', style.title_font_size);
    end

    %% raster: one row per step
    ax = nexttile(tl);
    hold(ax, 'on');
    x = []; y = [];
    for i = 1:ex.n_steps
        x = [x; ex.step_phases{i}]; %#ok<AGROW>
        y = [y; i * ones(numel(ex.step_phases{i}), 1)]; %#ok<AGROW>
    end
    scatter(ax, x, y, 6, 'k', 'filled');
    if ~isempty(opts.transition)
        xline(ax, opts.transition, 'r-', 'LineWidth', 1);
    end
    xlim(ax, [0 1]); ylim(ax, [0, ex.n_steps + 1]);
    xlabel(ax, 'Phase of the step cycle'); ylabel(ax, 'Step');
    box(ax, 'off');

    %% firing rate by phase
    ax = nexttile(tl);
    hold(ax, 'on');
    centres = (ex.bin_edges(1:end-1) + ex.bin_edges(2:end)) / 2;
    bar(ax, centres, ex.rate_hz, 1, 'FaceColor', [0.35 0.35 0.35], 'EdgeColor', 'none');
    if ~isempty(opts.transition)
        xline(ax, opts.transition, 'r-', 'LineWidth', 1);
    end
    xlim(ax, [0 1]);
    xlabel(ax, 'Phase of the step cycle'); ylabel(ax, 'Firing rate (Hz)');
    box(ax, 'off');

    %% polar: real spikes and one shuffle, with their mean vectors
    layout = tl;
    pax = polaraxes(layout);
    pax.Layout.Tile = 3;
    hold(pax, 'on');
    local_polar(pax, ex.shuffle_phases, ex.shuffle_vector, 0.90, [0.7 0.7 0.7]);
    local_polar(pax, ex.phases, ex.real_vector, 1.05, [0 0 0]);
    rlim(pax, [0 1.5]);
    rticks(pax, [0 0.5 1]);
    thetaticks(pax, 0:45:315);
    thetaticklabels(pax, {'0', '0.125', '0.25', '0.375', '0.5', '0.625', '0.75', '0.875'});
    title(pax, sprintf('R = %.2f (data), %.2f (shuffle)', ex.real_vector(2), ex.shuffle_vector(2)), ...
        'FontSize', style.font_size);
end

%% LOCAL_POLAR Spike phases on a ring of the given radius and the mean vector arrow.
function local_polar(pax, phases, vector, radius, color)
    theta = 2 * pi * phases;
    polarscatter(pax, theta, radius * ones(size(theta)), 10, color, 'filled', ...
        'MarkerFaceAlpha', 0.6);
    if all(isfinite(vector))
        arrow = 1.2 * vector(2);
        polarplot(pax, [0, vector(1)], [0, arrow], '-', 'Color', color, 'LineWidth', 2.5);
        polarscatter(pax, vector(1), arrow, 60, color, 'filled');
    end
end

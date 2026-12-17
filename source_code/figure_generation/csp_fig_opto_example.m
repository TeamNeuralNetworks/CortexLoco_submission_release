%% CSP_FIG_OPTO_EXAMPLE Raster and PSTH of one unit around the laser pulses.
%
%   figHandle = csp_fig_opto_example(ex, style, 'laser_s', [0 0.1], 'title', 'unit name')
%
% EX is csp_opto_example_neuron()'s output. Top: raster, one row per laser pulse
% and one tick per spike, with the laser pulse as a blue band. Bottom: the
% smoothed PSTH (Hz). 'laser_s' is the [start stop] of the pulse in seconds
% relative to the onset (default [0 0.1], the 100 ms pulse of the recordings).
%
% Author: Charlotte Bichara

function figHandle = csp_fig_opto_example(ex, style, opts)
    arguments
        ex struct
        style struct = csp_figure_style()
        opts.laser_s (1,2) double = [0 0.1]
        opts.title char = ''
    end

    figHandle = csp_new_figure(style, 'Optotagged unit', 'single', 1.1);
    tl = tiledlayout(figHandle, 2, 1, 'Padding', 'compact', 'TileSpacing', 'compact');
    if ~isempty(opts.title)
        title(tl, opts.title, 'Interpreter', 'none', 'FontSize', style.title_font_size);
    end

    %% raster: laser band behind one tick per spike
    ax = nexttile(tl);
    hold(ax, 'on');
    rectangle(ax, 'Position', [opts.laser_s(1), 0, diff(opts.laser_s), ex.n_pulses], ...
        'Curvature', 0.2, 'FaceColor', [51 153 255] / 255, 'FaceAlpha', 0.5, ...
        'EdgeColor', 'none');
    x = [ex.spike_time_s'; ex.spike_time_s'; nan(1, numel(ex.spike_time_s))];
    y = [ex.spike_trial' - 1; ex.spike_trial'; nan(1, numel(ex.spike_trial))];
    plot(ax, x(:), y(:), 'k');
    xlim(ax, ex.window_s); ylim(ax, [0 ex.n_pulses]);
    ylabel(ax, 'Laser pulse');
    set(ax, 'XTickLabel', []);
    box(ax, 'off');

    %% PSTH
    ax = nexttile(tl);
    plot(ax, ex.bins_s, ex.psth_hz, 'k', 'LineWidth', 1);
    xlim(ax, ex.window_s);
    xlabel(ax, 'Time from laser onset (s)'); ylabel(ax, 'Firing rate (Hz)');
    box(ax, 'off');
end

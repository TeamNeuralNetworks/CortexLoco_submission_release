%% CSP_FIG_PHASE_POLAR Preferred phase of the phase-locked neurons, and the distribution of peak phases.
%
%   figHandle = csp_fig_phase_polar(out, transition, style)
%
% OUT is the output of csp_phase_comparison (this function only draws). Top row, one
% polar plot per task: each phase-locked neuron (p < 0.05, no spike filter) is a dot
% at its preferred phase, at a radius equal to its locking strength and coloured by
% its depth along the probe. Bottom row: the distribution of the significant peak
% phases (neurons with a peak bin of 0 are left out), smoothed over 10 bins around the
% cycle. The red ray is the transition of the reference step (TRANSITION, a fraction of
% the cycle, per task); the dashed black ray is phase 0.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_polar(out, transition, style)
    arguments
        out struct
        transition struct   % fields runway, ladder: transition as a fraction of the cycle
        style struct
    end

    tasks = {'runway', 'ladder'};
    labels = {'Runway', 'Ladder'};

    figHandle = csp_new_figure(style, 'Preferred phases', 'double', 0.9);
    layout = tiledlayout(figHandle, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

    %% preferred phase and locking strength of the phase-locked neurons
    for c = 1:2
        pax = polaraxes(layout);
        pax.Layout.Tile = c;
        hold(pax, 'on');
        N = out.neurons(out.neurons.condition == tasks{c} & out.neurons.phase_locked_all ...
            & ~isnan(out.neurons.pref_phase), :);
        polarscatter(pax, N.pref_phase, N.locking, 30, N.depth, 'filled');
        polarplot(pax, 2 * pi * transition.(tasks{c}) * [1 1], [0 1], 'r-', 'LineWidth', 1.5);
        local_orient(pax);
        rlim(pax, [0 1]);
        title(pax, sprintf('%s (n = %d)', labels{c}, height(N)), 'FontSize', style.title_font_size);
        colormap(pax, jet(256));
        if c == 2
            cb = colorbar(pax);
            cb.Label.String = 'Depth (um)';
        end
    end

    %% distribution of the significant peak phases
    for c = 1:2
        pax = polaraxes(layout);
        pax.Layout.Tile = 2 + c;
        hold(pax, 'on');
        N = out.neurons(out.neurons.condition == tasks{c}, :);
        nBins = size(out.z_maps.(tasks{c}), 2);

        % share of neurons per peak bin, smoothed around the cycle
        counts = histcounts(N.peak_bin(N.peak_bin > 0), 0.5:1:nBins + 0.5, 'Normalization', 'probability');
        smoothed = csp_circular_smooth(counts, 10);

        % bin i sits at the end of its phase interval, so the last bin is at angle 0
        theta = 2 * pi * (1:nBins) / nBins;
        polarplot(pax, [theta theta(1)], [smoothed smoothed(1)], '-o', 'Color', style.task_colors.(tasks{c}), ...
            'MarkerSize', 3);
        rmax = max(smoothed);
        polarplot(pax, [0 0], [0 rmax], 'k--', 'LineWidth', 1);
        polarplot(pax, 2 * pi * transition.(tasks{c}) * [1 1], [0 rmax], 'r--', 'LineWidth', 1.2);
        local_orient(pax);
        title(pax, sprintf('%s: peak phases', labels{c}), 'FontSize', style.title_font_size);
    end
end

%% LOCAL_ORIENT Put phase 0 on the right and count phases counter-clockwise.
function local_orient(pax)
    pax.ThetaZeroLocation = 'right';
    pax.ThetaDir = 'counterclockwise';
end

%% CSP_FIG_PHASE_Z_HEATMAP Z-scored firing rate over the step cycle, one row per neuron, sorted by peak phase.
%
%   figHandle = csp_fig_phase_z_heatmap(out, transition, style)
%
% OUT is the output of csp_phase_comparison (this function only draws). One panel
% per task. Each row is the neuron's firing rate over the phase bins, z-scored
% against its shuffled profiles, smoothed over 5 bins around the cycle. Rows are
% sorted by the phase bin of their peak; neurons whose peak is not significant
% (|z| < 1.96) have peak bin 0 and sit at the top. Red dots mark the peak bin and the
% red vertical line marks the transition of the reference step (swing onset of the
% warped step), TRANSITION giving it as a fraction of the cycle for each task.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_z_heatmap(out, transition, style)
    arguments
        out struct
        transition struct   % fields runway, ladder: transition as a fraction of the cycle
        style struct
    end

    tasks = {'runway', 'ladder'};
    labels = {'Runway', 'Ladder'};

    %% one panel per task
    figHandle = csp_new_figure(style, 'Z-scored phase profiles', 'double', 0.55);
    tiledlayout(figHandle, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

    for c = 1:2
        ax = nexttile;
        hold(ax, 'on');

        %% sort the neurons by the phase bin of their peak
        N = out.neurons(out.neurons.condition == tasks{c}, :);
        Z = out.z_maps.(tasks{c});
        [~, order] = sort(N.peak_bin, 'ascend');

        %% smooth around the cycle and draw
        S = csp_circular_smooth(Z(order, :), 5);
        % neurons that never fire have no z score (null variance 0): leave them blank
        imagesc(ax, S, 'AlphaData', ~isnan(S));
        axis(ax, 'tight');
        set(ax, 'YDir', 'reverse');
        local_z_colormap(ax, 4, out.params.z_threshold);

        %% mark the peak bins and the transition of the reference step
        scatter(ax, N.peak_bin(order), 1:numel(order), 2, 'r', 'filled');
        xline(ax, transition.(tasks{c}) * size(Z, 2), 'r', 'LineWidth', 1.5);

        title(ax, labels{c}, 'FontSize', style.title_font_size);
        xlabel(ax, 'Phase bin');
        if c == 1
            ylabel(ax, 'Neuron');
        else
            cb = colorbar(ax);
            cb.Label.String = 'Z score';
        end
    end
end

%% LOCAL_Z_COLORMAP Diverging blue-white-red colormap centred on z = 0, saturating at the significance threshold.
function local_z_colormap(ax, zLimit, threshold)
    nHalf = 128;
    neg = linspace(-zLimit, 0, nHalf)';
    pos = linspace(0, zLimit, nHalf)';

    % blue to white for negative z, white to red for positive z
    shadeNeg = interp1([-zLimit, -threshold, 0], [0, 0.5, 1], neg);
    shadePos = interp1([0, threshold, zLimit], [1, 0.5, 0], pos);
    cmap = [[shadeNeg, shadeNeg, ones(nHalf, 1)]; [ones(nHalf, 1), shadePos, shadePos]];

    colormap(ax, cmap);
    clim(ax, [-zLimit, zLimit]);
end

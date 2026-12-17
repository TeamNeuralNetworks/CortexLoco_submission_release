%% CSP_FIG_PHASE_GROUPS_HEATMAP Phase-binned firing rate of every neuron, grouped by stride modulation and phase locking.
%
%   figHandle = csp_fig_phase_groups_heatmap(out, transition, style)
%
% OUT is the output of csp_phase_comparison (this function only draws). One panel
% per task, three blocks of rows from top to bottom: neurons that are neither stride
% modulated nor phase locked, phase locked neurons that are not stride modulated,
% and stride modulated neurons (the phase locked set here is p < 0.05 with no spike
% filter, as in the manuscript script). Inside a block the rows are sorted by the bin of the
% firing-rate maximum. Each row is smoothed over the cycle (span 10, i.e. 9 bins) and
% rescaled to 0-1. Green dots are the preferred phase of the phase-locked neurons,
% red dots the maximum, the red line the transition of the reference step.
%
% Like the manuscript script, the maps are cut to an even number of bins.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_groups_heatmap(out, transition, style)
    arguments
        out struct
        transition struct   % fields runway, ladder: transition as a fraction of the cycle
        style struct
    end

    tasks = {'runway', 'ladder'};
    labels = {'Runway', 'Ladder'};
    greys = repmat(linspace(0.8, 0.2, 64)', 1, 3);

    %% one panel per task
    figHandle = csp_new_figure(style, 'Phase profiles by group', 'double', 0.55);
    tiledlayout(figHandle, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

    for c = 1:2
        ax = nexttile;
        hold(ax, 'on');

        %% cut to an even number of bins and find each neuron's maximum
        N = out.neurons(out.neurons.condition == tasks{c}, :);
        nBins = floor(size(out.fr_maps.(tasks{c}), 2) / 2) * 2;
        FR = out.fr_maps.(tasks{c})(:, 1:nBins);
        [~, peakBin] = max(FR, [], 2);

        %% three blocks, each sorted by the bin of the maximum
        stride = find(N.stride_mod);
        locked = setdiff(find(N.phase_locked_all), stride);
        neither = setdiff((1:height(N))', [stride; locked]);
        order = [local_sorted(neither, peakBin); local_sorted(locked, peakBin); local_sorted(stride, peakBin)];

        %% smooth around the cycle, rescale each row to 0-1 and draw
        S = csp_circular_smooth(FR(order, :), 10);
        S = (S - min(S, [], 2)) ./ (max(S, [], 2) - min(S, [], 2));
        imagesc(ax, S);
        axis(ax, 'tight');
        set(ax, 'YDir', 'reverse');
        colormap(ax, greys);

        %% preferred phase of the phase-locked neurons, in bins of the drawn map
        rowOf = zeros(height(N), 1);
        rowOf(order) = 1:numel(order);
        hasPhase = N.phase_locked_all & ~isnan(N.pref_phase);
        prefBin = mod(N.pref_phase(hasPhase), 2 * pi) / (2 * pi) * nBins;
        scatter(ax, prefBin, rowOf(hasPhase), 8, 'MarkerFaceColor', style.task_colors.(tasks{c}), ...
            'MarkerEdgeColor', 'k', 'LineWidth', 0.3);

        %% maximum, block dividers and transition of the reference step
        scatter(ax, peakBin(order), 1:numel(order), 8, 'MarkerFaceColor', 'r', ...
            'MarkerEdgeColor', 'k', 'LineWidth', 0.3);
        yline(ax, numel(neither) + 0.5, 'w--', 'LineWidth', 1);
        if ~isempty(stride)
            yline(ax, numel(neither) + numel(locked) + 0.5, 'w--', 'LineWidth', 1);
        end
        xline(ax, transition.(tasks{c}) * nBins, 'r', 'LineWidth', 1.5);

        title(ax, labels{c}, 'FontSize', style.title_font_size);
        xlabel(ax, 'Phase bin');
        if c == 1
            ylabel(ax, 'Neuron');
        else
            colorbar(ax);
        end
    end
end

%% LOCAL_SORTED Rows of one block ordered by ascending peak bin.
function rows = local_sorted(rows, peakBin)
    [~, o] = sort(peakBin(rows), 'ascend');
    rows = rows(o);
end

%% CSP_FIG_PHASE_PAIRED_HEATMAPS Phase profiles of the neurons recorded in both tasks, runway next to ladder.
%
%   figHandle = csp_fig_phase_paired_heatmaps(out, transition, style)
%
% OUT is the output of csp_phase_comparison (this function only draws). The paired
% neurons are the same clusters of the same recording in both tasks. Top row: pairs
% that are not phase locked in both tasks; bottom row: pairs phase locked in both.
% In each row the runway panel (left) and the ladder panel (right) show the same
% neurons in the same order, sorted by the bin of their runway firing-rate maximum,
% so a diagonal that moves between the panels is a shift of the preferred phase. Each
% row is smoothed over the cycle (span 10, i.e. 9 bins) and rescaled to 0-1; the maps
% are cut to an even number of bins, as in the manuscript script. The red line is the
% transition of the reference step.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_phase_paired_heatmaps(out, transition, style)
    arguments
        out struct
        transition struct   % fields runway, ladder: transition as a fraction of the cycle
        style struct
    end

    tasks = {'runway', 'ladder'};
    labels = {'Runway', 'Ladder'};
    P = out.paired.neurons;
    nRunway = sum(out.neurons.condition == "runway");

    %% pairs of each row of panels (rows of the per-task map matrices)
    sets = {P.not_locked_both, 'not phase locked in both tasks'; ...
            P.locked_both,     'phase locked in both tasks'};
    rowIn = struct('runway', P.row_runway, 'ladder', P.row_ladder - nRunway);

    figHandle = csp_new_figure(style, 'Paired neurons', 'double', 0.8);
    tiledlayout(figHandle, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

    for s = 1:2
        %% order of the pairs: by the runway maximum, shared by both panels
        pick = find(sets{s, 1});
        FR = struct();
        for c = 1:2
            nBins = floor(size(out.fr_maps.(tasks{c}), 2) / 2) * 2;
            FR.(tasks{c}) = out.fr_maps.(tasks{c})(rowIn.(tasks{c})(pick), 1:nBins);
        end
        [~, peakBin] = max(FR.runway, [], 2);
        [~, order] = sort(peakBin, 'ascend');

        for c = 1:2
            ax = nexttile;
            nBins = size(FR.(tasks{c}), 2);

            %% smooth around the cycle, rescale each row to 0-1 and draw
            M = csp_circular_smooth(FR.(tasks{c})(order, :), 10);
            M = (M - min(M, [], 2)) ./ (max(M, [], 2) - min(M, [], 2));
            imagesc(ax, M);
            axis(ax, 'tight');
            set(ax, 'YDir', 'reverse');
            ax.YTick = unique(round(ax.YTick));     % whole neurons only
            xline(ax, transition.(tasks{c}) * nBins, 'r', 'LineWidth', 1.5);

            title(ax, sprintf('%s, %s (n = %d)', labels{c}, sets{s, 2}, numel(pick)), ...
                'FontSize', style.title_font_size);
            if s == 2
                xlabel(ax, 'Phase bin');
            end
            if c == 1
                ylabel(ax, 'Neuron');
            end
        end
    end
end

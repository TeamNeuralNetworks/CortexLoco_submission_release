%% CSP_FIG_DATASET_COMPARE Does a neuron give the same answer in both tasks?
%
%   figHandle = csp_fig_dataset_compare(csp_compare_datasets({A, B}))
%
% Left: preferred lag in dataset A against the same neuron's preferred lag in
% dataset B, one dot per (neuron, behaviour), with the identity line. A neuron
% whose lag is a property of the cell sits on that line; scatter away from it is
% the task changing the answer, the estimate being noisy, or both.
%
% Right: the distribution of lag differences for the pairs significant in BOTH
% runs. Centred and narrow means the lag transfers; wide or bimodal means it
% does not, and the left panel should be read neuron by neuron rather than as a
% correlation.
%
% ONLY FILLED MARKERS COUNT. Open markers are pairs where at least one run did
% not reach significance, so at least one of the two lags is the argmax of a
% flat scan. They are drawn because their number is the context for the rest --
% a tight line through six filled points out of eighty is a weaker claim than
% the correlation alone suggests.
%
% Author: Antoine Valera

function figHandle = csp_fig_dataset_compare(comparison, style)
    arguments
        comparison struct
        style struct = csp_figure_style()
    end

    if comparison.n_pairable == 0
        error('csp_fig_dataset_compare:nothingPaired', ...
            ['This comparison paired no neurons: the datasets do not share a ' ...
             'recording_id. Compare one animal across conditions.']);
    end

    pairs = comparison.pairs;
    behaviours = unique({pairs.behaviour}, 'stable');
    colors = csp_behaviour_colors(behaviours, style);

    figHandle = csp_new_figure(style, 'Dataset comparison', 'double', 0.46);
    tiledlayout(1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% panel 1: lag against lag, filled markers = significant in both runs
    ax = nexttile;
    hold(ax, 'on');

    allLags = [vertcat(pairs.lag_a_ms); vertcat(pairs.lag_b_ms)];
    lim = max(abs(allLags(isfinite(allLags))), [], 'omitnan');
    if isempty(lim) || ~isfinite(lim) || lim <= 0; lim = 400; end
    lim = [-lim, lim] * 1.05;

    plot(ax, lim, lim, '--', 'Color', [0.6 0.6 0.6], 'LineWidth', 0.6);
    xline(ax, 0, 'Color', [0.88 0.88 0.88]);
    yline(ax, 0, 'Color', [0.88 0.88 0.88]);

    handles = gobjects(1, numel(behaviours));
    for k = 1:numel(pairs)
        p = pairs(k);
        c = colors(strcmp(behaviours, p.behaviour), :);
        both = p.sig_a & p.sig_b;

        scatter(ax, p.lag_a_ms(~both), p.lag_b_ms(~both), 14, c, ...
            'MarkerEdgeAlpha', 0.45, 'LineWidth', 0.5);
        h = scatter(ax, p.lag_a_ms(both), p.lag_b_ms(both), 22, c, 'filled', ...
            'MarkerFaceAlpha', 0.85);
        idx = find(strcmp(behaviours, p.behaviour), 1);
        if ~isempty(h) && ~isgraphics(handles(idx)); handles(idx) = h; end
    end

    xlim(ax, lim); ylim(ax, lim);
    axis(ax, 'square'); box(ax, 'off');
    xlabel(ax, sprintf('Preferred lag, %s (ms)', pairs(1).dataset_a), ...
        'Interpreter', 'none');
    ylabel(ax, sprintf('Preferred lag, %s (ms)', pairs(1).dataset_b), ...
        'Interpreter', 'none');
    title(ax, 'Same neuron, both tasks', 'FontWeight', 'normal');
    drawn = isgraphics(handles);
    if any(drawn)
        legend(ax, handles(drawn), behaviours(drawn), 'Location', 'northwest', ...
            'Box', 'off', 'Interpreter', 'none', 'FontSize', style.font_size - 1);
    end

    %% panel 2: the differences that count -- significant in both runs only
    ax2 = nexttile;
    hold(ax2, 'on');
    diffs = [];
    for k = 1:numel(pairs)
        both = pairs(k).sig_a & pairs(k).sig_b;
        diffs = [diffs; pairs(k).lag_difference_ms(both)]; %#ok<AGROW>
    end
    diffs = diffs(isfinite(diffs));

    if isempty(diffs)
        text(ax2, 0.5, 0.5, local_nothing_paired_text(comparison), ...
            'Units', 'normalized', 'HorizontalAlignment', 'center', ...
            'Interpreter', 'none', 'Color', [0.45 0.45 0.45]);
        axis(ax2, 'off');
    else
        histogram(ax2, diffs, 'BinWidth', 40, 'FaceColor', [0.35 0.35 0.35], ...
            'EdgeColor', 'none');
        xline(ax2, 0, '--', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.0);
        xlabel(ax2, 'Lag difference, B - A (ms)');
        ylabel(ax2, 'Neuron-behaviour pairs');
        % Counts are integers; the default tick spacing invents halves at these
        % sample sizes and makes the axis look like a density.
        yticks(ax2, 0:max(1, ceil(max(ylim(ax2)) / 5)):max(ylim(ax2)));
        title(ax2, sprintf('n = %d significant in both, median %+.0f ms', ...
            numel(diffs), median(diffs)), 'FontWeight', 'normal');
        box(ax2, 'off');
    end

    sgtitle(sprintf('%s -- %d neuron-behaviour pairs, %s p < %.2g', ...
        pairs(1).recording_id, numel([pairs.lag_a_ms]), comparison.correction, ...
        comparison.alpha), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_NOTHING_PAIRED_TEXT Say which of the three reasons applies.
function txt = local_nothing_paired_text(comparison)
    if ~all(comparison.datasets.HasNull)
        txt = sprintf(['No null was computed for at least one run,\n' ...
            'so no pair can be called significant.\n' ...
            'Re-run both with csp_params_pls(''n_shuffle'', 200).']);
    elseif strcmp(comparison.correction, 'fwer')
        txt = sprintf(['No neuron passed in both runs.\n\n' ...
            'The max-statistic correction is family-wide over\n' ...
            'every neuron x lag, which is severe on small\n' ...
            'populations. Try ''correction'', ''raw'' to see the\n' ...
            'uncorrected picture before concluding anything.']);
    else
        txt = sprintf(['No neuron passed in both runs, even\n' ...
            'uncorrected. The two tasks did not agree on\n' ...
            'any cell here.']);
    end
end

%% CSP_FIG_KINEMATIC_STEP_STATS Population view: does real step-to-step amplitude predict the held-out prediction, across every qualifying pair?
%
%   figHandle = csp_fig_kinematic_step_stats(groupStats, style)
%   figHandle = csp_fig_kinematic_step_stats(..., 'label', 'Runway')
%
% GROUPSTATS is csp_kinematic_step_examples' per-(dataset, neuron, behaviour)
% table: one row per pair, with its held-out EV, step count, and the Pearson
% correlation (r, p_value) between that pair's real and predicted per-step
% amplitude.
%
% Left panel: distribution of r across every pair, coloured by whether that
% pair's correlation itself clears p < 0.05. Middle panel: r against EV -- if
% high-EV pairs were reliably the ones that track real variation, this would
% show a rising trend; a flat or weak one says EV alone does not tell you
% whether a neuron's kinematic tuning is real detail or rhythm. Right panel:
% the same pass/fail split as the left panel, collapsed from PAIRS to
% DISTINCT NEURONS among the qualifying pair pool -- a neuron with several
% (behaviour) pairs counts as "passing" if ANY one of its pairs clears p <
% 0.05 & r > 0, so the pair-level n reported on the left (e.g. 22 of 134
% pairs) can be read back as how many distinct neurons that corresponds to.
%
% The reported test is a one-sample Wilcoxon signed-rank test of r against 0
% across every qualifying pair (not just the significant ones) -- the
% population-level answer to "across every pair that cleared the EV
% threshold, does real step-to-step variation predict the model's own
% held-out prediction at all". Requires the Statistics and Machine Learning
% Toolbox (signrank); the figure still draws without it, with a note instead
% of the test line.
%
% Author: Antoine Valera

function figHandle = csp_fig_kinematic_step_stats(groupStats, style, varargin)
    arguments
        groupStats table
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('label', ''), 'csp_fig_kinematic_step_stats', varargin);

    valid = isfinite(groupStats.r) & isfinite(groupStats.p_value);
    r = groupStats.r(valid);
    p = groupStats.p_value(valid);
    ev = 100 * groupStats.ev(valid);
    sig = p < 0.05 & r > 0;

    figHandle = csp_new_figure(style, 'Kinematic step stats: population', 1.35 * style.double_column_cm, 0.32);
    tl = tiledlayout(1, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% left: distribution of the per-pair real-vs-predicted step correlation
    ax = nexttile(tl, 1);
    hold(ax, 'on');
    xline(ax, 0, 'Color', [0.6 0.6 0.6], 'LineWidth', 0.6, 'HandleVisibility', 'off');
    edges = -1:0.1:1;
    histogram(ax, r(~sig), edges, 'FaceColor', [0.6 0.6 0.6], 'FaceAlpha', 0.75, ...
        'EdgeColor', 'none', 'DisplayName', 'n.s. or negative');
    histogram(ax, r(sig), edges, 'FaceColor', [0.20 0.55 0.20], 'FaceAlpha', 0.85, ...
        'EdgeColor', 'none', 'DisplayName', 'p < 0.05, r > 0');
    xlabel(ax, 'Pearson r (real vs predicted step amplitude)');
    ylabel(ax, sprintf('Pairs (n = %d)', numel(r)));
    legend(ax, 'Location', 'best', 'Box', 'off', 'FontSize', style.font_size - 1);
    box(ax, 'off');
    title(ax, sprintf('%d of %d pairs (%.0f%%) track real step-to-step variation', ...
        nnz(sig), numel(r), 100 * nnz(sig) / max(numel(r), 1)), ...
        'FontSize', style.font_size, 'FontWeight', 'normal');

    %% middle: does a high EV predict a real correlation, or not?
    ax = nexttile(tl, 2);
    hold(ax, 'on');
    yline(ax, 0, 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);
    scatter(ax, ev(~sig), r(~sig), 22, [0.6 0.6 0.6], 'filled', 'MarkerFaceAlpha', 0.7);
    scatter(ax, ev(sig), r(sig), 22, [0.20 0.55 0.20], 'filled', 'MarkerFaceAlpha', 0.8);
    if nnz(valid) >= 3
        [rEvR, pEvR] = corr(ev, r, 'Type', 'Pearson');
        evCorrText = sprintf('EV vs r: Pearson r = %.2f, p = %.3g', rEvR, pEvR);
    else
        evCorrText = 'too few pairs for EV-vs-r correlation';
    end
    xlabel(ax, 'Held-out EV (%)');
    ylabel(ax, 'Pearson r (real vs predicted step amplitude)');
    box(ax, 'off');
    title(ax, evCorrText, 'FontSize', style.font_size, 'FontWeight', 'normal');

    %% right: same pass/fail split, collapsed from pairs to distinct neurons
    ax = nexttile(tl, 3);
    [nNeuronsTotal, nNeuronsPass] = local_neuron_pass_counts(groupStats(valid, :), sig);
    if nNeuronsTotal > 0
        p3 = csp_round_pie(ax, [nNeuronsPass, nNeuronsTotal - nNeuronsPass], ...
            {'p < 0.05, r > 0', 'n.s. or negative'});
        patches3 = p3(1:2:end);
        patches3(1).FaceColor = [0.20 0.55 0.20];
        patches3(2).FaceColor = [0.6 0.6 0.6];
    else
        text(ax, 0.5, 0.5, 'no qualifying pairs', 'HorizontalAlignment', 'center');
        axis(ax, 'off');
    end
    title(ax, sprintf('%d of %d distinct neurons with >=1 qualifying pair (%.0f%%) pass', ...
        nNeuronsPass, nNeuronsTotal, 100 * nNeuronsPass / max(nNeuronsTotal, 1)), ...
        'FontSize', style.font_size, 'FontWeight', 'normal');

    scope = local_scope_text(opts.label);
    sgtitle(sprintf('%s: %s', scope, local_signrank_text(r)), ...
        'FontSize', style.title_font_size, 'Interpreter', 'none');
end

%% LOCAL_SCOPE_TEXT Keep pooled and condition-specific figures unambiguous.
function txt = local_scope_text(label)
    if isempty(label)
        txt = 'Across every qualifying pair';
    else
        txt = sprintf('%s qualifying pairs', char(label));
    end
end

%% LOCAL_NEURON_PASS_COUNTS Collapse pair-level significance to distinct (dataset, cluster) neurons.
%
% A neuron can appear in this pool once per qualifying behaviour, so counting
% pairs overstates how many actual neurons are involved. A neuron "passes" if
% ANY of its own pairs is significant (p < 0.05, r > 0), matching how a reader
% would ask "does this neuron track real step-to-step amplitude at all".
function [nTotal, nPass] = local_neuron_pass_counts(validGroupStats, sig)
    neuronKey = strcat(validGroupStats.dataset_id, {'#'}, ...
        arrayfun(@(c) sprintf('%d', c), validGroupStats.cluster_id, 'UniformOutput', false));
    uniqueNeurons = unique(neuronKey);
    nTotal = numel(uniqueNeurons);
    nPass = numel(unique(neuronKey(sig)));
end

%% LOCAL_SIGNRANK_TEXT One-sample Wilcoxon signed-rank test of r against 0, or a note if unavailable.
function txt = local_signrank_text(r)
    r = r(isfinite(r));
    if numel(r) < 3
        txt = sprintf('n = %d, too few pairs for a population test', numel(r));
        return
    end
    try
        [p, ~, stats] = signrank(r);
        txt = sprintf('median r = %.2f, Wilcoxon signed-rank vs 0: p = %.3g, n = %d', ...
            median(r), p, numel(r));
        if isfield(stats, 'zval')
            txt = sprintf('%s (z = %.2f)', txt, stats.zval);
        end
    catch
        txt = sprintf('median r = %.2f, n = %d (signrank unavailable -- Statistics Toolbox required)', ...
            median(r), numel(r));
    end
end

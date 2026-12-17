%% CSP_FIG_LAG_SIGNIFICANCE Example neurons' per-lag null: which lags individually clear it.
%
%   figHandle = csp_fig_lag_significance(results, style)
%   figHandle = csp_fig_lag_significance(results, style, 'n_examples', 8)
%   figHandle = csp_fig_lag_significance(results, style, 'clusters', [12 47])
%
% The canonical PLS null (csp_pls2_null.m) tests two different things from the
% same surrogates: the neuron's FULL joint model (results.null, one p-value per
% neuron x behaviour), and each LAG's own attribution against a threshold set
% by that neuron's own null draws' max over lags (results.null.lag, family =
% lags). "Which lag is the peak" (best_lag_idx) has always been reported; this
% figure is the first place that lag pick is actually tested rather than just
% taken as the argmax of a noisy profile.
%
% One panel per example neuron x its preferred behaviour: the observed
% lag_effect curve, the per-lag significance threshold from that neuron's own
% null (a flat line -- the family-wise correction pools every lag into one
% joint null, so one neuron gets one threshold, not one per lag), and which
% lags individually clear it.
%
% OPTIONS
%   'n_examples' how many neurons to show when 'clusters' is not given
%                (default 6). Picked by joint_ev among neurons whose full
%                model clears the null, richest first, so the panels show
%                real structure rather than an arbitrary sample.
%   'clusters'   explicit cluster_ids to show instead of the automatic pick
%
% Author: Charlotte Bichara

function figHandle = csp_fig_lag_significance(results, style, varargin)
    arguments
        results struct
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options( ...
        struct('n_examples', 6, 'clusters', []), 'csp_fig_lag_significance', varargin);

    hasLagNull = results.null.computed && isfield(results.null, 'lag') && ...
        results.null.lag.computed;
    if ~hasLagNull
        figHandle = local_no_null_figure(results, style);
        return
    end

    %% pick which neurons to show, and each one's behaviour to show it under
    [rows, behaviourIdx] = local_pick_examples(results, opts);
    nPanels = numel(rows);
    if nPanels == 0
        figHandle = local_no_significant_figure(results, style);
        return
    end

    lags = results.lags_ms;
    alpha = results.null.alpha;
    nCols = min(3, nPanels);
    nRows = ceil(nPanels / nCols);
    figHandle = csp_new_figure(style, ...
        sprintf('Fig. 5S1D per-lag significance: %s', results.dataset_id), ...
        'double', 0.32 * nRows + 0.22);
    tiledlayout(nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'loose');

    %% one panel per example neuron x behaviour
    for i = 1:nPanels
        n = rows(i);
        b = behaviourIdx(i);
        ax = nexttile;
        hold(ax, 'on');

        observedPct = 100 * squeeze(results.pls2.per_neuron.lag_effect(n, b, :));
        thresholdPct = 100 * squeeze(results.null.lag.threshold(n, b, :));
        pValueLag = squeeze(results.null.lag.p_value(n, b, :));
        sig = pValueLag < alpha;

        plot(ax, lags, thresholdPct, '--', 'Color', [0.55 0.55 0.55], 'LineWidth', 1);
        plot(ax, lags, observedPct, '-', 'Color', [0.2 0.2 0.2], 'LineWidth', 1.1);
        plot(ax, lags(~sig), observedPct(~sig), 'o', ...
            'MarkerSize', 4, 'MarkerEdgeColor', [0.55 0.55 0.55], 'MarkerFaceColor', 'none');
        plot(ax, lags(sig), observedPct(sig), 'o', 'MarkerSize', 5, ...
            'MarkerEdgeColor', csp_colors(1), 'MarkerFaceColor', csp_colors(1));

        peakIdx = results.best_lag_idx(n, b);
        hasPeak = isfinite(peakIdx);
        if hasPeak
            xline(ax, lags(peakIdx), ':', 'Color', csp_colors(1), 'LineWidth', 0.9);
        end

        xline(ax, 0, 'Color', [0 0 0 0.25], 'LineWidth', 0.6);
        xlim(ax, [lags(1), lags(end)]);
        xlabel(ax, 'Lag (ms)');
        if mod(i - 1, nCols) == 0
            ylabel(ax, 'Lag effect, \DeltaEV (%)');
        end
        if hasPeak
            peakSig = results.null.lag.p_value_at_peak(n, b) < alpha;
            peakText = sprintf('peak @ %+.0f ms (%s)', lags(peakIdx), ...
                local_peak_label(peakSig));
        else
            peakText = 'no resolved peak (flat profile)';
        end
        title(ax, sprintf('cluster %d -- %s\n%s', ...
            results.cluster_ids(n), results.behaviours{b}, peakText), ...
            'Interpreter', 'none', 'FontSize', style.font_size);
        box(ax, 'off');
    end

    sgtitle(sprintf(['%s -- dashed = per-neuron max-stat-over-lags threshold, ' ...
        'filled = that lag clears it (\\alpha = %.2g)'], results.dataset_id, alpha), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_PICK_EXAMPLES Neurons/behaviours to show: explicit clusters, or richest joint_ev first.
function [rows, behaviourIdx] = local_pick_examples(results, opts)
    sig = results.null.p_value < results.null.alpha;
    [~, preferred] = csp_preferred_behaviour_index(results.best_ev, sig);

    if ~isempty(opts.clusters)
        rows = find(ismember(results.cluster_ids, opts.clusters));
    else
        candidates = find(any(sig, 2));
        [~, order] = sort(results.pls2.per_neuron.joint_ev(candidates), 'descend');
        candidates = candidates(order);
        rows = candidates(1:min(opts.n_examples, numel(candidates)));
    end

    behaviourIdx = nan(size(rows));
    for i = 1:numel(rows)
        n = rows(i);
        if isfinite(preferred(n))
            behaviourIdx(i) = preferred(n);
        else
            [~, behaviourIdx(i)] = max(results.best_ev(n, :));
        end
    end
    keep = isfinite(behaviourIdx);
    rows = rows(keep);
    behaviourIdx = behaviourIdx(keep);
end

%% LOCAL_PEAK_LABEL Short text for whether the reported peak itself is significant.
function s = local_peak_label(peakSig)
    if peakSig
        s = 'peak significant';
    else
        s = 'peak not significant';
    end
end

%% LOCAL_NO_NULL_FIGURE A placeholder panel explaining why nothing can be shown.
function figHandle = local_no_null_figure(results, style)
    figHandle = csp_new_figure(style, 'FigLagSignificance', 'double', 0.3);
    ax = axes(figHandle);
    axis(ax, 'off');
    text(ax, 0.5, 0.5, sprintf(['No per-lag permutation null was computed.\n' ...
        'Re-run with csp_params_pls(''n_shuffle'', 200).']), ...
        'HorizontalAlignment', 'center', 'FontSize', style.font_size + 2);
    title(ax, sprintf('%s -- nothing to show', results.dataset_id), ...
        'FontSize', style.title_font_size);
end

%% LOCAL_NO_SIGNIFICANT_FIGURE A placeholder panel for a dataset with no significant neuron.
function figHandle = local_no_significant_figure(results, style)
    figHandle = csp_new_figure(style, 'FigLagSignificance', 'double', 0.3);
    ax = axes(figHandle);
    axis(ax, 'off');
    text(ax, 0.5, 0.5, 'No full-model-significant neuron to show.', ...
        'HorizontalAlignment', 'center', 'FontSize', style.font_size + 2);
    title(ax, sprintf('%s -- nothing to show', results.dataset_id), ...
        'FontSize', style.title_font_size);
end

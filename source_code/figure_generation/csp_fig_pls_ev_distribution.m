%% CSP_FIG_PLS_EV_DISTRIBUTION Distribution of peak EV, one histogram per behaviour, significant pairs only.
%
%   figHandle = csp_fig_pls_ev_distribution(resultsList, style)
%   figHandle = csp_fig_pls_ev_distribution(resultsList, style, 'correction', 'raw')
%
% Replaces csp_fig_lag_distribution.m, which plotted one point per
% individually-significant LAG (a separate, much more lenient per-lag null,
% see csp_pls2_null.m) -- inconsistent with every sibling figure in this PLS
% family (csp_fig_group_channel_pairs, csp_fig_neuron_roster, the reference
% table's own *_sig_by_behavior), which all count one (neuron, behaviour)
% PAIR as significant using the single whole-model peak test (null.p_value).
% That mismatch was what made a caption like "469 significant lags, 50
% neurons" for one behaviour read as a contradiction against
% csp_fig_group_channel_pairs' own, differently-defined count on the same
% run -- the two figures were quietly answering different questions.
%
% This shows exactly the population csp_fig_group_channel_pairs counts, as a
% distribution instead of a bar height: one histogram per behaviour of every
% significant pair's own best_ev -- the neuron's held-out EV at its own
% nominal peak (best/max) lag. One value per significant pair, so each
% panel's total count matches csp_fig_group_channel_pairs' bar for that same
% behaviour exactly.
%
% Pass RESULTSLIST already restricted to the population you want pooled (one
% condition, one behaviour_set) -- this figure does not split or filter by
% condition itself, matching the "draw the figure once per condition" idiom
% csp_paper_manifest.m already uses for the rest of this figure family.
%
% One panel per behaviour in RESULTSLIST{1}.behaviours -- 4 for the onset step
% events, 6 for the kinematics joint angles, whatever the run actually covers.
%
% OPTIONS
%   'correction'   which PLS null p-value counts as significant: 'fwer'
%                  (max-statistic corrected), 'raw', or 'auto' (default --
%                  matches whichever correction THIS run's own null was
%                  computed with, results.null.correction, the same auto-match
%                  csp_fig_group_channel_pairs.m uses and for the same reason:
%                  a legacy_cleanup_v2 run computes its null with
%                  multiple_comparison='none', so every sibling figure in that
%                  run reads raw p-values -- hardcoding 'fwer' here would show
%                  a different, incompatible set of significant pairs on that
%                  same run.
%
% Author: Antoine Valera

function figHandle = csp_fig_pls_ev_distribution(resultsList, style, varargin)
    arguments
        resultsList
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('correction', 'auto'), ...
        'csp_fig_pls_ev_distribution', varargin);
    opts.correction = validatestring(opts.correction, {'fwer', 'raw', 'auto'});

    %% pool datasets, resolve which p-value column counts as significant
    R = local_as_cell(resultsList);
    behaviours = R{1}.behaviours;
    nBeh = numel(behaviours);
    colors = csp_behaviour_colors(behaviours, style);

    if ~R{1}.null.computed
        figHandle = local_no_null_figure(R, style);
        return
    end
    opts.correction = local_resolve_correction(opts.correction, R);

    %% every significant pair's own best_ev, one pooled list per behaviour
    evByBehaviour = cell(1, nBeh);
    for b = 1:nBeh
        evByBehaviour{b} = [];
    end
    for r = 1:numel(R)
        res = R{r};
        if strcmp(opts.correction, 'raw')
            pValue = res.null.p_value_raw;
        else
            pValue = res.null.p_value_fwer;
        end
        sig = pValue < res.null.alpha;
        for b = 1:nBeh
            evByBehaviour{b} = [evByBehaviour{b}; 100 * res.best_ev(sig(:, b), b)];
        end
    end

    %% one panel per behaviour: a plain histogram of that behaviour's significant pairs' peak EV
    nCols = min(4, nBeh);
    nRows = ceil(nBeh / nCols);
    conditions = unique(cellfun(@(r) r.condition, R, 'UniformOutput', false), 'stable');
    figHandle = csp_new_figure(style, sprintf('Fig. 5S1E significant EV distribution: %s', ...
        strjoin(conditions, '+')), 'double', 0.28 * nRows + 0.16);
    tl = tiledlayout(figHandle, nRows, nCols, 'Padding', 'compact', 'TileSpacing', 'compact');

    for b = 1:nBeh
        ax = nexttile(tl);
        hold(ax, 'on');
        xline(ax, 0, 'Color', [0.75, 0.75, 0.75], 'LineWidth', 0.8);
        histogram(ax, evByBehaviour{b}, 'FaceColor', colors(b, :), 'EdgeColor', colors(b, :), ...
            'FaceAlpha', 0.78, 'LineWidth', 0.25);

        xlabel(ax, 'Peak EV (%)');
        if mod(b - 1, nCols) == 0
            ylabel(ax, 'Significant pairs');
        end
        title(ax, sprintf('%s\n%d significant pairs', behaviours{b}, numel(evByBehaviour{b})), ...
            'Interpreter', 'none', 'FontSize', style.font_size);
        box(ax, 'off');
    end

    %% whole-figure title: total pairs pooled, matching csp_fig_group_channel_pairs' own total
    allPairs = sum(cellfun(@numel, evByBehaviour));
    sgtitle(sprintf('%s -- %d significant (neuron, behaviour) pairs pooled across %d dataset(s) (\\alpha = %.2g, %s)', ...
        strjoin(conditions, '+'), allPairs, numel(R), R{1}.null.alpha, opts.correction), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_RESOLVE_CORRECTION 'auto' matches whatever correction this run's own null used.
function correction = local_resolve_correction(requested, R)
    if ~strcmp(requested, 'auto')
        correction = requested;
        return
    end
    runCorrection = R{1}.null.correction;
    mismatched = ~cellfun(@(r) strcmp(r.null.correction, runCorrection), R);
    if any(mismatched)
        error('csp_fig_pls_ev_distribution:mixedCorrection', ...
            ['The supplied results were not all computed with the same null correction. ' ...
             'Re-run consistently, or pass ''correction'' explicitly to override.']);
    end
    if strcmp(runCorrection, 'none')
        correction = 'raw';
    else
        correction = 'fwer';
    end
end

%% LOCAL_AS_CELL Accept either one results struct or a cell array of them.
function R = local_as_cell(resultsList)
    if iscell(resultsList)
        R = resultsList(:)';
    else
        R = {resultsList};
    end
end

%% LOCAL_NO_NULL_FIGURE A placeholder panel explaining why nothing can be shown.
function figHandle = local_no_null_figure(R, style)
    figHandle = csp_new_figure(style, 'FigPlsEvDistribution', 'double', 0.35);
    ax = axes(figHandle);
    axis(ax, 'off');
    text(ax, 0.5, 0.5, sprintf(['No permutation null was computed.\n' ...
        'Re-run with csp_params_pls(''n_shuffle'', 200).']), ...
        'HorizontalAlignment', 'center', 'FontSize', style.font_size + 2);
    title(ax, sprintf('%d dataset(s) -- nothing to show', numel(R)), ...
        'FontSize', style.title_font_size);
end

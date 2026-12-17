%% CSP_FIG_PSTH_PLS_AGREEMENT Summarize how the two methods agree, by condition.
%
%   figHandle = csp_fig_psth_pls_agreement(comparisons, style)
%
% Port of the original cleanup_v2 group summary: each condition gets one pie
% chart splitting matched neuron-behaviour pairs into five classes.
%
%   Match (++)  both methods significant for at least one shared behaviour --
%               a positive concordance, the two methods agreeing there IS
%               something there
%   Match (--)  neither method significant anywhere for that neuron -- a
%               negative concordance, the two methods agreeing there is
%               NOTHING there. Two shades of the same green mark these as
%               both "agreement", just of opposite kinds: a large Match (--)
%               slice is not the same finding as a large Match (++) one, and
%               conflating them (as the old single "Good" category did) reads
%               as more positive agreement than the data supports.
%   PSTH only   at least one PSTH-significant behaviour, no PLS-significant one
%   PLS only    at least one PLS-significant behaviour, no PSTH-significant one
%   Mismatch    both methods significant somewhere, but not on the same behaviour
%
% This is a compact complement to the scatter plots: it shows whether the two
% methods tend to point to the same event class at all, before asking how close
% their lag or effect-size estimates are.
%
% Author: Charlotte Bichara, Antoine Valera

function figHandle = csp_fig_psth_pls_agreement(comparisons, style)
    arguments
        comparisons
        style struct = csp_figure_style()
    end

    results = local_as_cell(comparisons);
    conditions = {'runway', 'ladder'};
    categoryLabels = {'Match (++)', 'Match (--)', 'PSTH only', 'PLS only', 'Mismatch'};
    % Two shades of the same green for the two concordance classes -- see the
    % header on why they are not pooled into one "Good" slice.
    categoryColors = [0.20 0.55 0.20; 0.72 0.86 0.62; 0.20 0.47 0.80; 0.88 0.53 0.20; 0.60 0.60 0.60];

    figHandle = csp_new_figure(style, 'PSTH vs PLS agreement', 'double', 0.48);
    tl = tiledlayout(1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

    totalPairs = 0;
    for conditionIndex = 1:numel(conditions)
        pooled = local_pool_condition(results, conditions{conditionIndex});
        [counts, nPairs] = local_category_counts(pooled);
        totalPairs = totalPairs + nPairs;

        ax = nexttile(tl, conditionIndex);
        hold(ax, 'on');
        keep = counts > 0;
        p = csp_round_pie(ax, counts(keep), categoryLabels(keep));
        patches = p(1:2:end);
        kept = find(keep);
        for i = 1:numel(patches)
            patches(i).FaceColor = categoryColors(kept(i), :);
        end
        title(ax, sprintf('%s (n = %d pairs)', local_condition_label(conditions{conditionIndex}), nPairs), ...
            'FontSize', style.title_font_size, 'FontWeight', 'normal');
    end

    % Proxy handles, not the pies' own patches: an implicit legend(ax, labels)
    % pairs labels against whichever slices that one axes happens to contain,
    % so a category missing from THAT pie (count 0) silently shifts every
    % label after it by one -- explicit swatches keyed to categoryColors are
    % correct regardless of which slices either pie actually has.
    legendAx = nexttile(tl, 1);
    legendHandles = gobjects(1, numel(categoryLabels));
    for i = 1:numel(categoryLabels)
        legendHandles(i) = patch(legendAx, NaN, NaN, categoryColors(i, :));
    end
    % Layout.Tile('south'), not 'Location','southoutside': the latter anchors to
    % legendAx alone, which is only the Runway tile's half of the figure width
    % -- too narrow for 5 columns of these (longer than the old 4) labels, so
    % the leftmost entry silently clips off the exported page. Tile('south')
    % gives the legend the whole tiledlayout's width instead.
    lg = legend(legendAx, legendHandles, categoryLabels, 'Orientation', 'horizontal', ...
        'NumColumns', 5, 'Box', 'off', 'FontSize', style.font_size - 1);
    lg.Layout.Tile = 'south';
    title(tl, sprintf('PSTH vs PLS significance agreement -- %d matched pairs pooled by condition', totalPairs), ...
        'FontSize', style.title_font_size, 'Interpreter', 'none');
end

%% LOCAL_AS_CELL Accept one comparison struct or a cell array of them.
function out = local_as_cell(comparisons)
    if iscell(comparisons)
        out = comparisons;
    else
        out = {comparisons};
    end
end

%% LOCAL_POOL_CONDITION Concatenate one condition's matched-pair significance matrices.
function pooled = local_pool_condition(results, condition)
    use = cellfun(@(x) strcmpi(x.condition, condition), results);
    if ~any(use)
        error('csp_fig_psth_pls_agreement:missingCondition', ...
            'No saved comparison artifact for %s.', condition);
    end
    selected = results(use);
    % selected{:}.psth_sig would chain dot-indexing onto the multi-element
    % comma-separated list {:} produces once numel(selected) > 1, which MATLAB
    % rejects -- extract the field per cell first, then concatenate that.
    pooled = struct();
    psthSig = cellfun(@(x) x.psth_sig, selected, 'UniformOutput', false);
    pooled.psth_sig = vertcat(psthSig{:});
    plsSig = cellfun(@(x) x.pls_sig, selected, 'UniformOutput', false);
    pooled.pls_sig = vertcat(plsSig{:});
end

%% LOCAL_CATEGORY_COUNTS Reproduce the original agreement classes on the pooled pairs, concordance split in two.
function [counts, nPairs] = local_category_counts(pooled)
    anyPsth = any(pooled.psth_sig, 2);
    anyPls = any(pooled.pls_sig, 2);
    anyBoth = any(pooled.psth_sig & pooled.pls_sig, 2);

    matchPlus = anyBoth;
    matchMinus = ~anyPsth & ~anyPls;
    psthOnly = anyPsth & ~anyPls;
    plsOnly = anyPls & ~anyPsth;
    mismatch = ~(matchPlus | matchMinus | psthOnly | plsOnly);

    counts = [nnz(matchPlus), nnz(matchMinus), nnz(psthOnly), nnz(plsOnly), nnz(mismatch)];
    nPairs = sum(counts);
end


%% LOCAL_CONDITION_LABEL Title-cased condition label.
function label = local_condition_label(condition)
    label = [upper(condition(1)), lower(condition(2:end))];
end

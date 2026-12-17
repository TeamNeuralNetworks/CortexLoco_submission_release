%% CSP_FIG_PLS_ONSET_KINEMATICS_AGREEMENT Summarize how onset-PLS2 and kinematics-PLS2 agree, by condition.
%
%   figHandle = csp_fig_pls_onset_kinematics_agreement(refTable, style)
%
% Same pie-chart layout as csp_fig_psth_pls_agreement.m, but for the two
% PLS2 models instead of PSTH-vs-PLS: onset PLS2 (4 discrete step events)
% against kinematics PLS2 (the continuous joint-angle targets). Each neuron
% is reduced to "significant on at least one of its own behaviours" on each
% side (PLS2_onset_sig_global / PLS2_kin_sig_global, written by
% csp_augment_reference_table.m), so every neuron falls into exactly one of
% four classes:
%
%   Match (++)         both models significant somewhere
%   Match (--)          neither model significant anywhere
%   Onset only          onset PLS2 significant, kinematics PLS2 not
%   Kinematics only     kinematics PLS2 significant, onset PLS2 not
%
% There is deliberately no fifth "Mismatch" class here. csp_fig_psth_pls_agreement's
% Mismatch means "both significant, but not on the SAME behaviour" -- meaningful
% because PSTH and PLS-onset share one behaviour set (the 4 step events) to
% disagree about. Onset and kinematics behaviours are two different sets
% entirely (4 discrete events vs continuous joint-angle targets, per
% csp_fig_kinematic_onset_correlation.m's header), so there is no shared
% behaviour for the two methods to agree or disagree ON -- only whether each
% found something at all. A neuron significant on both sides is therefore
% folded into Match (++) rather than invented a mismatch it has no basis for.
%
% REFTABLE is an already-loaded copy of the reference table (see
% csp_run_pls_onset_kinematics_agreement.m, which loads the latest one and
% calls this). This function itself never loads or computes.
%
% Author: Antoine Valera

function figHandle = csp_fig_pls_onset_kinematics_agreement(refTable, style)
    arguments
        refTable table
        style struct = csp_figure_style()
    end

    required = {'PLS2_onset_sig_global', 'PLS2_onset_updated', ...
        'PLS2_kin_sig_global', 'PLS2_kin_updated', 'Behavior'};
    missing = required(~ismember(required, refTable.Properties.VariableNames));
    if ~isempty(missing)
        error('csp_fig_pls_onset_kinematics_agreement:missingColumns', ...
            ['Reference table is missing %s. Run csp_run_kinematics_batch ' ...
             'and csp_run_onset_batch first.'], strjoin(missing, ', '));
    end

    conditions = {'Catwalk', 'Ladder'};
    conditionLabels = {'Runway', 'Ladder'};
    categoryLabels = {'Match (++)', 'Match (--)', 'Onset only', 'Kinematics only'};
    % Two shades of green for the two concordance classes, same convention as
    % csp_fig_psth_pls_agreement.m; blue/orange reused from that figure's
    % "PSTH only"/"PLS only" swatches, standing in here for "onset only"/
    % "kinematics only" -- no gray Mismatch swatch, since that class doesn't exist.
    categoryColors = [0.20 0.55 0.20; 0.72 0.86 0.62; 0.20 0.47 0.80; 0.88 0.53 0.20];

    figHandle = csp_new_figure(style, 'PLS2 onset vs kinematics agreement', 'double', 0.48);
    tl = tiledlayout(1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

    totalNeurons = 0;
    for conditionIndex = 1:numel(conditions)
        [counts, nNeurons] = local_category_counts(refTable, conditions{conditionIndex});
        totalNeurons = totalNeurons + nNeurons;

        ax = nexttile(tl, conditionIndex);
        hold(ax, 'on');
        keep = counts > 0;
        p = csp_round_pie(ax, counts(keep), categoryLabels(keep));
        patches = p(1:2:end);
        kept = find(keep);
        for i = 1:numel(patches)
            patches(i).FaceColor = categoryColors(kept(i), :);
        end
        title(ax, sprintf('%s (n = %d neurons)', conditionLabels{conditionIndex}, nNeurons), ...
            'FontSize', style.title_font_size, 'FontWeight', 'normal');
    end

    % Proxy handles keyed to categoryColors, not the pies' own patches -- a
    % category missing from one condition (count 0) would otherwise shift
    % every label after it, same reasoning as csp_fig_psth_pls_agreement.m.
    legendAx = nexttile(tl, 1);
    legendHandles = gobjects(1, numel(categoryLabels));
    for i = 1:numel(categoryLabels)
        legendHandles(i) = patch(legendAx, NaN, NaN, categoryColors(i, :));
    end
    lg = legend(legendAx, legendHandles, categoryLabels, 'Orientation', 'horizontal', ...
        'NumColumns', 4, 'Box', 'off', 'FontSize', style.font_size - 1);
    lg.Layout.Tile = 'south';
    title(tl, sprintf('PLS2 onset vs kinematics significance agreement -- %d neurons pooled by condition', totalNeurons), ...
        'FontSize', style.title_font_size, 'Interpreter', 'none');
end

%% LOCAL_CATEGORY_COUNTS One condition's four-way onset/kinematics agreement split.
function [counts, nNeurons] = local_category_counts(refTable, condition)
    inCondition = strcmp(refTable.Behavior, condition);
    hasBoth = refTable.PLS2_onset_updated & refTable.PLS2_kin_updated;
    keep = inCondition & hasBoth;

    onsetSig = refTable.PLS2_onset_sig_global(keep);
    kinSig = refTable.PLS2_kin_sig_global(keep);

    matchPlus = onsetSig & kinSig;
    matchMinus = ~onsetSig & ~kinSig;
    onsetOnly = onsetSig & ~kinSig;
    kinOnly = kinSig & ~onsetSig;

    counts = [nnz(matchPlus), nnz(matchMinus), nnz(onsetOnly), nnz(kinOnly)];
    nNeurons = sum(counts);
end

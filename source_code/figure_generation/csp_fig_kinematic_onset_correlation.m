%% CSP_FIG_KINEMATIC_ONSET_CORRELATION Individual-neuron PLS2 EV: kinematics against onset, one dot per neuron.
%
%   figHandle = csp_fig_kinematic_onset_correlation(refTable, style)
%
% Each point is one neuron's OWN standalone PLS2 model -- fit using only that
% neuron's own activity (across its own lags) as the predictor, held out and
% cross-validated independently of every other neuron
% (results.pls2.per_neuron.ev in csp_pls2_analysis.m). This is NOT read from
% the joint/population PLS2 model (results.pls2.population.*, all neurons
% fit together) -- that comparison is csp_fig_global_model_kinematic_onset.m
% instead. Carries both PLS2_kin and PLS2_onset columns (written by
% csp_run_kinematics_batch and csp_run_onset_batch via
% csp_augment_reference_table), restricted to neurons significant in at least
% one of the two. The two behaviour sets don't pair up one-for-one (9
% continuous kinematic targets against 4 discrete step events), so this
% compares each neuron's *_best_score -- the best single behaviour within its
% own individual model, in each set -- rather than any per-behaviour match.
%
% REFTABLE is an already-loaded copy of the reference table (see
% csp_run_kinematic_onset_correlation.m, which loads the latest one and calls
% this). This function itself never loads or computes.
%
% Author: Antoine Valera

function figHandle = csp_fig_kinematic_onset_correlation(refTable, style)
    arguments
        refTable table
        style struct
    end

    %% restrict to neurons with both blocks present and at least one significant
    required = {'PLS2_kin_best_score', 'PLS2_kin_sig_global', 'PLS2_kin_updated', ...
        'PLS2_onset_best_score', 'PLS2_onset_sig_global', 'PLS2_onset_updated'};
    missing = required(~ismember(required, refTable.Properties.VariableNames));
    if ~isempty(missing)
        error('csp_fig_kinematic_onset_correlation:missingColumns', ...
            ['Reference table is missing %s. Run csp_run_kinematics_batch ' ...
             'and csp_run_onset_batch first.'], strjoin(missing, ', '));
    end

    hasBoth = refTable.PLS2_kin_updated & refTable.PLS2_onset_updated;
    sigEither = refTable.PLS2_kin_sig_global | refTable.PLS2_onset_sig_global;
    keep = hasBoth & sigEither;

    kin = refTable.PLS2_kin_best_score(keep);
    onset = refTable.PLS2_onset_best_score(keep);
    kinSig = refTable.PLS2_kin_sig_global(keep);
    onsetSig = refTable.PLS2_onset_sig_global(keep);
    bothSig = kinSig & onsetSig;

    %% pick a group for every point: coloured by which side(s) call it significant
    group = repmat({'onset only'}, nnz(keep), 1);
    group(kinSig & ~onsetSig) = {'kinematics only'};
    group(bothSig) = {'both'};
    groupOrder = {'both', 'kinematics only', 'onset only'};
    colors = csp_colors(3);

    figHandle = csp_new_figure(style, 'Individual-neuron kinematics vs onset EV', 'single', 0.8);
    ax = axes(figHandle); %#ok<LAXES>
    hold(ax, 'on');

    handles = gobjects(1, numel(groupOrder));
    for g = 1:numel(groupOrder)
        inGroup = strcmp(group, groupOrder{g});
        handles(g) = scatter(ax, kin(inGroup), onset(inGroup), 28, colors(g, :), ...
            'filled', 'MarkerFaceAlpha', 0.75);
    end

    %% correlation across every point shown, regardless of which side is significant
    if nnz(keep) >= 3
        [r, pValue] = corr(kin, onset, 'Type', 'Spearman', 'rows', 'complete');
        corrText = sprintf('Spearman r = %.2f, p = %.3g, n = %d', r, pValue, nnz(keep));
    else
        corrText = sprintf('n = %d (too few for a correlation)', nnz(keep));
    end

    xlabel(ax, 'Kinematics PLS2 best EV (%)');
    ylabel(ax, 'Onset PLS2 best EV (%)');
    title(ax, sprintf('Individual-neuron PLS2 EV: kinematics vs onset\n%s', corrText), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
    legend(ax, handles, groupOrder, 'Location', 'best', 'Box', 'off', 'Interpreter', 'none');
    box(ax, 'off');
end

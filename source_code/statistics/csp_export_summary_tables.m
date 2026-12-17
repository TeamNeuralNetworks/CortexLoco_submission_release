%% CSP_EXPORT_SUMMARY_TABLES Join stored PLS/PSTH results without mutating inputs.
%
%   [datasets, neurons, outDir] = csp_export_summary_tables()
%   ... = csp_export_summary_tables('save', false)
%
% DATASETTABLE has one row per animal/session/condition. NEURONTABLE has one row
% per matched neuron x behaviour. The latter is the de novo replacement for the
% old workflow that appended analysis columns to a shared MAT-file table.
%
% pls_p/psth_p are each run's own PRIMARY p-value (results.null.p_value) --
% NOT necessarily FWER-corrected. pls_correction is PLS's own
% results.null.correction verbatim ('none' or 'max_stat_fwer') -- exactly the
% raw-vs-FWER-across-neurons distinction pls_sig was decided with.
% psth_correction is PSTH's own results.null.correction verbatim too, but that
% field answers a DIFFERENT question for PSTH than for PLS -- it names how
% PSTH corrects across TIME BINS within one neuron x event (e.g.
% 'max_abs_over_time_per_neuron_event'), not whether psth_sig is corrected
% across neurons; legacy_cleanup_v2's own peak-vs-percentile decision (see
% csp_run_psth_cleanup_v2_compat.m) carries no cross-neuron correction at all,
% regardless of what this field says. Read it as "PSTH's own null, described
% in its own terms," not as a value directly comparable to pls_correction.
% (These columns were named pls_p_fwer/psth_p_fwer through schema summary/2;
% that name was simply wrong for any run computed with multiple_comparison
% other than 'max_stat_fwer' -- e.g. every legacy_cleanup_v2 sweep, whose
% column of that name held raw, uncorrected p-values.)
%
% Author: Charlotte Bichara, Antoine Valera

function [datasetTable, neuronTable, outDir] = csp_export_summary_tables(varargin)
    opts = csp_parse_options(struct('datasets', 'all', 'pls_params_id', '', ...
        'psth_params_id', '', 'save', true), 'csp_export_summary_tables', varargin);
    datasetIds = csp_resolve_datasets(opts.datasets);
    if isempty(opts.pls_params_id)
        opts.pls_params_id = csp_params_id(csp_params_pls(), 'pls');
    end
    if isempty(opts.psth_params_id)
        opts.psth_params_id = csp_params_id(csp_params_psth(), 'psth');
    end

    %% load and join each dataset's stored PLS and PSTH results
    p = csp_paths();
    neuronBlocks = cell(numel(datasetIds), 1);
    datasetRows = repmat(local_empty_dataset_row(), numel(datasetIds), 1);

    for d = 1:numel(datasetIds)
        id = datasetIds{d};
        pls = csp_load_artifact(fullfile(p.resultsRoot, 'pls', id, ...
            opts.pls_params_id, 'results.mat'), csp_results_schema('pls'));
        psth = csp_load_artifact(fullfile(p.resultsRoot, 'psth', id, ...
            opts.psth_params_id, 'results.mat'), csp_results_schema('psth'));
        [neuronBlocks{d}, datasetRows(d)] = local_join(pls, psth);
    end

    neuronTable = vertcat(neuronBlocks{:});
    datasetTable = struct2table(datasetRows);

    %% write both tables through the standard artifact + tidy-table path
    params = struct('datasets', {datasetIds}, ...
        'pls_params_id', opts.pls_params_id, 'psth_params_id', opts.psth_params_id);
    results = struct('schema', csp_results_schema('summary'), 'dataset_id', 'all', ...
        'dataset_table', datasetTable, 'neuron_behaviour_table', neuronTable);
    results.provenance = csp_provenance('inputs', {}, 'params', params, ...
        'params_id', csp_params_id(params, 'summary'));
    outDir = '';
    if opts.save
        % Keep the reproducible MAT/tidy artifact in data/, but put the
        % human-facing exports in the single tables/ tree.
        csp_write_results('summary', results, neuronTable);
        outDir = fullfile(p.tablesRoot, 'summary', 'all', ...
            results.provenance.params_id);
        if ~isfolder(outDir); mkdir(outDir); end
        writetable(datasetTable, fullfile(outDir, 'dataset_summary.tsv'), ...
            'FileType', 'text', 'Delimiter', '\t');
        writetable(neuronTable, fullfile(outDir, 'neuron_behaviour_summary.tsv'), ...
            'FileType', 'text', 'Delimiter', '\t');
        fprintf('csp_export_summary_tables: wrote %s\n', outDir);
    end
end

%% LOCAL_JOIN Match one dataset's PLS and PSTH results and build its rows.
function [T, row] = local_join(pls, psth)
    %% match neurons by cluster_id and behaviours by name
    [clusterIds, iPls, iPsth] = intersect( ...
        pls.cluster_ids(:), psth.cluster_ids(:), 'stable');
    [behaviours, bPls, bPsth] = intersect( ...
        pls.behaviours(:)', psth.events(:)', 'stable');
    if isempty(clusterIds) || isempty(behaviours)
        error('csp_export_summary_tables:noIntersection', ...
            'PLS and PSTH have no matched design for %s.', pls.dataset_id);
    end

    %% PSTH peak lag/z, and canonical PLS2 lag/EV, restricted to the matched design
    z = psth.psth_null_z(iPsth, bPsth, :);
    [psthPeakZ, peakIdx] = max(abs(z), [], 3, 'omitnan');
    % the stored peak |z| goes with the stored lag (the accepted peak under
    % the legacy joint amplitude+width null, not necessarily the tallest bin)
    if isfield(psth, 'peak_abs_z')
        psthPeakZ = psth.peak_abs_z(iPsth, bPsth);
    end
    if isfield(psth, 'peak_lag_ms')
        psthLag = psth.peak_lag_ms(iPsth, bPsth);
    else
        psthLag = reshape(psth.time_ms(peakIdx), size(peakIdx));
    end
    plsLag = pls.best_lag_ms(iPls, bPls);
    plsEv = 100 * pls.best_ev(iPls, bPls);
    plsJointEv = 100 * pls.pls2.per_neuron.joint_ev(iPls);
    if pls.null.computed
        plsP = pls.null.p_value(iPls, bPls);
        plsSig = plsP < pls.null.alpha;
        plsCorrection = pls.null.correction;
    else
        plsP = nan(numel(iPls), numel(bPls));
        plsSig = false(size(plsP));
        plsCorrection = 'none';
    end
    psthP = psth.null.p_value(iPsth, bPsth);
    if isfield(psth, 'significant')
        psthSig = psth.significant(iPsth, bPsth);
    else
        psthSig = psthP < psth.null.alpha;
    end
    if isfield(psth.null, 'correction')
        psthCorrection = psth.null.correction;
    else
        psthCorrection = 'none';
    end
    [~, psthPreferred] = max(psthPeakZ, [], 2);

    %% flatten to one row per (neuron, behaviour)
    nN = numel(clusterIds); nB = numel(behaviours); nRows = nN * nB;
    datasetId = repmat({pls.dataset_id}, nRows, 1);
    recordingId = repmat({pls.recording_id}, nRows, 1);
    mouseId = repmat({pls.mouse_id}, nRows, 1);
    sessionId = repmat({pls.session_id}, nRows, 1);
    condition = repmat({pls.condition}, nRows, 1);
    clusterId = repelem(clusterIds, nB);
    spikeCount = repelem(pls.spike_counts(iPls), nB);
    behaviour = repmat(behaviours(:), nN, 1);

    plsLagCol = reshape(plsLag', [], 1);
    plsEvCol = reshape(plsEv', [], 1);
    plsJointEvCol = repelem(plsJointEv, nB);
    plsPCol = reshape(plsP', [], 1);
    plsSigCol = reshape(plsSig', [], 1);
    plsCorrectionCol = repmat({plsCorrection}, nRows, 1);
    psthLagCol = reshape(psthLag', [], 1);
    psthPeakCol = reshape(psthPeakZ', [], 1);
    psthPCol = reshape(psthP', [], 1);
    psthSigCol = reshape(psthSig', [], 1);
    psthCorrectionCol = repmat({psthCorrection}, nRows, 1);
    bothSig = plsSigCol & psthSigCol;
    lagDifference = psthLagCol - plsLagCol;
    isPlsPreferred = false(nRows, 1);
    isPsthPreferred = false(nRows, 1);
    for n = 1:nN
        rows = (n - 1) * nB + (1:nB);
        matchedPreferred = find(bPls == pls.preferred(iPls(n)), 1);
        if ~isempty(matchedPreferred)
            isPlsPreferred(rows(matchedPreferred)) = true;
        end
        isPsthPreferred(rows(psthPreferred(n))) = true;
    end

    T = table(datasetId, recordingId, mouseId, sessionId, condition, clusterId, ...
        spikeCount, behaviour, plsLagCol, plsEvCol, plsPCol, plsCorrectionCol, plsSigCol, ...
        plsJointEvCol, ...
        psthLagCol, psthPeakCol, psthPCol, psthCorrectionCol, psthSigCol, bothSig, lagDifference, ...
        isPlsPreferred, isPsthPreferred, 'VariableNames', ...
        {'dataset_id','recording_id','mouse_id','session_id','condition', ...
         'cluster_id','spike_count','behaviour','pls_lag_ms','pls_ev_percent', ...
         'pls_p','pls_correction','pls_sig','pls_joint_ev_percent','psth_lag_ms', ...
         'psth_peak_null_z','psth_p','psth_correction', ...
         'psth_sig','both_sig','psth_minus_pls_lag_ms','is_pls_preferred', ...
         'is_psth_preferred'});

    %% one summary row for the whole dataset
    both = plsSig & psthSig & isfinite(plsLag) & isfinite(psthLag);
    row = local_empty_dataset_row();
    row.dataset_id = string(pls.dataset_id);
    row.recording_id = string(pls.recording_id);
    row.mouse_id = string(pls.mouse_id);
    row.session_id = string(pls.session_id);
    row.condition = string(pls.condition);
    row.n_neurons = nN;
    row.n_pairs = nN * nB;
    row.pls_correction = string(plsCorrection);
    row.psth_correction = string(psthCorrection);
    row.n_pls_sig = nnz(plsSig);
    row.n_psth_sig = nnz(psthSig);
    row.n_both_sig = nnz(both);
    row.fraction_pls_sig = nnz(plsSig) / numel(plsSig);
    row.fraction_psth_sig = nnz(psthSig) / numel(psthSig);
    row.fraction_both_sig = nnz(both) / numel(both);
    row.median_abs_lag_difference_ms = median(abs(psthLag(both) - plsLag(both)), 'omitnan');
    row.lag_correlation_both_sig = local_corr(psthLag(both), plsLag(both));
    row.effect_correlation_both_sig = local_corr(psthPeakZ(both), plsEv(both));
    row.preferred_behaviour_agreement = mean(pls.preferred(iPls) == psthPreferred);
    row.population_zero_lag_ev_percent = 100 * mean(pls.population.zero_lag_ev, 'omitnan');
    row.population_optimal_lag_ev_percent = 100 * mean(pls.population.optimal_lag_ev, 'omitnan');
    row.population_all_lag_ev_percent = 100 * mean(pls.population.all_lag_ev, 'omitnan');
end

%% LOCAL_CORR Pearson correlation of two vectors, restricted to their finite rows.
function r = local_corr(x, y)
    v = isfinite(x) & isfinite(y);
    if nnz(v) < 3
        r = NaN;
    else
        r = corr(x(v), y(v), 'Type', 'Pearson');
    end
end

%% LOCAL_EMPTY_DATASET_ROW One dataset-summary row with every field at its default.
function row = local_empty_dataset_row()
    row = struct('dataset_id', "", 'recording_id', "", 'mouse_id', "", ...
        'session_id', "", 'condition', "", 'n_neurons', 0, 'n_pairs', 0, ...
        'pls_correction', "", 'psth_correction', "", ...
        'n_pls_sig', 0, 'n_psth_sig', 0, 'n_both_sig', 0, ...
        'fraction_pls_sig', NaN, 'fraction_psth_sig', NaN, ...
        'fraction_both_sig', NaN, 'median_abs_lag_difference_ms', NaN, ...
        'lag_correlation_both_sig', NaN, 'effect_correlation_both_sig', NaN, ...
        'preferred_behaviour_agreement', NaN, 'population_zero_lag_ev_percent', NaN, ...
        'population_optimal_lag_ev_percent', NaN, 'population_all_lag_ev_percent', NaN);
end

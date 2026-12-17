%% CSP_PSTH_RESULTS_TO_RECORDS PSTH results, one row per neuron, for reference-table augmentation.
%
%   records = csp_psth_results_to_records(resultCells)
%
% RESULTCELLS is a cell array of csp_run_psth() results structs, one per
% dataset. Builds the per-neuron record shape csp_augment_reference_table
% expects directly from the struct fields -- peak |z| as the score, the
% selected lag estimator, the null threshold/p-value, and the already-primary
% results.significant flag (eligible & p_value_fwer < alpha, or its
% p_value_raw < alpha equivalent under a 'none' correction run).
%
% Author: Charlotte Bichara

function records = csp_psth_results_to_records(resultCells)
    arguments
        resultCells cell
    end

    blocks = cell(numel(resultCells), 1);
    for i = 1:numel(resultCells)
        res = resultCells{i};
        nClu = numel(res.cluster_ids);

        score = res.peak_abs_z;
        lag = res.peak_lag_ms;
        if res.null.computed
            threshold = res.null.threshold_z;
            pValue = res.null.p_value;
        else
            threshold = nan(size(score));
            pValue = nan(size(score));
        end
        sig = res.significant;

        score_by_behavior = cell(nClu, 1); lag_ms_by_behavior = cell(nClu, 1);
        threshold_by_behavior = cell(nClu, 1); p_by_behavior = cell(nClu, 1);
        sig_by_behavior = cell(nClu, 1);
        for n = 1:nClu
            score_by_behavior{n} = score(n, :);
            lag_ms_by_behavior{n} = lag(n, :);
            threshold_by_behavior{n} = threshold(n, :);
            p_by_behavior{n} = pValue(n, :);
            sig_by_behavior{n} = sig(n, :);
        end

        blocks{i} = table( ...
            repmat({res.mouse_id}, nClu, 1), repmat({res.recording_id}, nClu, 1), ...
            repmat({res.condition}, nClu, 1), res.cluster_ids(:), ...
            repmat({res.events(:)'}, nClu, 1), score_by_behavior, lag_ms_by_behavior, ...
            threshold_by_behavior, p_by_behavior, sig_by_behavior, ...
            'VariableNames', {'mouse_id', 'recording_id', 'condition', 'cluster_id', ...
            'behavior_labels', 'score_by_behavior', 'lag_ms_by_behavior', ...
            'threshold_by_behavior', 'p_by_behavior', 'sig_by_behavior'});
    end
    records = vertcat(blocks{:});
end

%% CSP_EVENT_KERNEL_RESULTS_TO_RECORDS Event-kernel results, one row per neuron, for reference-table augmentation.
%
%   records = csp_event_kernel_results_to_records(resultCells)
%
% RESULTCELLS is a cell array of csp_run_event_kernel() results structs, one
% per dataset. Per behaviour channel, the score is unique_ev (what that
% channel explains that no other channel does) with its own null; on top of
% that, the whole-model coupling test (ev_full: "coupled to the fitted
% channels -- step onsets or joint angles -- at all?") has no per-channel axis,
% so it is carried as the extra scalar
% full_score/full_threshold/full_p/full_sig block csp_augment_reference_table
% supports for exactly this case.
%
% Neurons a positioned run flagged (window_contains_top2 = 0: no window could
% hold both leading PLS peaks) are omitted, so a positioned export carries only
% attributions made with the response inside the window.
%
% Author: Antoine Valera

function records = csp_event_kernel_results_to_records(resultCells)
    arguments
        resultCells cell
    end

    blocks = cell(numel(resultCells), 1);
    for i = 1:numel(resultCells)
        res = resultCells{i};
        nClu = numel(res.cluster_ids);

        score = res.unique_ev;
        lag = res.peak_tap_ms;
        if res.null.computed
            threshold = res.null.unique.threshold;
            pValue = res.null.unique.p_value;
            sig = pValue < res.null.alpha;
            fullThreshold = res.null.full.threshold;
            fullP = res.null.full.p_value;
            fullSig = fullP < res.null.alpha;
        else
            threshold = nan(size(score));
            pValue = nan(size(score));
            sig = false(size(score));
            fullThreshold = nan(nClu, 1);
            fullP = nan(nClu, 1);
            fullSig = false(nClu, 1);
        end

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
            repmat({res.behaviours(:)'}, nClu, 1), score_by_behavior, lag_ms_by_behavior, ...
            threshold_by_behavior, p_by_behavior, sig_by_behavior, ...
            res.ev_full(:), fullThreshold(:), fullP(:), fullSig(:), ...
            'VariableNames', {'mouse_id', 'recording_id', 'condition', 'cluster_id', ...
            'behavior_labels', 'score_by_behavior', 'lag_ms_by_behavior', ...
            'threshold_by_behavior', 'p_by_behavior', 'sig_by_behavior', ...
            'full_score', 'full_threshold', 'full_p', 'full_sig'});

        % A positioned run whose window could not hold a neuron's two leading PLS
        % peaks has no trustworthy channel attribution for it, so that neuron is
        % left out of the export rather than reported with a truncated partition.
        % NaN (a fixed run, where the question was not asked) keeps the neuron.
        if isfield(res, 'window_contains_top2')
            flag = res.window_contains_top2(:);
            blocks{i} = blocks{i}(~(isfinite(flag) & flag == 0), :);
        end
    end
    records = vertcat(blocks{:});
end

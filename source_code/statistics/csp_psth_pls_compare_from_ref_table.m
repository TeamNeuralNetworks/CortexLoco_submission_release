%% CSP_PSTH_PLS_COMPARE_FROM_REF_TABLE PSTH-vs-PLS comparisons built from reference-table columns, not fresh Results.
%
%   comparisons = csp_psth_pls_compare_from_ref_table(refTable, datasetIds)
%
% csp_compare_psth_pls always compares whatever PSTH and PLS Results this
% branch just computed. This instead pairs the FROZEN legacy PSTH columns
% (zscore_and_thresh/ZscoreSig/TL_time_psth -- the original original
% cleanup_v2 numbers, carried forward unmodified by every
% csp_augment_reference_table call) against the fresh PLS2_onset_* columns
% from the same augmented table, for a one-off "does the story change against
% the original PSTH numbers" comparison -- not part of the normal pipeline.
%
% Builds a minimal synthetic plsResults/psthResults pair per dataset (just
% enough fields for csp_compare_psth_pls's schema check and matching logic)
% and calls the real function, so every downstream correlation/agreement
% computation is the same code the normal pipeline uses -- only the inputs
% differ.
%
% REFTABLE must already carry PLS2_onset_* columns (run csp_run_onset_batch /
% csp_demo_all first) alongside the original frozen legacy columns.
%
% Author: Charlotte Bichara, Antoine Valera

function comparisons = csp_psth_pls_compare_from_ref_table(refTable, datasetIds)
    arguments
        refTable table
        datasetIds cell
    end

    events = {'R swing', 'R stance', 'L swing', 'L stance'};
    comparisons = cell(1, numel(datasetIds));

    for d = 1:numel(datasetIds)
        datasetId = datasetIds{d};
        [row, recordingId, condition] = csp_recording_row(datasetId);
        mouseId = row.mouse_id{1};
        sessionId = row.session_id{1};
        legacyRecording = csp_legacy_recording_number(recordingId);
        conditionLabel = csp_legacy_condition_label(condition);

        mask = strcmp(string(refTable.Mouse), string(mouseId)) & ...
            refTable.Recording == legacyRecording & ...
            strcmpi(string(refTable.Behavior), conditionLabel) & ...
            ~cellfun(@isempty, refTable.zscore_and_thresh) & ...
            refTable.PLS2_onset_updated;
        sub = refTable(mask, :);
        n = height(sub);
        if n == 0
            comparisons{d} = [];
            continue
        end

        clusterIds = sub.Cluster_ID(:);

        %% frozen legacy PSTH side, fixed event order
        psthZ = nan(n, 4);
        psthThresh = nan(n, 4);
        psthLag = nan(n, 4);
        psthSig = false(n, 4);
        for r = 1:n
            zt = sub.zscore_and_thresh{r};
            psthZ(r, :) = zt(1, :);
            psthThresh(r, :) = zt(2, :);
            psthLag(r, :) = sub.TL_time_psth{r};
            psthSig(r, :) = logical(sub.ZscoreSig{r});
        end

        %% fresh PLS2_onset side, reindexed onto the same fixed event order
        plsEv = nan(n, 4);
        plsLag = nan(n, 4);
        plsP = nan(n, 4);
        for r = 1:n
            labels = sub.PLS2_onset_behavior_labels{r};
            [~, srcIdx, dstIdx] = intersect(labels, events, 'stable');
            score = sub.PLS2_onset_score_by_behavior{r};
            lag = sub.PLS2_onset_lag_ms_by_behavior{r};
            p = sub.PLS2_onset_p_by_behavior{r};
            plsEv(r, dstIdx) = score(srcIdx);
            plsLag(r, dstIdx) = lag(srcIdx);
            plsP(r, dstIdx) = p(srcIdx);
        end

        %% minimal synthetic Results structs -- just enough for csp_compare_psth_pls
        psthResults = struct();
        psthResults.schema = csp_results_schema('psth');
        psthResults.dataset_id = datasetId;
        psthResults.recording_id = recordingId;
        psthResults.condition = condition;
        psthResults.mouse_id = mouseId;
        psthResults.session_id = sessionId;
        psthResults.cluster_ids = clusterIds;
        psthResults.events = events;
        % A single "time bin" holding the known peak |z| -- local_psth_peak's
        % max(abs(z),[],3) over a singleton 3rd dimension just returns that
        % value back, and peak_lag_ms below overrides the lag it would
        % otherwise derive from time_ms/argmax.
        psthResults.psth_null_z = reshape(psthZ, n, 4, 1);
        psthResults.time_ms = 0;
        psthResults.peak_lag_ms = psthLag;
        psthResults.significant = psthSig;
        % The frozen table stores Z/threshold/significance, not a p-value --
        % this rough proxy (well below/above 0.05 by significance) exists only
        % so csp_compare_psth_pls's advisory "no significant pairs" check
        % (which reads null.p_value) has something non-empty to look at; it
        % never drives psthSig itself, which comes from .significant above.
        psthResults.null = struct('computed', true, 'threshold_z', psthThresh, ...
            'p_value', psthSig * 0.01 + ~psthSig * 0.5);

        plsResults = struct();
        plsResults.schema = csp_results_schema('pls');
        plsResults.dataset_id = datasetId;
        plsResults.recording_id = recordingId;
        plsResults.condition = condition;
        plsResults.mouse_id = mouseId;
        plsResults.session_id = sessionId;
        plsResults.cluster_ids = clusterIds;
        plsResults.behaviours = events;
        plsResults.best_lag_ms = plsLag;
        plsResults.best_ev = plsEv;
        % The stored p_by_behavior already reflects this run's own
        % multiple_comparison setting (raw under legacy_psth) -- 'raw' here
        % just tells csp_compare_psth_pls to read null.p_value_raw rather
        % than re-deriving an fwer-corrected field this table doesn't have.
        plsResults.null = struct('computed', true, 'p_value', plsP, 'p_value_raw', plsP);

        comparisons{d} = csp_compare_psth_pls(plsResults, psthResults, 'pls_correction', 'raw');
    end

    comparisons = comparisons(~cellfun(@isempty, comparisons));
end

%% CSP_PLS_PEAK_TABLE_TO_RECORDS Reduce canonical PLS2 peak rows to one row per neuron, for reference-table augmentation.
%
%   records = csp_pls_peak_table_to_records(peakTable)
%
% PEAKTABLE is a csp_pls_long_table() row set restricted to one canonical
% PLS2 peak row per (dataset, cluster, behaviour). Groups by
% (dataset_id, cluster_id) into the per-neuron record shape
% csp_augment_reference_table expects: one row per neuron, with 1xB arrays
% across that neuron's behaviours.
%
% Author: Antoine Valera

function records = csp_pls_peak_table_to_records(peakTable)
    arguments
        peakTable table
    end

    scoreCol = 'pls2_full_ev';
    thresholdCol = 'pls2_ev_threshold';
    pCol = 'pls2_p_value';
    scoreScale = 100;

    %% one row per (dataset, cluster)
    keys = unique(peakTable(:, {'dataset_id', 'cluster_id'}), 'rows', 'stable');
    n = height(keys);

    mouse_id = cell(n, 1); recording_id = cell(n, 1); condition = cell(n, 1);
    cluster_id = zeros(n, 1);
    behavior_labels = cell(n, 1); score_by_behavior = cell(n, 1);
    lag_ms_by_behavior = cell(n, 1); threshold_by_behavior = cell(n, 1);
    p_by_behavior = cell(n, 1); sig_by_behavior = cell(n, 1);

    %% flatten each neuron's matched rows into its behaviour arrays
    for k = 1:n
        q = peakTable(strcmp(peakTable.dataset_id, keys.dataset_id{k}) & ...
            peakTable.cluster_id == keys.cluster_id(k), :);
        mouse_id{k} = char(q.mouse_id{1});
        recording_id{k} = char(q.recording_id{1});
        condition{k} = char(q.condition{1});
        cluster_id(k) = keys.cluster_id(k);
        behavior_labels{k} = q.behaviour(:)';
        score_by_behavior{k} = scoreScale * q.(scoreCol)(:)';
        lag_ms_by_behavior{k} = q.lag_ms(:)';
        threshold_by_behavior{k} = 100 * q.(thresholdCol)(:)';
        p_by_behavior{k} = q.(pCol)(:)';
        sig_by_behavior{k} = q.(pCol)(:)' < 0.05;
    end

    records = table(mouse_id, recording_id, condition, cluster_id, behavior_labels, ...
        score_by_behavior, lag_ms_by_behavior, threshold_by_behavior, p_by_behavior, sig_by_behavior);
end

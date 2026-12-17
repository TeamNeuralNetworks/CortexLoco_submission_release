%% CSP_TEST_LEGACY_CROP Regression tests for optional cleanup-style edge cropping.
%
%   report = csp_test_legacy_crop()
%
% Synthetic only. Verifies that the optional segment-edge crop trims the rows
% and events used by the current analyses without changing the dataset schema.
%
% Author: Charlotte Bichara

function report = csp_test_legacy_crop()
    checks = {
        'segment interior mask keeps full segments at 0 ms', @local_mask_default
        'segment interior mask trims 400 ms at each edge', @local_mask_crop
        'PLS design keeps full segments by default', @local_pls_default
        'PLS design trims rows with cleanup-style crop', @local_pls_crop
        'PSTH crop logic removes edge events before support checks', @local_psth_crop
        'PSTH cropped surrogates preserve eligible event counts', @local_psth_surrogate_crop
        };

    passed = false(size(checks, 1), 1);
    message = repmat({''}, size(checks, 1), 1);
    for i = 1:size(checks, 1)
        try
            passed(i) = checks{i, 2}();
        catch err
            message{i} = err.message;
        end
    end

    report = table(checks(:, 1), passed, message, ...
        'VariableNames', {'check', 'passed', 'message'});
    fprintf('\n=== csp_test_legacy_crop ===\n');
    disp(report);
    if ~all(passed)
        error('csp_test_legacy_crop:failed', ...
            '%d/%d legacy crop checks failed.', nnz(~passed), numel(passed));
    end
end

%% LOCAL_MASK_DEFAULT No crop keeps every row inside a segment.
function passed = local_mask_default()
    segmentId = local_segment_id();
    passed = isequal(find(csp_segment_interior_mask(segmentId, 0))', [1:10, 13:22]);
end

%% LOCAL_MASK_CROP A 400 ms crop trims the requested margin from each segment edge.
function passed = local_mask_crop()
    segmentId = local_segment_id();
    passed = isequal(find(csp_segment_interior_mask(segmentId, 4))', [5, 6, 17, 18]);
end

%% LOCAL_PLS_DEFAULT The PLS design keeps every row when segment_edge_crop_ms is 0.
function passed = local_pls_default()
    ds = local_dataset();
    params = local_pls_params(0);
    design = csp_pls_design(ds, params);
    passed = isequal(design.analysis_rows', [1:10, 13:22]) && ...
        design.segment_edge_crop_samples == 0 && design.n_cropped_target_rows == 0;
end

%% LOCAL_PLS_CROP The PLS design trims rows with a cleanup-style edge crop.
function passed = local_pls_crop()
    ds = local_dataset();
    params = local_pls_params(400);
    design = csp_pls_design(ds, params);
    passed = isequal(design.analysis_rows', [5, 6, 17, 18]) && ...
        design.segment_edge_crop_samples == 4 && design.n_cropped_target_rows == 16;
end

%% LOCAL_PSTH_CROP Cropping removes edge events before the neural-support check runs.
function passed = local_psth_crop()
    ds = local_dataset();
    eventRows = find(ds.event_matrix(:, 1) > 0);
    total = numel(eventRows);
    cropKeep = csp_segment_interior_mask(ds.segment_id, 4);
    eventRows = eventRows(cropKeep(eventRows));
    cropped = total - numel(eventRows);
    keep = csp_event_window_mask(eventRows, ds.ephys_segment_id, 1, 1);
    excluded = numel(eventRows) - nnz(keep);
    passed = isequal(eventRows(keep)', [5, 6, 17, 18]) && ...
        cropped == 6 && excluded == 0;
end

%% LOCAL_PLS_PARAMS PLS params reduced to the minimum needed to exercise the crop path.
function params = local_pls_params(cropMs)
    params = csp_params_pls( ...
        'behaviour_spec', {'R swing'}, ...
        'smooth_behaviour', false, ...
        'lag_range_ms', [0, 0], ...
        'kernel_length', 1, ...
        'min_spikes', 0, ...
        'segment_edge_crop_ms', cropMs);
end

%% LOCAL_DATASET A minimal synthetic Dataset: two segments split by a 2-row context gap.
function ds = local_dataset()
    segmentId = local_segment_id();
    nRows = numel(segmentId);
    eventRows = [1, 4, 5, 6, 10, 13, 16, 17, 18, 22];
    eventMatrix = zeros(nRows, 1);
    eventMatrix(eventRows) = 1;

    ds = struct();
    ds.dataset_id = 'synthetic';
    ds.recording_id = 'synthetic';
    ds.condition = 'test';
    ds.mouse_id = 'm';
    ds.session_id = 's';
    ds.time = (0:nRows-1)' / 10;
    ds.sr = 10;
    ds.signal_names = {};
    ds.signal_matrix = zeros(nRows, 0);
    ds.event_names = {'R swing'};
    ds.event_matrix = eventMatrix;
    ds.cluster_ids = 1;
    ds.spike_counts = 0;
    ds.spiketimes = {[]};
    ds.segment_id = segmentId;
    ds.ephys_segment_id = segmentId;
    ds.trial_id = [ones(10, 1); zeros(2, 1); 2 * ones(10, 1)];
end

%% LOCAL_SEGMENT_ID Two 10-row segments separated by a 2-row zero (context) gap.
function segmentId = local_segment_id()
    segmentId = [ones(10, 1); zeros(2, 1); 2 * ones(10, 1)];
end

%% LOCAL_PSTH_SURROGATE_CROP A cropped surrogate keeps only interior-segment event centres.
function passed = local_psth_surrogate_crop()
    ds = local_dataset();
    ds.sr = 10;
    ds.ephys_segment_id = ds.segment_id;
    stream = RandStream('twister', 'Seed', 17);
    [times, ~] = csp_psth_surrogate_events(ds, 1, [-0.1 0 0.1], stream, 1, 4);
    rows = find(ismember(ds.time, times{1}));
    interior = csp_segment_interior_mask(ds.segment_id, 4);
    passed = numel(rows) == 4 && all(interior(rows));
end

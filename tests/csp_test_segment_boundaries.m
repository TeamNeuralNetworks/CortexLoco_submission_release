%% CSP_TEST_SEGMENT_BOUNDARIES Verify edge isolation on synthetic and real data.
%
%   report = csp_test_segment_boundaries()
%   report = csp_test_segment_boundaries('m0023_s01_runway')
%
% The real-data checks use fixed three-component PLS to keep this test focused
% on segment boundaries rather than component-selection policy. Nothing is
% saved.
%
% Author: Charlotte Bichara

function report = csp_test_segment_boundaries(datasetId)
    arguments
        datasetId (1,:) char = 'm0023_s01_runway'
    end

    %% synthetic checks: no dataset needed
    checks = {};
    checks{end+1} = local_check('synthetic filter resets at segment edge', ...
        local_synthetic_filter());
    checks{end+1} = local_check('synthetic shifts never cross segments', ...
        local_synthetic_shift());
    checks{end+1} = local_check('synthetic shifts require segment ids', ...
        local_shift_requires_segments());
    checks{end+1} = local_check('angle selectors require exact triplets', ...
        local_angle_requires_exact_triplets());
    checks{end+1} = local_check('synthetic support mask includes full history', ...
        local_synthetic_support());
    checks{end+1} = local_check('synthetic ephys context recovers edge targets', ...
        local_synthetic_ephys_support());
    checks{end+1} = local_check('synthetic event windows stay in one segment', ...
        local_synthetic_events());
    checks{end+1} = local_check('left events do not persist into next segment', ...
        local_synthetic_left_event_reset());

    %% real-data checks: the Dataset's own boundary bookkeeping
    ds = csp_load_dataset(datasetId);
    checks{end+1} = local_check('Dataset uses boundary schema', ...
        strcmp(ds.schema, 'csp.dataset/3'));
    checks{end+1} = local_check('segment rows are exact and non-overlapping', ...
        local_dataset_rows(ds));
    checks{end+1} = local_check('ephys support surrounds every behaviour segment', ...
        local_ephys_rows(ds));
    checks{end+1} = local_check('ephys timestamps round-trip to source clock', ...
        local_ephys_timestamp_roundtrip(ds));
    checks{end+1} = local_check('events belong to valid segments', ...
        all(ds.segment_id(any(ds.event_matrix > 0, 2)) > 0));

    %% PLS design and fold assignment
    params = csp_params_pls('n_components', -3, 'n_shuffle', 0);
    design = csp_pls_design(ds, params);
    [foldIndex, cvInfo] = csp_pls_cv(design, params);
    checks{end+1} = local_check('PLS rows have complete segment support', ...
        local_design_support(design));
    checks{end+1} = local_check('PLS defaults to one-median-step blocks', ...
        strcmp(cvInfo.unit, 'median_step') && ...
        cvInfo.block_samples == round(cvInfo.step_samples) && ...
        numel(unique(foldIndex)) == params.n_folds);
    stepParams = csp_params_pls('cv_unit', 'step', ...
        'n_components', -3, 'n_shuffle', 0);
    stepDesign = csp_pls_design(ds, stepParams);
    [~, stepCvInfo] = csp_pls_cv(stepDesign, stepParams);
    checks{end+1} = local_check('variable step CV keeps complete detected steps', ...
        strcmp(stepCvInfo.unit, 'step') && ...
        all(stepDesign.step_id(stepDesign.analysis_rows) > 0));

    %% PSTH edge accounting
    psth = csp_run_psth(datasetId, 'params', ...
        csp_params_psth('n_shuffle', 0), 'save', false);
    checks{end+1} = local_check('PSTH edge accounting is exact', ...
        all(psth.n_events + psth.n_events_excluded_edge == psth.n_events_total) && ...
        all(psth.n_events_excluded_edge == 0));
    checks{end+1} = local_check('PSTH 20-bin eligibility controls reported latency', ...
        isequal(psth.eligible, ...
            psth.aligned_occupied_bins >= psth.min_aligned_spike_count) && ...
        all(isnan(psth.peak_lag_ms(~psth.eligible))) && ...
        ~any(psth.significant(~psth.eligible)));

    %% PLS boundary accounting, and the visual diagnostic's own bookkeeping
    pls = csp_run_pls(datasetId, 'params', params, 'save', false);
    checks{end+1} = local_check('PLS boundary accounting matches design', ...
        pls.boundaries.n_analysis_rows == numel(design.analysis_rows));

    [fig, diagnostic] = csp_plot_boundary_diagnostic(datasetId, ...
        'segments', 1:min(2, numel(ds.segment_map)), 'visible', false, ...
        'pls_params', params);
    checks{end+1} = local_check('visual diagnostic accounting matches masks', ...
        sum(diagnostic.segments.pls_retained) == nnz(diagnostic.pls_keep) && ...
        sum(diagnostic.events.retained) == ...
            nnz(ds.event_matrix(diagnostic.psth_safe_centres, :) > 0));
    close(fig);

    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_segment_boundaries: %s ===\n', datasetId);
    disp(report);
    fprintf(['PLS retained %d/%d behaviour rows (%d neural-context rows); ' ...
        'PSTH retained %s of %s events.\n'], ...
        numel(design.analysis_rows), nnz(ds.segment_id > 0), ...
        nnz(ds.ephys_segment_id > 0 & ds.segment_id == 0), ...
        mat2str(psth.n_events), mat2str(psth.n_events_total));

    if any(~report.passed)
        error('csp_test_segment_boundaries:failed', ...
            '%d boundary check(s) failed.', sum(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_SYNTHETIC_FILTER A segment filter resets its state at the segment boundary.
function passed = local_synthetic_filter()
    segmentId = [ones(4,1); 2*ones(4,1)];
    data = [0; 0; 0; 1; zeros(4,1)];
    out = csp_segment_filter(data, [0.5; 0.5], segmentId);
    passed = out(4) == 0.5 && out(5) == 0;
end

%% LOCAL_SYNTHETIC_SHIFT A shift never pulls a value from a neighbouring segment.
function passed = local_synthetic_shift()
    segmentId = [ones(4,1); 2*ones(4,1)];
    out = csp_shift_matrix((1:8)', -1, segmentId);
    passed = isnan(out(1)) && isnan(out(5)) && out(6) == 5;
end

%% LOCAL_SHIFT_REQUIRES_SEGMENTS csp_shift_matrix errors without a segment id argument.
function passed = local_shift_requires_segments()
    try
        csp_shift_matrix((1:8)', -1);
        passed = false;
    catch err
        passed = strcmp(err.identifier, 'MATLAB:minrhs') || ...
            contains(err.message, 'Not enough input arguments') || ...
            contains(err.message, 'segmentId');
    end
end

%% LOCAL_ANGLE_REQUIRES_EXACT_TRIPLETS [angle] errors when a required marker triplet is missing.
function passed = local_angle_requires_exact_triplets()
    signalNames = { ...
        'left_knee_x_norm', 'left_knee_y_norm', 'left_knee_z_norm', ...
        'left_hip_x_norm',  'left_hip_y_norm',  'left_hip_z_norm',  ...
        'back1_x', 'back1_y', 'back1_z', ...
        'back2_x', 'back2_y', 'back2_z'};
    signalMatrix = zeros(5, numel(signalNames));
    eventNames = {'R swing'};
    eventMatrix = zeros(5, 1);

    try
        csp_resolve_behaviour_spec( ...
            signalNames, signalMatrix, eventNames, eventMatrix, ...
            'left_hip_*_norm[angle]', 100);
        passed = false;
    catch err
        passed = strcmp(err.identifier, 'csp_resolve_behaviour_spec:missingAngleMarker');
    end
end

%% LOCAL_SYNTHETIC_SUPPORT csp_segment_support_mask keeps only rows with full kernel-plus-lag history.
function passed = local_synthetic_support()
    segmentId = [ones(8,1); zeros(2,1); 2*ones(8,1)];
    keep = csp_segment_support_mask(segmentId, -2:2, 2);
    passed = isequal(find(keep)', [4 5 6 14 15 16]);
end

%% LOCAL_SYNTHETIC_EVENTS csp_event_window_mask keeps only events whose window stays in one segment.
function passed = local_synthetic_events()
    segmentId = [ones(8,1); zeros(2,1); 2*ones(8,1)];
    keep = csp_event_window_mask([2; 4; 7; 12; 17], segmentId, 2, 1);
    passed = isequal(keep, [false; true; true; false; true]);
end

%% LOCAL_SYNTHETIC_LEFT_EVENT_RESET A left transition in one segment does not leak into the next.
% A left transition in one segment must not appear in a later segment whose
% detector reports no usable left steps.
function passed = local_synthetic_left_event_reset()
    first = csp_segment_event_onsets(local_event_segment(true));
    second = csp_segment_event_onsets(local_event_segment(false));
    passed = ~isempty(first{3}) && ~isempty(first{4}) && ...
        isempty(second{3}) && isempty(second{4});
end

%% LOCAL_EVENT_SEGMENT A minimal synthetic csp_segment_behaviour-shaped struct.
function segment = local_event_segment(hasLeft)
    segment = struct( ...
        'time_mocap', (0:5)' / 200, ...
        'idx_swing', {{3:5}}, ...
        'idx_stance', {{5:6}}, ...
        'idx_swing_L', {{4:6}}, ...
        'idx_stance_L', {{6}}, ...
        'has_L', hasLeft, ...
        'detected_pause_frames', zeros(0, 2));
end

%% LOCAL_SYNTHETIC_EPHYS_SUPPORT csp_predictor_support_mask recovers rows whose full lag history is covered.
function passed = local_synthetic_ephys_support()
    target = [zeros(3,1); ones(4,1); zeros(3,1)];
    ephys = ones(10,1);
    keep = csp_predictor_support_mask(target, ephys, -2:2, 2);
    passed = isequal(find(keep)', 4:7);
end

%% LOCAL_DATASET_ROWS Every segment's declared row range is exact and the segments tile without gaps.
function passed = local_dataset_rows(ds)
    occupied = [];
    for s = 1:numel(ds.segment_map)
        rows = (ds.segment_map(s).row_start:ds.segment_map(s).row_stop)';
        occupied = [occupied; rows]; %#ok<AGROW>
        if any(ds.segment_id(rows) ~= s) || ...
                any(ds.trial_id(rows) ~= ds.segment_map(s).trial)
            passed = false;
            return
        end
    end
    passed = isequal(sort(occupied), find(ds.segment_id > 0));
end

%% LOCAL_EPHYS_ROWS Every segment's ephys support strictly surrounds its behaviour core.
function passed = local_ephys_rows(ds)
    for s = 1:numel(ds.segment_map)
        map = ds.segment_map(s);
        support = (map.ephys_row_start:map.ephys_row_stop)';
        core = (map.row_start:map.row_stop)';
        if any(ds.ephys_segment_id(support) ~= s) || ...
                any(ds.segment_id(core) ~= s) || ...
                map.ephys_row_start >= map.row_start || ...
                map.ephys_row_stop <= map.row_stop || ...
                any(isfinite(ds.signal_matrix(setdiff(support, core), :)), 'all')
            passed = false;
            return
        end
    end
    passed = true;
end

%% LOCAL_EPHYS_TIMESTAMP_ROUNDTRIP Aligned spike times map back exactly to the source ephys clock.
function passed = local_ephys_timestamp_roundtrip(ds)
    ks = csp_read_sorted_spikes(ds.recording_id, ds.cluster_selection);
    tolerance = 1 / ks.sample_rate;
    passed = true;

    for c = 1:numel(ds.cluster_ids)
        source = ks.spike_times(ks.spike_clusters == ds.cluster_ids(c));
        aligned = ds.spiketimes{c};
        for s = 1:numel(ds.segment_map)
            map = ds.segment_map(s);
            expected = source(source >= map.ephys_window(1) & ...
                source < map.ephys_window(2));
            local = aligned(aligned >= map.ephys_offset & ...
                aligned < map.ephys_offset + map.ephys_duration);
            recovered = local - map.ephys_offset + map.ephys_window(1);
            if numel(expected) ~= numel(recovered) || ...
                    any(abs(expected(:) - recovered(:)) > tolerance)
                passed = false;
                return
            end
        end
    end
end

%% LOCAL_DESIGN_SUPPORT Every analysis row has complete kernel-plus-lag history at every requested lag.
function passed = local_design_support(design)
    history = numel(design.kernel) - 1;
    for row = design.analysis_rows(:)'
        segment = design.segment_id(row);
        for lag = design.lags_samples
            source = row + lag;
            if source-history < 1 || source > numel(design.segment_id) || ...
                    any(design.ephys_segment_id(source-history:source) ~= segment)
                passed = false;
                return
            end
        end
    end
    passed = true;
end

%% LOCAL_TRIALS_ARE_GROUPED Every source trial's rows land wholly in one outer fold.
%% LOCAL_CHECK One row of the check report: name and boolean pass/fail.
function row = local_check(name, passed)
    row = struct('check', name, 'passed', logical(passed));
end

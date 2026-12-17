%% CSP_TEST_STATISTICAL_NULLS Regression and synthetic null-calibration tests.
%
%   report = csp_test_statistical_nulls()
%   report = csp_test_statistical_nulls('n_repetitions', 100, 'n_shuffle', 199)
%
% The calibration simulations contain no neural-behaviour or spike-event
% coupling. Their empirical false-positive rates therefore test whether each
% production surrogate is approximately level-alpha under an explicit,
% stationary synthetic null. Passing does not prove validity for every real
% nonstationary process; it detects anti-conservative implementations and makes
% the assumed null model executable and auditable.
%
% Author: Charlotte Bichara, Antoine Valera

function report = csp_test_statistical_nulls(varargin)
    opts = local_parse(varargin{:});
    checks = {};

    %% deterministic unit checks
    % csp_explained_variance is pairwise-NaN-robust (needed for PLS2's per-lag
    % attribution, which can leave partial NaNs): it drops unpaired rows and
    % only returns NaN once fewer than two finite pairs remain, not on any
    % missing prediction. Both edges of that contract get their own check.
    checks{end+1} = local_check('EV is NaN with fewer than two finite pairs', ...
        isnan(csp_explained_variance([1; 2; 3; 4], [1; NaN; NaN; NaN])));
    checks{end+1} = local_check('EV survives partial missingness once two pairs remain', ...
        isfinite(csp_explained_variance([1; 2; 3; 4], [1; 2; NaN; NaN])));
    checks{end+1} = local_check('EV excludes paired missing observations', ...
        abs(csp_explained_variance([1; 2; NaN; 4], [1; 2.5; 9; 3.5]) - ...
            csp_explained_variance([1; 2; 4], [1; 2.5; 3.5])) < eps);
    checks{end+1} = local_check('group shifts preserve ownership and channels', ...
        local_shift_structure());
    checks{end+1} = local_check('PSTH surrogates preserve event trains', ...
        local_psth_event_structure());
    checks{end+1} = local_check('PLS null keeps continuous-target missingness fixed', ...
        local_pls_missing_target_structure());

    %% calibration simulations: empirical false-positive rate under a true null
    [plsRate, plsLagRate] = local_calibrate_pls(opts);
    psthRate = local_calibrate_psth(opts);
    checks{end+1} = local_check(sprintf('PLS null FPR %.3f <= %.3f', ...
        plsRate, opts.max_false_positive_rate), ...
        plsRate <= opts.max_false_positive_rate);
    checks{end+1} = local_check(sprintf('PLS per-lag null FPR %.3f <= %.3f', ...
        plsLagRate, opts.max_false_positive_rate), ...
        plsLagRate <= opts.max_false_positive_rate);
    checks{end+1} = local_check(sprintf('PSTH null FPR %.3f <= %.3f', ...
        psthRate, opts.max_false_positive_rate), ...
        psthRate <= opts.max_false_positive_rate);
    checks{end+1} = local_check('PSTH null detects synthetic event locking', ...
        local_psth_detects_locking(opts));

    report = struct2table(vertcat(checks{:}));
    report.pls_false_positive_rate(:) = plsRate;
    report.pls_lag_false_positive_rate(:) = plsLagRate;
    report.psth_false_positive_rate(:) = psthRate;
    fprintf('\n=== csp_test_statistical_nulls ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_statistical_nulls:failed', ...
            '%d statistical null check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_PARSE Name/value options: repetitions, shuffle count, alpha, FPR ceiling, seed.
function opts = local_parse(varargin)
    opts = struct('n_repetitions', 40, 'n_shuffle', 99, 'alpha', 0.05, ...
        'max_false_positive_rate', 0.15, 'rng_seed', 4107);
    opts = csp_parse_options(opts, 'csp_test_statistical_nulls', varargin);
end

%% LOCAL_SHIFT_STRUCTURE A group circular shift preserves each group's own values and channel offset.
function passed = local_shift_structure()
    data = [(1:12)', (101:112)'];
    groups = [ones(6, 1); 2 * ones(6, 1)];
    stream = RandStream('twister', 'Seed', 7);
    [shifted, offsets] = csp_group_circular_shift(data, groups, stream, 2);
    passed = size(offsets, 1) == 2;
    for g = 1:2
        rows = groups == g;
        passed = passed && isequal(sortrows(data(rows, :)), sortrows(shifted(rows, :))) && ...
            all(shifted(rows, 2) - shifted(rows, 1) == 100);
    end
end

%% LOCAL_PSTH_EVENT_STRUCTURE Circularly shifting event trains preserves each segment's circular inter-event gaps.
function passed = local_psth_event_structure()
    [ds, columns, edges] = local_synthetic_psth_dataset(3, 200, 50);
    before = local_circular_gaps(ds.event_matrix, ds.segment_id, columns);
    stream = RandStream('twister', 'Seed', 11);
    [eventTimes, offsets] = csp_psth_surrogate_events(ds, columns, edges, stream, 30);

    afterMatrix = zeros(size(ds.event_matrix));
    for e = 1:numel(columns)
        [~, rows] = ismember(eventTimes{e}, ds.time);
        afterMatrix(rows, columns(e)) = 1;
    end
    after = local_circular_gaps(afterMatrix, ds.segment_id, columns);
    passed = isequal(before, after) && size(offsets, 1) == 3;
end

%% LOCAL_PLS_MISSING_TARGET_STRUCTURE Continuous-target NaNs stay outside fixed analysis rows.
function passed = local_pls_missing_target_structure()
    stream = RandStream('twister', 'Seed', 23);
    nSegments = 4;
    nPerSegment = 80;
    segmentId = repelem((1:nSegments)', nPerSegment);
    X = local_group_ar1(stream, segmentId, 0.7);
    Y = [local_group_ar1(stream, segmentId, 0.8), ...
         local_group_ar1(stream, segmentId, 0.6)];
    for s = 1:nSegments
        first = (s - 1) * nPerSegment + 1;
        Y(first + (20:22), 2) = NaN;
    end
    lagsSamples = -2:2;
    % PLS2 fits every lag jointly (csp_pls2_analysis), so one analysis row
    % must be finite across every shifted lag column at once, not just in Y:
    % csp_shift_matrix pads a segment's edge rows to NaN for whichever lags
    % would otherwise reach outside it, regardless of Y's own missingness.
    % Real designs get this margin from csp_pls_design.m's segment-edge crop;
    % this hand-built design has to apply the same margin itself or the
    % joint fit sees NaN predictors that have nothing to do with the
    % deliberately-missing Y rows this check is actually about.
    edgeMargin = max(abs(lagsSamples));
    isInterior = false(numel(segmentId), 1);
    for s = 1:nSegments
        first = (s - 1) * nPerSegment + 1;
        last = s * nPerSegment;
        isInterior((first + edgeMargin):(last - edgeMargin)) = true;
    end
    analysisRows = find(all(isfinite(Y), 2) & isInterior);
    foldIndex = csp_group_cv(segmentId(analysisRows), nSegments);
    design = struct('X', X, 'Y', Y, 'Y_raw', Y, ...
        'segment_id', segmentId, 'ephys_segment_id', segmentId, ...
        'analysis_rows', analysisRows, ...
        'lags_samples', lagsSamples, 'lags_ms', lagsSamples * 10, ...
        'sr', 100, 'kernel', 1, ...
        'n_analysis_timepoints', numel(analysisRows));
    params = csp_params_pls('n_shuffle', 4, 'null_min_shift_ms', 50, ...
        'rng_seed', 29, 'smooth_behaviour', false, ...
        'multiple_comparison', 'max_stat_fwer', 'n_components', -1);
    observed = csp_pls2_analysis(design, foldIndex, params);
    nullStats = csp_pls2_null(design, foldIndex, observed, params);
    passed = nullStats.computed && all(isfinite(nullStats.p_value), 'all');
end

%% LOCAL_CIRCULAR_GAPS Per-segment, per-channel circular inter-event gap sequence.
function gaps = local_circular_gaps(events, segmentId, columns)
    gaps = cell(max(segmentId), numel(columns));
    for s = 1:max(segmentId)
        rows = find(segmentId == s);
        n = numel(rows);
        for e = 1:numel(columns)
            positions = find(events(rows, columns(e)) > 0);
            if isempty(positions)
                gaps{s, e} = [];
            else
                gaps{s, e} = sort(diff([positions; positions(1) + n]))';
            end
        end
    end
end

%% LOCAL_CALIBRATE_PLS Empirical false-positive rate of the PLS null (full-model and per-lag) under independent AR(1) noise.
function [rate, lagRate] = local_calibrate_pls(opts)
    stream = RandStream('twister', 'Seed', opts.rng_seed);
    nSegments = 5;
    nPerSegment = 300;
    segmentId = repelem((1:nSegments)', nPerSegment);
    foldIndex = csp_group_cv(segmentId, nSegments);
    falsePositive = false(opts.n_repetitions, 1);
    % nullStats.lag.p_value_at_peak is read at each neuron's own best_lag_idx,
    % so this is exactly the same "is there a genuine winner among this
    % neuron's lags" question a real run would ask -- under a true null,
    % it should clear alpha no more often than alpha itself.
    lagFalsePositive = false(opts.n_repetitions, 1);

    for rep = 1:opts.n_repetitions
        X = local_group_ar1(stream, segmentId, 0.85);
        Y = [local_group_ar1(stream, segmentId, 0.85), ...
             local_group_ar1(stream, segmentId, 0.80)];
        design = struct('X', X, 'Y', Y, 'Y_raw', Y, ...
            'segment_id', segmentId, 'ephys_segment_id', segmentId, ...
            'analysis_rows', (1:numel(segmentId))', ...
            'lags_samples', -40:20:40, 'lags_ms', (-40:20:40) * 10, ...
            'sr', 100, 'kernel', 1, ...
            'n_analysis_timepoints', numel(segmentId));
        params = csp_params_pls('n_shuffle', opts.n_shuffle, ...
            'null_min_shift_ms', 650, 'rng_seed', opts.rng_seed + rep, ...
            'smooth_behaviour', false, 'null_alpha', opts.alpha, ...
            'multiple_comparison', 'max_stat_fwer', 'n_components', -1);
        observed = csp_pls2_analysis(design, foldIndex, params);
        nullStats = csp_pls2_null(design, foldIndex, observed, params);
        lagFalsePositive(rep) = any(nullStats.lag.p_value_at_peak(:) < opts.alpha);
        falsePositive(rep) = any(nullStats.p_value(:) < opts.alpha);
    end
    rate = mean(falsePositive);
    lagRate = mean(lagFalsePositive);
end

%% LOCAL_PSTH_DETECTS_LOCKING The PSTH null correctly flags a deliberately event-locked spike train.
function passed = local_psth_detects_locking(opts)
    [ds, columns, edges, timeMs] = local_synthetic_psth_dataset(6, 400, 50);
    params = csp_params_psth('n_shuffle', opts.n_shuffle, ...
        'null_min_shift_ms', 500, 'rng_seed', opts.rng_seed + 20000);
    observedTimes = {ds.time(ds.event_matrix(:, columns) > 0)};
    % One precisely timed spike after every onset plus weak stationary background.
    stream = RandStream('twister', 'Seed', opts.rng_seed + 20001);
    locked = observedTimes{1} + 0.05;
    background = ds.time(rand(stream, numel(ds.time), 1) < 0.01);
    spiketimes = {sort([locked; background])};
    observedRate = csp_psth_profile(spiketimes, observedTimes, edges, params);
    surrogateRates = nan(1, 1, numel(timeMs), opts.n_shuffle);
    nullStream = RandStream('twister', 'Seed', opts.rng_seed + 20002);
    for s = 1:opts.n_shuffle
        surrogateTimes = csp_psth_surrogate_events( ...
            ds, columns, edges, nullStream, 50);
        surrogateRates(:, :, :, s) = csp_psth_profile( ...
            spiketimes, surrogateTimes, edges, params);
    end
    [~, inference] = csp_psth_null_from_rates( ...
        observedRate, surrogateRates, opts.alpha);
    passed = inference.p_value_fwer < opts.alpha;
end

%% LOCAL_GROUP_AR1 An AR(1) process generated independently within each group.
function values = local_group_ar1(stream, groupId, rho)
    values = zeros(size(groupId));
    for g = unique(groupId(:))'
        rows = find(groupId == g);
        innovations = randn(stream, numel(rows), 1);
        for k = 2:numel(rows)
            innovations(k) = rho * innovations(k-1) + ...
                sqrt(1 - rho^2) * innovations(k);
        end
        values(rows) = innovations;
    end
end

%% LOCAL_CALIBRATE_PSTH Empirical false-positive rate of the PSTH null under a stationary Bernoulli spike train.
function rate = local_calibrate_psth(opts)
    stream = RandStream('twister', 'Seed', opts.rng_seed + 10000);
    [ds, columns, edges, timeMs] = local_synthetic_psth_dataset(6, 400, 50);
    params = csp_params_psth('n_shuffle', opts.n_shuffle, ...
        'null_min_shift_ms', 500, 'rng_seed', opts.rng_seed);
    observedTimes = {ds.time(ds.event_matrix(:, columns) > 0)};
    falsePositive = false(opts.n_repetitions, 1);

    for rep = 1:opts.n_repetitions
        spikes = ds.time(rand(stream, numel(ds.time), 1) < 0.15);
        spiketimes = {spikes};
        observedRate = csp_psth_profile( ...
            spiketimes, observedTimes, edges, params);
        surrogateRates = nan(1, 1, numel(timeMs), opts.n_shuffle);
        nullStream = RandStream('twister', 'Seed', opts.rng_seed + rep);
        for s = 1:opts.n_shuffle
            surrogateTimes = csp_psth_surrogate_events( ...
                ds, columns, edges, nullStream, 50);
            surrogateRates(:, :, :, s) = csp_psth_profile( ...
                spiketimes, surrogateTimes, edges, params);
        end
        [~, inference] = csp_psth_null_from_rates( ...
            observedRate, surrogateRates, opts.alpha);
        falsePositive(rep) = inference.p_value_fwer < opts.alpha;
    end
    rate = mean(falsePositive);
end

%% LOCAL_SYNTHETIC_PSTH_DATASET A minimal synthetic Dataset-shaped struct with regularly spaced events.
function [ds, columns, edges, timeMs] = ...
        local_synthetic_psth_dataset(nSegments, nCore, nContext)
    sr = 100;
    nBlock = nCore + 2 * nContext;
    nRows = nSegments * nBlock;
    segmentId = zeros(nRows, 1);
    ephysSegmentId = zeros(nRows, 1);
    eventMatrix = zeros(nRows, 1);
    for s = 1:nSegments
        block = (s-1) * nBlock + (1:nBlock);
        core = block(nContext + (1:nCore));
        segmentId(core) = s;
        ephysSegmentId(block) = s;
        eventMatrix(core(30:60:nCore-30), 1) = 1;
    end
    ds = struct('time', (0:nRows-1)' / sr, 'sr', sr, ...
        'segment_id', segmentId, 'ephys_segment_id', ephysSegmentId, ...
        'event_matrix', eventMatrix);
    columns = 1;
    edges = -0.5:0.01:0.5;
    timeMs = (edges(1:end-1) + diff(edges) / 2) * 1000;
end

%% LOCAL_CHECK One row of the check report: name and boolean pass/fail.
function check = local_check(name, passed)
    check = struct('check', string(name), 'passed', logical(passed));
end

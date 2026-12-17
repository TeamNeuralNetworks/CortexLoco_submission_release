%% CSP_TEST_PSTH_JOINT_NULL Calibration checks for the experimental joint amplitude+width PSTH null.
%
%   report = csp_test_psth_joint_null()
%   report = csp_test_psth_joint_null('n_repetitions', 100, 'n_shuffle', 199)
%
% Same spirit as csp_test_statistical_nulls.m's PSTH calibration checks, but
% exercising csp_psth_event_locked_null.m's params.null_width_gate_bins path
% directly against a synthetic ALIGNED matrix (occurrences x time bins),
% rather than the modern csp_psth_profile/csp_psth_null_from_rates path those
% checks cover -- the joint null lives entirely in the legacy_cleanup_v2
% branch (csp_run_psth_cleanup_v2_compat.m), a different code path.
%
% The false-positive-rate simulation contains no event locking at all
% (stationary Bernoulli spike draws, independent of alignment). Its empirical
% false-positive rate tests whether the joint null is approximately
% level-alpha under an explicit, stationary synthetic null -- it does not
% prove validity for every real nonstationary process, but it does catch an
% anti-conservative implementation.
%
% Author: Charlotte Bichara

function report = csp_test_psth_joint_null(varargin)
    opts = local_parse(varargin{:});
    checks = {};

    fpr = local_calibrate_joint_null(opts);
    checks{end+1} = local_check(sprintf('joint null FPR %.3f <= %.3f', fpr, opts.max_false_positive_rate), ...
        fpr <= opts.max_false_positive_rate);
    checks{end+1} = local_check('joint null detects a wide synthetic event-locked bump', ...
        local_joint_null_detects_wide_locking(opts));
    checks{end+1} = local_check('joint null rejects a narrow (sub-width) synthetic bump', ...
        ~local_joint_null_detects_narrow_locking(opts));
    checks{end+1} = local_check('joint p-value agrees with the joint threshold, wide and narrow bumps', ...
        local_joint_p_agrees(opts));

    report = struct2table(vertcat(checks{:}));
    report.joint_null_false_positive_rate(:) = fpr;
    fprintf('\n=== csp_test_psth_joint_null ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_psth_joint_null:failed', ...
            '%d joint-null check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_PARSE Name/value options: repetitions, shuffle count, FPR ceiling, seed.
function opts = local_parse(varargin)
    opts = struct('n_repetitions', 60, 'n_shuffle', 199, ...
        'max_false_positive_rate', 0.15, 'rng_seed', 51107);
    opts = csp_parse_options(opts, 'csp_test_psth_joint_null', varargin);
end

%% LOCAL_CALIBRATE_JOINT_NULL Empirical false-positive rate under a stationary Bernoulli spike train, no event locking.
function rate = local_calibrate_joint_null(opts)
    [timeMs, nBins, nRows] = local_axis();
    params = csp_params_psth_cleanup_v2_compat('n_shuffle', opts.n_shuffle, 'null_width_gate_bins', 2);
    drawStream = RandStream('twister', 'Seed', opts.rng_seed);
    falsePositive = false(opts.n_repetitions, 1);
    for rep = 1:opts.n_repetitions
        aligned = double(rand(drawStream, nRows, nBins) < 0.05);
        nullStream = RandStream('twister', 'Seed', opts.rng_seed + rep);
        [~, ~, ~, ~, ~, ~, ~, jointSig, ~] = csp_psth_event_locked_null(aligned, params, nullStream, timeMs);
        falsePositive(rep) = jointSig;
    end
    rate = mean(falsePositive);
end

%% LOCAL_JOINT_NULL_DETECTS_WIDE_LOCKING A consistent, ~50ms-wide elevated-rate window is correctly flagged significant.
function passed = local_joint_null_detects_wide_locking(opts)
    [timeMs, nBins, nRows] = local_axis();
    params = csp_params_psth_cleanup_v2_compat('n_shuffle', opts.n_shuffle, 'null_width_gate_bins', 2);
    drawStream = RandStream('twister', 'Seed', opts.rng_seed + 30000);
    aligned = double(rand(drawStream, nRows, nBins) < 0.02);
    bumpBins = 36:40; % 5 contiguous 10ms bins = 50ms, comfortably >= the 20ms gate
    aligned(:, bumpBins) = double(rand(drawStream, nRows, numel(bumpBins)) < 0.6);
    nullStream = RandStream('twister', 'Seed', opts.rng_seed + 30001);
    [~, ~, ~, ~, ~, ~, ~, jointSig, ~] = csp_psth_event_locked_null(aligned, params, nullStream, timeMs);
    passed = jointSig;
end

%% LOCAL_JOINT_P_AGREES The reported joint p-value is small for the wide bump, large for the narrow one, and the accepted peak is the wide one.
function passed = local_joint_p_agrees(opts)
    [timeMs, nBins, nRows] = local_axis();
    params = csp_params_psth_cleanup_v2_compat('n_shuffle', opts.n_shuffle, 'null_width_gate_bins', 2);

    %% wide bump: significant, p below alpha, accepted peak inside the bump
    drawStream = RandStream('twister', 'Seed', opts.rng_seed + 30000);
    aligned = double(rand(drawStream, nRows, nBins) < 0.02);
    aligned(:, 36:40) = double(rand(drawStream, nRows, 5) < 0.6);
    [~, z, ~, ~, ~, ~, peakZ, sig, lagMs, p] = csp_psth_event_locked_null(aligned, params, ...
        RandStream('twister', 'Seed', opts.rng_seed + 30001), timeMs);
    wideOk = sig && p < 0.05 && ismember(lagMs, timeMs(36:40)) && ...
        abs(peakZ - abs(z(timeMs == lagMs))) < 1e-12;

    %% narrow artifact: its single bin is the tallest, yet p stays above alpha
    drawStream = RandStream('twister', 'Seed', opts.rng_seed + 40000);
    aligned = double(rand(drawStream, nRows, nBins) < 0.02);
    aligned(:, 38) = double(rand(drawStream, nRows, 1) < 0.9);
    [~, ~, ~, ~, ~, ~, ~, sig, ~, p] = csp_psth_event_locked_null(aligned, params, ...
        RandStream('twister', 'Seed', opts.rng_seed + 40001), timeMs);
    narrowOk = ~sig && p >= 0.05;

    passed = wideOk && narrowOk;
end

%% LOCAL_JOINT_NULL_DETECTS_NARROW_LOCKING A single-bin (10ms) spike-timing artifact must NOT pass the width-gated null.
function passed = local_joint_null_detects_narrow_locking(opts)
    [timeMs, nBins, nRows] = local_axis();
    params = csp_params_psth_cleanup_v2_compat('n_shuffle', opts.n_shuffle, 'null_width_gate_bins', 2);
    drawStream = RandStream('twister', 'Seed', opts.rng_seed + 40000);
    aligned = double(rand(drawStream, nRows, nBins) < 0.02);
    aligned(:, 38) = double(rand(drawStream, nRows, 1) < 0.9); % one precisely-timed 10ms-wide bin only
    nullStream = RandStream('twister', 'Seed', opts.rng_seed + 40001);
    [~, ~, ~, ~, ~, ~, ~, jointSig, ~] = csp_psth_event_locked_null(aligned, params, nullStream, timeMs);
    passed = jointSig;
end

%% LOCAL_AXIS Shared 81-bin, 10ms-wide, -400..400ms axis and a 60-row occurrence count.
function [timeMs, nBins, nRows] = local_axis()
    timeMs = -400:10:400;
    nBins = numel(timeMs);
    nRows = 60;
end

%% LOCAL_CHECK One row of the check report: name and boolean pass/fail.
function check = local_check(name, passed)
    check = struct('check', string(name), 'passed', logical(passed));
end

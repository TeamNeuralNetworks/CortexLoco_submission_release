%% CSP_TEST_PLS_INFERENCE Regression tests for nested tuning and multiplicity.
%
%   report = csp_test_pls_inference()
%
% Uses small deterministic arrays: no source data, cache, or saved result is
% required. A failure throws after printing the complete check table.
%
% Author: Antoine Valera

function report = csp_test_pls_inference()
    checks = {
        'single outer fold retains valid inner folds', @local_nested_single_fold
        'two folds cannot silently tune components',  @local_reject_two_folds
        'max-statistic p-values control the full family', @local_max_stat
        'none correction exposes raw p-values as primary', @local_no_fwer_primary
        'max-statistic family false-positive rate is calibrated', @local_max_stat_calibration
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
    fprintf('\n=== csp_test_pls_inference ===\n');
    disp(report);
    if ~all(passed)
        error('csp_test_pls_inference:failed', ...
            '%d/%d PLS inference checks failed.', nnz(~passed), numel(passed));
    end
end

%% LOCAL_NESTED_SINGLE_FOLD One outer fold's held-out predictions come only from valid inner tuning.
function passed = local_nested_single_fold()
    stream = RandStream('twister', 'Seed', 19);
    nPerFold = 30;
    foldIndex = repelem((1:5)', nPerFold);
    X = randn(stream, numel(foldIndex), 5);
    Y = X * [1.5; -0.8; 0.4; 0; 0] + 0.2 * randn(stream, numel(foldIndex), 1);

    [ev, predicted, nComp, curve] = ...
        csp_pls_fit(X, Y, foldIndex, 5, 'argmax', 3);
    isTest = foldIndex == 3;
    passed = isfinite(ev) && isscalar(nComp) && isfinite(nComp) && ...
        any(isfinite(curve)) && all(isfinite(predicted(isTest))) && ...
        all(isnan(predicted(~isTest)));
end

%% LOCAL_REJECT_TWO_FOLDS Tuning with fewer than 3 folds errors rather than tuning silently.
function passed = local_reject_two_folds()
    X = reshape(1:80, 40, 2);
    Y = X(:, 1) - X(:, 2);
    foldIndex = repelem((1:2)', 20);
    try
        csp_pls_fit(X, Y, foldIndex, 2);
        passed = false;
    catch err
        passed = strcmp(err.identifier, 'csp_pls_fit:tooFewFolds');
    end
end

%% LOCAL_MAX_STAT The FWER-corrected p-value is never smaller than the raw one, on a known case.
function passed = local_max_stat()
    observed = [4, 2];
    nullPeak = zeros(1, 2, 4);
    nullPeak(1, 1, :) = [1, 2, 3, 5];
    nullPeak(1, 2, :) = [0, 1, 2, 3];
    stats = csp_pls_null_statistics(observed, nullPeak, 0.05);

    passed = isequal(size(stats.p_value_fwer), size(observed)) && ...
        all(stats.p_value_fwer >= stats.p_value_raw) && ...
        stats.p_value_raw(2) == 3/5 && stats.p_value_fwer(2) == 4/5 && ...
        stats.family_size == 2 && ...
        isscalar(unique(stats.threshold_fwer));
end

    %% LOCAL_NO_FWER_PRIMARY The no-correction mode should expose raw values via primary fields.
    function passed = local_no_fwer_primary()
        observed = [4, 2];
        nullPeak = zeros(1, 2, 4);
        nullPeak(1, 1, :) = [1, 2, 3, 5];
        nullPeak(1, 2, :) = [0, 1, 2, 3];
        stats = csp_pls_null_statistics(observed, nullPeak, 0.05, 'none');

        passed = strcmp(stats.correction, 'none') && ...
        isequal(stats.p_value, stats.p_value_raw) && ...
        isequal(stats.threshold, stats.threshold_raw) && ...
        all(stats.p_value_fwer >= stats.p_value_raw);
    end

%% LOCAL_MAX_STAT_CALIBRATION Under a true null, the family-wise false-positive rate stays near alpha.
function passed = local_max_stat_calibration()
    stream = RandStream('twister', 'Seed', 31);
    nRepetitions = 500;
    nHypotheses = 20;
    nShuffle = 99;
    falsePositive = false(nRepetitions, 1);

    for rep = 1:nRepetitions
        observed = randn(stream, 1, nHypotheses);
        nullPeak = randn(stream, 1, nHypotheses, nShuffle);
        stats = csp_pls_null_statistics(observed, nullPeak, 0.05);
        falsePositive(rep) = any(stats.p_value_fwer < 0.05);
    end

    % Sampling uncertainty at 500 repetitions is about one percentage point.
    passed = mean(falsePositive) <= 0.08;
end

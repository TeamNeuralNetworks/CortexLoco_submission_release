%% CSP_TEST_PLS2 Deterministic checks for the additive multi-output analysis.

function report = csp_test_pls2()
    checks = {
        'fold-local response scaling makes PLS2 invariant to output units', @local_scale_invariance
        'PLS2 returns population, neuron, output and lag dimensions', @local_result_dimensions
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
    fprintf('\n=== csp_test_pls2 ===\n');
    disp(report);
    if ~all(passed)
        error('csp_test_pls2:failed', '%d/%d PLS2 checks failed.', ...
            nnz(~passed), numel(passed));
    end
end

function passed = local_scale_invariance()
    stream = RandStream('twister', 'Seed', 82);
    T = 250;
    X = randn(stream, T, 6);
    Y = [X(:, 1) - 0.4 * X(:, 2), 0.7 * X(:, 3) + 0.2 * X(:, 4)] + ...
        0.25 * randn(stream, T, 2);
    folds = repelem((1:5)', T / 5);
    [evA, predA] = csp_pls_fit(X, Y, folds, 5, 'argmax', [], true);
    scaled = Y .* [1, 1000];
    [evB, predB] = csp_pls_fit(X, scaled, folds, 5, 'argmax', [], true);
    passed = max(abs(evA - evB)) < 1e-10 && ...
        max(abs(predA - predB ./ [1, 1000]), [], 'all') < 1e-10;
end

function passed = local_result_dimensions()
    stream = RandStream('twister', 'Seed', 83);
    T = 240; N = 3; B = 2;
    X = randn(stream, T, N);
    Y = [circshift(X(:, 1), 1), circshift(X(:, 2), -1)] + ...
        0.3 * randn(stream, T, B);
    rows = (4:T-3)';
    design = struct('X', X, 'Y', Y, 'analysis_rows', rows, ...
        'lags_samples', -2:2, 'lags_ms', (-2:2) * 10, ...
        'ephys_segment_id', ones(T, 1));
    groups = ceil((1:numel(rows))' / 12);
    folds = csp_group_cv(groups, 5);
    params = struct('n_components', 3, 'component_rule', 'argmax');
    R = csp_pls2_analysis(design, folds, params);
    passed = isequal(size(R.per_neuron.ev), [N B]) && ...
        isequal(size(R.per_neuron.lag_effect), [N B 5]) && ...
        isequal(size(R.population.optimal_lag_ms), [N 1]) && ...
        isscalar(R.population.all_lag_joint_ev);
end

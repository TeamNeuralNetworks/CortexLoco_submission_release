%% CSP_TEST_KINEMATIC_STEP_AMPLITUDE_SUMMARY Regression checks for the step-amplitude population summary and its export.
%
%   report = csp_test_kinematic_step_amplitude_summary()
%
% csp_kinematic_step_amplitude_summary reduces per-pair real-vs-predicted
% step-amplitude correlations to the population statements the paper makes:
% how often r is positive, whether that beats chance, and how many neurons
% track. These checks pin the counting rules down on synthetic tables whose
% answers are known in advance: distinct neurons are counted once, "best
% pair" follows EV rather than r, non-finite pairs are dropped, the pooled
% scope equals the sum of its conditions, and the exporter writes three
% files that read back intact.
%
% Author: Antoine Valera

function report = csp_test_kinematic_step_amplitude_summary()
    checks = {};

    checks{end+1} = local_check('uniformly positive significant r: frac_positive 1, tiny sign-test p', ...
        local_all_positive());
    checks{end+1} = local_check('r symmetric about zero: sign-test p of 1, median 0', ...
        local_symmetric());
    checks{end+1} = local_check('two pairs of one neuron count once; best pair follows EV, not r', ...
        local_any_versus_best());
    checks{end+1} = local_check('non-finite pairs are dropped before counting', ...
        local_drops_nonfinite());
    checks{end+1} = local_check('pooled counts equal the sum of the conditions', ...
        local_pooled_is_sum());
    checks{end+1} = local_check('the exporter writes three tables that read back intact', ...
        local_export_round_trip());

    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_kinematic_step_amplitude_summary ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_kinematic_step_amplitude_summary:failed', ...
            '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_ALL_POSITIVE Twenty neurons, each one clearly tracking pair.
function passed = local_all_positive()
    n = 20;
    G = local_pairs(repmat({'m0001_s01_ladder'}, n, 1), (1:n)', 0.1 * ones(n, 1), ...
        0.3 * ones(n, 1), 0.01 * ones(n, 1), repmat({'ladder'}, n, 1));
    S = csp_kinematic_step_amplitude_summary(G);
    pooled = S(strcmp(S.scope, 'pooled'), :);

    % 20 of 20 positive: the exact two-sided p is 2 * 0.5^20, about 1.9e-6.
    passed = pooled.frac_positive == 1 && pooled.sign_test_p < 1e-5 && ...
        pooled.n_sig_positive == n && pooled.n_sig_negative == 0 && ...
        pooled.frac_neurons_any_tracking == 1 && pooled.frac_neurons_best_tracking == 1;
end

%% LOCAL_SYMMETRIC Five positive and five negative correlations of matching size.
function passed = local_symmetric()
    r = [-0.5 -0.4 -0.3 -0.2 -0.1 0.1 0.2 0.3 0.4 0.5]';
    n = numel(r);
    G = local_pairs(repmat({'m0001_s01_runway'}, n, 1), (1:n)', 0.1 * ones(n, 1), ...
        r, 0.5 * ones(n, 1), repmat({'runway'}, n, 1));
    S = csp_kinematic_step_amplitude_summary(G);
    pooled = S(strcmp(S.scope, 'pooled'), :);
    passed = pooled.sign_test_p == 1 && abs(pooled.median_r) < 1e-12 && ...
        pooled.n_positive == 5;
end

%% LOCAL_ANY_VERSUS_BEST One neuron: a high-EV pair that does not track, a low-EV pair that does.
function passed = local_any_versus_best()
    G = local_pairs({'m0001_s01_ladder'; 'm0001_s01_ladder'}, [7; 7], [0.30; 0.05], ...
        [0.05; 0.50], [0.60; 0.001], {'ladder'; 'ladder'});
    S = csp_kinematic_step_amplitude_summary(G);
    pooled = S(strcmp(S.scope, 'pooled'), :);

    % Counted once; tracks under "any" through the low-EV pair, but its best
    % (highest-EV) pair does not track.
    passed = pooled.n_pairs == 2 && pooled.n_neurons == 1 && ...
        pooled.n_neurons_any_tracking == 1 && pooled.n_neurons_best_tracking == 0;
end

%% LOCAL_DROPS_NONFINITE A pair with no correlation must not enter any count.
function passed = local_drops_nonfinite()
    G = local_pairs(repmat({'m0001_s01_runway'}, 3, 1), (1:3)', 0.1 * ones(3, 1), ...
        [0.2; NaN; -0.1], [0.3; NaN; 0.4], repmat({'runway'}, 3, 1));
    S = csp_kinematic_step_amplitude_summary(G);
    pooled = S(strcmp(S.scope, 'pooled'), :);
    passed = pooled.n_pairs == 2 && pooled.n_neurons == 2;
end

%% LOCAL_POOLED_IS_SUM Same cluster id in two datasets must stay two neurons.
function passed = local_pooled_is_sum()
    G = local_pairs({'m0001_s01_runway'; 'm0001_s01_runway'; 'm0001_s02_ladder'}, [1; 2; 1], ...
        [0.1; 0.2; 0.3], [0.2; -0.1; 0.4], [0.01; 0.5; 0.01], {'runway'; 'runway'; 'ladder'});
    S = csp_kinematic_step_amplitude_summary(G);
    pooled = S(strcmp(S.scope, 'pooled'), :);
    runway = S(strcmp(S.scope, 'runway'), :);
    ladder = S(strcmp(S.scope, 'ladder'), :);
    passed = height(S) == 3 && ...
        pooled.n_pairs == runway.n_pairs + ladder.n_pairs && ...
        pooled.n_neurons == runway.n_neurons + ladder.n_neurons && pooled.n_neurons == 3;
end

%% LOCAL_EXPORT_ROUND_TRIP Write into a throwaway folder, read every file back.
function passed = local_export_round_trip()
    root = tempname();
    cleanup = onCleanup(@() local_remove(root));

    G = local_pairs({'m0001_s01_runway'; 'm0001_s02_ladder'}, [1; 1], [0.1; 0.2], ...
        [0.3; -0.2], [0.01; 0.4], {'runway'; 'ladder'});
    T = table({'m0001_s01_runway'; 'm0001_s01_runway'}, [1; 1], ...
        {'right_hip [angle]'; 'right_hip [angle]'}, [0.1; 0.1], [1; 2], [10; 12], [11; 11.5], ...
        'VariableNames', {'dataset_id', 'cluster_id', 'behaviour', 'ev', 'step_id', ...
            'real_amplitude', 'predicted_amplitude'});

    out = csp_export_kinematic_step_amplitude_tables(T, G, 'tables_root', root);
    readBack = @(f) readtable(f, 'FileType', 'text', 'Delimiter', '\t');
    steps = readBack(out.steps_path);
    pairs = readBack(out.pairs_path);
    summary = readBack(out.summary_path);

    % Three scopes: pooled, runway, ladder.
    passed = height(steps) == height(T) && height(pairs) == height(G) && ...
        height(summary) == 3 && isequal(sort(summary.scope), sort({'ladder'; 'pooled'; 'runway'}));
end

%% LOCAL_PAIRS Build a groupStats-shaped table from column vectors.
function G = local_pairs(datasetIds, clusterIds, ev, r, p, conditions)
    n = numel(r);
    G = table(datasetIds(:), clusterIds(:), repmat({'right_hip [angle]'}, n, 1), ev(:), ...
        30 * ones(n, 1), r(:), p(:), 0.5 * ones(n, 1), conditions(:), ...
        'VariableNames', {'dataset_id', 'cluster_id', 'behaviour', 'ev', 'n_steps', ...
            'r', 'p_value', 'pred_rel_var', 'condition'});
end

%% LOCAL_REMOVE Delete the throwaway folder if the export created it.
function local_remove(root)
    if isfolder(root)
        rmdir(root, 's');
    end
end

%% LOCAL_CHECK One named pass/fail row of the report.
function row = local_check(name, passed)
    row = struct('check', {name}, 'passed', logical(passed));
end

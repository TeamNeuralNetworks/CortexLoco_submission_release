%% CSP_TEST_KERNEL_PLS_AGREEMENT Regression checks for the most-specific versus preferred channel comparison.
%
%   report = csp_test_kernel_pls_agreement()
%
% csp_kernel_pls_agreement cross-tabulates each neuron's most specifically
% encoded channel (event kernel, unique variance) against its preferred channel
% (PLS, explained variance), read from the reference table. These checks pin
% its rules down on synthetic tables whose answers are known: labels are matched
% by name even when the two analyses order their channels differently; side and
% swing/stance agreement are scored separately from the exact channel; chance
% and kappa follow the marginals; neurons without a specific channel are counted
% apart rather than dropped silently; unanalysed rows never enter; and the
% pooled scope is the sum of its conditions.
%
% Author: Antoine Valera

function report = csp_test_kernel_pls_agreement()
    checks = {};

    checks{end+1} = local_check('identical choices give exact agreement 1 and kappa 1', ...
        local_perfect());
    checks{end+1} = local_check('labels match by name when the two orders differ', ...
        local_matches_by_name());
    checks{end+1} = local_check('same side, different phase: exact and phase disagree, side agrees', ...
        local_side_not_phase());
    checks{end+1} = local_check('joint-angle labels: side and joint graded, phase undefined', ...
        local_joint_angles());
    checks{end+1} = local_check('balanced 2x2 gives observed = chance = 0.5 and kappa 0', ...
        local_kappa_zero());
    checks{end+1} = local_check('coupled-not-specific neurons are counted apart from the matrix', ...
        local_coupled_not_specific());
    checks{end+1} = local_check('unanalysed rows are ignored and pooled is the sum of conditions', ...
        local_pooled_is_sum());

    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_kernel_pls_agreement ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_kernel_pls_agreement:failed', ...
            '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_PERFECT Eight neurons whose two choices are always the same channel.
function passed = local_perfect()
    kernel = [1 1 2 2 3 3 4 4];
    T = local_ref(repmat({'Ladder'}, 1, 8), kernel, kernel);
    S = csp_kernel_pls_agreement(T);
    pooled = S(strcmp(S.scope, 'pooled'), :);
    passed = pooled.n_compared == 8 && pooled.exact_agreement == 1 && abs(pooled.kappa - 1) < 1e-12;
end

%% LOCAL_MATCHES_BY_NAME The PLS lists its channels in reverse; index 4 there is 'R swing'.
function passed = local_matches_by_name()
    T = local_ref({'Ladder'}, 1, 4);
    T.PLS2_onset_behavior_labels = {{'L stance', 'L swing', 'R stance', 'R swing'}};
    [S, pairs] = csp_kernel_pls_agreement(T);
    pooled = S(strcmp(S.scope, 'pooled'), :);
    passed = pooled.n_agree == 1 && strcmp(pairs.most_specific{1}, 'R swing') && ...
        strcmp(pairs.preferred{1}, 'R swing');
end

%% LOCAL_SIDE_NOT_PHASE Kernel says R swing, PLS says R stance.
function passed = local_side_not_phase()
    T = local_ref({'Catwalk'}, 1, 2);
    S = csp_kernel_pls_agreement(T);
    pooled = S(strcmp(S.scope, 'pooled'), :);
    passed = pooled.exact_agreement == 0 && pooled.same_side_agreement == 1 && ...
        pooled.same_phase_agreement == 0;
end

%% LOCAL_JOINT_ANGLES Kinematics kernel vs kinematics PLS: right ankle against right knee, then left hip twice.
function passed = local_joint_angles()
    labels = {'right_ankle [angle]', 'right_knee [angle]', 'right_hip [angle]', ...
        'left_ankle [angle]', 'left_knee [angle]', 'left_hip [angle]'};
    T = local_ref({'Ladder', 'Ladder'}, [1 6], [2 6]);
    % same fragment, relabelled under the kinematics prefixes
    T = renamevars(T, T.Properties.VariableNames, ...
        replace(replace(T.Properties.VariableNames, 'onset_residuals', 'kinematics_residuals'), ...
        'PLS2_onset', 'PLS2_kin'));
    T.kinematics_residuals_behavior_labels = repmat({labels}, 2, 1);
    T.PLS2_kin_behavior_labels = repmat({labels}, 2, 1);
    S = csp_kernel_pls_agreement(T, 'kernel_prefix', 'kinematics_residuals', 'preferred_prefix', 'PLS2_kin');
    pooled = S(strcmp(S.scope, 'pooled'), :);
    % neuron 1: same side, different joint; neuron 2: identical
    passed = pooled.exact_agreement == 0.5 && pooled.same_side_agreement == 1 && ...
        pooled.same_joint_agreement == 0.5 && isnan(pooled.same_phase_agreement);
end

%% LOCAL_KAPPA_ZERO Choices independent of each other: agreement is exactly what chance predicts.
function passed = local_kappa_zero()
    % Kernel R swing x4, L swing x4; within each, PLS splits 2 R swing, 2 L swing.
    kernel = [1 1 1 1 3 3 3 3];
    preferred = [1 1 3 3 1 1 3 3];
    T = local_ref(repmat({'Ladder'}, 1, 8), kernel, preferred);
    S = csp_kernel_pls_agreement(T);
    pooled = S(strcmp(S.scope, 'pooled'), :);
    passed = abs(pooled.exact_agreement - 0.5) < 1e-12 && abs(pooled.exact_chance - 0.5) < 1e-12 && ...
        abs(pooled.kappa) < 1e-12;
end

%% LOCAL_COUPLED_NOT_SPECIFIC PLS-significant, kernel coupled, but no channel specific.
function passed = local_coupled_not_specific()
    T = local_ref({'Ladder', 'Ladder', 'Ladder'}, [1 2 3], [1 2 3]);
    T.onset_residuals_best_sig(2) = false;   % coupled (full_sig true) but no specific channel
    T.onset_residuals_best_sig(3) = false;
    T.onset_residuals_full_sig(3) = false;   % not coupled at all
    S = csp_kernel_pls_agreement(T);
    pooled = S(strcmp(S.scope, 'pooled'), :);
    passed = pooled.n_compared == 1 && pooled.n_preferred_sig == 3 && ...
        pooled.n_coupled_not_specific == 1 && pooled.n_not_coupled == 1;
end

%% LOCAL_POOLED_IS_SUM Two conditions, one unanalysed row that must not count.
function passed = local_pooled_is_sum()
    T = local_ref({'Catwalk', 'Catwalk', 'Ladder', 'Ladder'}, [1 2 3 4], [1 1 3 4]);
    T.PLS2_onset_updated(4) = false;          % never analysed by the PLS
    S = csp_kernel_pls_agreement(T);
    pooled = S(strcmp(S.scope, 'pooled'), :);
    runway = S(strcmp(S.scope, 'runway'), :);
    ladder = S(strcmp(S.scope, 'ladder'), :);
    passed = pooled.n_compared == 3 && runway.n_compared == 2 && ladder.n_compared == 1 && ...
        pooled.n_agree == runway.n_agree + ladder.n_agree;
end

%% LOCAL_REF A reference-table fragment with both prefixes, every row analysed and significant.
function T = local_ref(behavior, kernelIndex, preferredIndex)
    n = numel(kernelIndex);
    labels = {'R swing', 'R stance', 'L swing', 'L stance'};
    T = table(repmat({'0001'}, n, 1), ones(n, 1), behavior(:), (1:n)', ...
        'VariableNames', {'Mouse', 'Recording', 'Behavior', 'Cluster_ID'});
    T.onset_residuals_behavior_labels = repmat({labels}, n, 1);
    T.onset_residuals_best_behavior = kernelIndex(:);
    T.onset_residuals_best_sig = true(n, 1);
    T.onset_residuals_full_sig = true(n, 1);
    T.onset_residuals_updated = true(n, 1);
    T.PLS2_onset_behavior_labels = repmat({labels}, n, 1);
    T.PLS2_onset_best_behavior = preferredIndex(:);
    T.PLS2_onset_best_sig = true(n, 1);
    T.PLS2_onset_updated = true(n, 1);
end

%% LOCAL_CHECK One named pass/fail row of the report.
function row = local_check(name, passed)
    row = struct('check', {name}, 'passed', logical(passed));
end

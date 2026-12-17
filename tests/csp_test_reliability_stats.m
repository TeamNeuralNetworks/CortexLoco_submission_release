%% CSP_TEST_RELIABILITY_STATS Deterministic checks of csp_compare_reliability on a synthetic table.
%
%   report = csp_test_reliability_stats()
%
% The synthetic table has right neurons that are more reliable than left ones,
% first-step reliability equal to the ordinary reliability (so equivalence must
% hold and nothing may drop), and known counts above 50 %. It checks the group
% assignment, the test choice, the counts and the guard against a missing column.
%
% Author: Charlotte Bichara

function report = csp_test_reliability_stats()
    checks = {};

    %% build a synthetic reference-style table
    T = local_table();
    out = csp_compare_reliability(T);

    %% right is more reliable than left, one-tailed, in both conditions
    s = out.summary;
    row = s(s.Metric == "Reliability ratio (%)" & s.Comparison == "Catwalk: Right vs Left", :);
    checks{end+1} = local_check('right > left detected on reliability (catwalk)', ...
        height(row) == 1 && row.p < 0.05 && row.Median_X > row.Median_Y);
    ladder = s(s.Metric == "Reliability ratio (%)" & s.Comparison == "Ladder: Right vs Left", :);
    checks{end+1} = local_check('a condition with no neurons is reported as not testable', ...
        height(ladder) == 1 && ladder.Test == "not testable" && isnan(ladder.p));

    %% counts quoted in the text
    checks{end+1} = local_check('share above 50 % counts right hindlimb neurons only', ...
        out.counts.above_threshold_catwalk.n_total == 12 && ...
        out.counts.above_threshold_catwalk.n_above == 12);

    %% equal first-step reliability is equivalent and drops nowhere
    e = out.equivalence;
    checks{end+1} = local_check('identical reliability and first-step reliability are equivalent', ...
        all(e.MeanDiff == 0) && all(e.Equivalent(e.n >= 4)));
    checks{end+1} = local_check('no neuron drops on first steps', ...
        out.counts.first_step_drop_catwalk.n_drop == 0);

    %% min_first_steps removes neurons from first-step comparisons only
    strict = csp_compare_reliability(T, 'min_first_steps', 100);
    checks{end+1} = local_check('first-step filter leaves the ordinary reliability untouched', ...
        height(strict.neurons) == height(out.neurons) && ~any(strict.neurons.fs_included));

    %% a missing column is a loud error
    threw = false;
    try
        csp_compare_reliability(removevars(T, 'FR_all'));
    catch err
        threw = strcmp(err.identifier, 'csp_compare_reliability:missingColumns');
    end
    checks{end+1} = local_check('missing column raises csp_compare_reliability:missingColumns', threw);

    %% results written into the reference table land on the right row and event
    legacyNumber = csp_legacy_recording_number('m0023_s01_runway');
    legacyLabel = string(csp_legacy_condition_label('runway'));
    ref = table(["m0023"; "m0023"], [legacyNumber; legacyNumber], [legacyLabel; legacyLabel], [7; 8], [1; 1], ...
        'VariableNames', {'Mouse', 'Recording', 'Behavior', 'Cluster_ID', 'PSTH_onset_raw_best_behavior'});
    res = struct('recording_id', 'm0023_s01_runway', 'condition', 'runway', 'mouse_id', "m0023", ...
        'cluster_id', 8, 'event_index', 2, 'is_best_event', true, 'reliability_ratio', 61, ...
        'reliability_ratio_first_step', 50, 'n_first_step', 4, 'delta_window', {{[3 4]}}, ...
        'delta_window_first_step', {{5}}, 'reliability_ratio_all_steps', 58, ...
        'mean_delta_window_all_steps', 3.5);
    [filled, rep] = csp_reliability_into_reference_table(ref, {res});
    checks{end+1} = local_check('reference table gets the best-event values on the matching neuron only', ...
        rep.n_best_written == 1 && filled.reliabilityRatio_of_best(2) == 61 && ...
        isnan(filled.reliabilityRatio_of_best(1)) && filled.PSTH_onset_raw_best_behavior(2) == 2 && ...
        filled.reliabilityRatioAllSig{2}(2) == 58 && filled.NumFirstStep(2) == 4);
    threw = false;
    try
        csp_reliability_into_reference_table(ref, {res}, 'write_best_event', false);
    catch err
        threw = strcmp(err.identifier, 'csp_reliability_into_reference_table:bestEventMismatch');
    end
    checks{end+1} = local_check('a best event that disagrees with the table is refused when not overwriting', threw);

    %% report
    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_reliability_stats ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_reliability_stats:failed', '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_TABLE 24 neurons: 12 right (swing/stance) and 12 left, catwalk only, all globally significant.
function T = local_table()
    n = 24;
    best = repmat([1; 2; 3; 4], 6, 1);           % right swing, right stance, left swing, left stance
    isRight = best <= 2;
    rel = 60 + 3 * mod((1:n)', 5);               % right neurons: 60..72
    rel(~isRight) = 20 + 3 * mod(find(~isRight), 5);  % left neurons: 20..32
    T = table();
    T.Behavior = repmat({'Catwalk'}, n, 1);
    T.NumFirstStep = repmat(5, n, 1);
    T.PSTH_onset_raw_best_behavior = best;
    T.PSTH_onset_sig_global = true(n, 1);
    T.reliabilityRatio_of_best = rel;
    T.reliabilityRatioFS_of_best = rel;
    T.deltaWindow_of_best = repmat({[10 12 14]}, n, 1);
    T.deltaWindowFS_of_best = repmat({[10 12 14]}, n, 1);
    T.FR_all = repmat({[5 6 7]}, n, 1);
    T.optotagging = zeros(n, 1);
end

%% LOCAL_CHECK One named pass/fail row.
function check = local_check(name, passed)
    check = struct('check', string(name), 'passed', logical(passed));
end

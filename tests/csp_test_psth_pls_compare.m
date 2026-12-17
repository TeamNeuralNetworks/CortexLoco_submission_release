%% CSP_TEST_PSTH_PLS_COMPARE Matching and extraction in csp_compare_psth_pls.
%
%   report = csp_test_psth_pls_compare()
%
% Builds minimal PLS and PSTH result structs whose neurons and behaviours only
% partly overlap, and checks that the comparison matches on the intersection,
% reads the PSTH latency and peak |z| from the right bin, carries the PLS lag
% and EV through, and derives significance from each null.
%
% Synthetic data only.
%
% Author: Antoine Valera

function report = csp_test_psth_pls_compare()
    checks = {
        'matches neurons and behaviours on the intersection', @local_intersection
        'extracts PSTH latency and peak |z| from the peak bin', @local_psth_peak
        'carries PLS lag and EV through', @local_pls_passthrough
        'derives significance from both nulls', @local_significance
        'long table has one row per matched pair', @local_long_table
        'rejects a wrong-schema struct', @local_schema_guard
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
    fprintf('\n=== csp_test_psth_pls_compare ===\n');
    disp(report);
    if ~all(passed)
        error('csp_test_psth_pls_compare:failed', ...
            '%d/%d comparison checks failed.', nnz(~passed), numel(passed));
    end
end

%% LOCAL_PLS A minimal synthetic PLS results struct, 3 neurons x 2 behaviours.
function pls = local_pls()
    pls = struct();
    pls.schema = csp_results_schema('pls');
    pls.dataset_id = 'synthetic';
    pls.condition = 'test';
    pls.cluster_ids = [10; 20; 30];
    pls.behaviours = {'R swing', 'R stance'};
    pls.best_lag_ms = [-100, 50; 0, 200; -300, -100];
    pls.best_ev = [0.30, 0.10; 0.05, 0.20; 0.00, 0.15];
    pls.preferred = [1; 2; 2];
    % A real csp_pls2_null.m result always carries p_value_raw and
    % p_value_fwer alongside the run's chosen primary p_value (they only
    % coincide when the run used multiple_comparison='max_stat_fwer'), so
    % this mock does too -- csp_compare_psth_pls reads p_value_fwer/p_value_raw
    % explicitly rather than assuming p_value is the fwer one.
    pValue = [0.01, 0.20; 0.60, 0.03; 0.90, 0.04];
    pls.null = struct('computed', true, 'p_value', pValue, ...
        'p_value_raw', pValue, 'p_value_fwer', pValue);
end

%% LOCAL_PSTH A minimal synthetic PSTH results struct, overlapping only 2 of the 3 PLS neurons.
function psth = local_psth()
    psth = struct();
    psth.schema = csp_results_schema('psth');
    psth.dataset_id = 'synthetic';
    psth.condition = 'test';
    psth.cluster_ids = [20; 10; 40];      % overlap 10 and 20; order differs
    psth.events = {'R swing', 'R stance'};
    psth.time_ms = [-100, -50, 0, 50, 100];
    z = zeros(3, 2, 5);
    % cluster 20 (row 1), R swing: peak at 0 ms, z = -3 (a trough)
    z(1, 1, :) = [0, -1, -3, -1, 0];
    % cluster 20 (row 1), R stance: peak at +100 ms, z = 2
    z(1, 2, :) = [0, 0, 1, 1.5, 2];
    % cluster 10 (row 2), R swing: peak at +50 ms, z = 4
    z(2, 1, :) = [0, 0, 0, 4, 1];
    % cluster 10 (row 2), R stance: peak at -50 ms, z = 2.5
    z(2, 2, :) = [1, 2.5, 1, 0, 0];
    % cluster 40 (row 3): irrelevant, not matched
    z(3, :, :) = 0.1;
    psth.psth_null_z = z;
    psth.psth_z = z;
    psth.null = struct('computed', true, 'normalization', 'null', ...
        'threshold_z', [3.5, 1.5; 3.0, 3.0; 1, 1], ...
        'p_value', [0.60, 0.03; 0.01, 0.20; 0.50, 0.50]);
    psth.significant = psth.null.p_value < 0.05;
end

%% LOCAL_INTERSECTION Only the shared neurons and behaviours are matched.
function passed = local_intersection()
    c = csp_compare_psth_pls(local_pls(), local_psth());
    passed = isequal(c.cluster_ids(:)', [10, 20]) && ...
        isequal(c.behaviours, {'R swing', 'R stance'});
end

%% LOCAL_PSTH_PEAK The reported PSTH lag/z come from the largest |z| bin.
function passed = local_psth_peak()
    c = csp_compare_psth_pls(local_pls(), local_psth());
    % Row order is [10; 20]. Cluster 10, R swing: peak |z|=4 at +50 ms.
    c10swing_lag = c.psth_lag_ms(1, 1);
    c10swing_z = c.psth_peak_z(1, 1);
    % Cluster 20, R swing: peak |z|=3 (a trough) at 0 ms.
    c20swing_lag = c.psth_lag_ms(2, 1);
    c20swing_z = c.psth_peak_z(2, 1);
    passed = c10swing_lag == 50 && abs(c10swing_z - 4) < 1e-12 && ...
        c20swing_lag == 0 && abs(c20swing_z - 3) < 1e-12;
end

%% LOCAL_PLS_PASSTHROUGH The PLS lag/EV columns are carried through unchanged.
function passed = local_pls_passthrough()
    c = csp_compare_psth_pls(local_pls(), local_psth());
    % Cluster 10 is PLS row 1, cluster 20 is PLS row 2.
    passed = isequal(c.pls_lag_ms, [-100, 50; 0, 200]) && ...
        isequal(c.pls_ev, [0.30, 0.10; 0.05, 0.20]);
end

%% LOCAL_SIGNIFICANCE Each method's significance flag is derived from its own null.
function passed = local_significance()
    c = csp_compare_psth_pls(local_pls(), local_psth());
    % PLS sig (p < 0.05): cluster10 -> [T F]; cluster20 -> [F T].
    plsExpected = [true, false; false, true];
    % PSTH sig (peak|z| > threshold):
    %   cluster10 swing 4 > 3.0 = T; stance 2.5 < 3.0 = F
    %   cluster20 swing 3 < 3.5 = F; stance 2 > 1.5 = T
    psthExpected = [true, false; false, true];
    passed = isequal(c.pls_sig, plsExpected) && isequal(c.psth_sig, psthExpected);
end

%% LOCAL_LONG_TABLE The long table has one row per matched (neuron, behaviour) pair.
function passed = local_long_table()
    [~, T] = csp_compare_psth_pls(local_pls(), local_psth());
    passed = height(T) == 4 && all(ismember({'pls_lag_ms', 'psth_peak_z'}, ...
        T.Properties.VariableNames));
end

%% LOCAL_SCHEMA_GUARD A PSTH struct with the wrong schema is rejected.
function passed = local_schema_guard()
    bad = local_psth();
    bad.schema = 'csp.results.phase/1';
    try
        csp_compare_psth_pls(local_pls(), bad);
        passed = false;
    catch err
        passed = strcmp(err.identifier, 'csp_compare_psth_pls:badSchema');
    end
end

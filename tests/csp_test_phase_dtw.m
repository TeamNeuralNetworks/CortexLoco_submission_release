%% CSP_TEST_PHASE_DTW DTW phase locking against its own definition and the frozen table.
%
%   report = csp_test_phase_dtw()
%
% Three checks. (1) On a synthetic neuron that fires at one phase of a repeated
% step, csp_phase_dtw_lock finds it locked, and finds an unrelated neuron not
% locked. (2) The same inputs and seed give the same answer on repeated calls.
% (3) On every Dataset of the registry, the recomputed Phaselock_metric and
% Phaselock_metricP agree with the frozen eventlock_psth_table: same phase-locked
% classification for every neuron, resultant within 0.005, p within 0.02. They are
% not bit-identical because a spike exactly halfway between two 200 Hz samples is
% assigned by floating-point noise in the manuscript's code.
%
% Needs the rebuilt Datasets (with step_traces), the frozen warping reference and
% results/eventlock_psth_table_4eventsPAPER2.mat.
%
% Author: Charlotte Bichara

function report = csp_test_phase_dtw()
    checks = {};

    %% synthetic: a locked neuron and an unrelated one
    rng(3);
    nSteps = 40;
    ref = (sin(linspace(0, 2*pi, 80)') + 1) / 2;
    stepX = cell(nSteps, 1); stepT = cell(nSteps, 1);
    locked = cell(nSteps, 1); random = cell(nSteps, 1);
    for i = 1:nSteps
        n = 70 + randi(30);
        t = (0:n-1)' / 200 + i * 10;
        stepX{i} = (sin(linspace(0, 2*pi, n)') + 1) / 2;
        stepT{i} = t;
        locked{i} = t(round(0.25 * n)) + 0.001 * randn(1, 1);
        random{i} = t(1) + rand(3, 1) * (t(end) - t(1));
    end
    a = csp_phase_dtw_lock(stepX, stepT, locked, ref, 200, 10, 7);
    b = csp_phase_dtw_lock(stepX, stepT, random, ref, 200, 10, 7);
    checks{end+1} = local_check('a neuron firing at one phase is locked (p < 0.05)', a.p_value < 0.05);
    checks{end+1} = local_check('a neuron firing at random times is not locked', b.p_value > 0.05);

    %% determinism
    a2 = csp_phase_dtw_lock(stepX, stepT, locked, ref, 200, 10, 7);
    checks{end+1} = local_check('same seed, same shuffle distribution', ...
        isequal(a.shuffle_locking, a2.shuffle_locking));

    %% too few spikes gives NaN
    few = csp_phase_dtw_lock(stepX, stepT, [locked(1); repmat({zeros(0, 1)}, nSteps - 1, 1)], ...
        ref, 20, 10, 7);
    checks{end+1} = local_check('fewer than min spikes gives NaN', isnan(few.locking) && isnan(few.p_value));

    %% step-timing variability against the values of the former phase analysis
    % recorded from csp_run_phase before its removal; bit-identical there
    expectedCv = {'m0022_s01_runway', 0.262623824801; 'm0026_s01_runway', 0.273406121687; ...
        'm0023_s03_ladder', 0.319425711576; 'm8518_s03_ladder', 0.399155741662};
    for k = 1:size(expectedCv, 1)
        cv = csp_step_cycle_variability(csp_load_dataset(expectedCv{k, 1}));
        checks{end+1} = local_check(sprintf('cycle_duration_cv of %s', expectedCv{k, 1}), ...
            abs(cv - expectedCv{k, 2}) < 1e-11); %#ok<AGROW>
    end

    %% every Dataset against the frozen table
    p = csp_paths();
    loaded = load(fullfile(p.dataRoot, 'results', 'eventlock_psth_table_4eventsPAPER2.mat'), ...
        'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
    R = csp_recordings();
    nCompared = 0; nClassDiff = 0; maxR = 0; maxP = 0; nMissing = 0;
    for i = 1:height(R)
        for c = {'runway', 'ladder'}
            id = sprintf('%s_%s', R.recording_id{i}, c{1});
            if ~isfolder(fullfile(p.datasetsRoot, id)); continue; end
            res = csp_run_phase_dtw(id, 'save', false);
            rec = csp_legacy_recording_number(R.recording_id{i});
            beh = csp_legacy_condition_label(c{1});
            for n = 1:numel(res.cluster_ids)
                k = find(strcmp(T.Mouse, R.mouse_id{i}) & T.Recording == rec & ...
                    strcmpi(T.Behavior, beh) & T.Cluster_ID == res.cluster_ids(n));
                if numel(k) ~= 1; nMissing = nMissing + 1; continue; end
                nCompared = nCompared + 1;
                nClassDiff = nClassDiff + ((res.p_value(n) < 0.05) ~= (T.Phaselock_metricP(k) < 0.05));
                maxR = max(maxR, abs(res.locking(n) - T.Phaselock_metric(k)));
                maxP = max(maxP, abs(res.p_value(n) - T.Phaselock_metricP(k)));
            end
        end
    end
    checks{end+1} = local_check(sprintf('%d neurons compared with the frozen table', nCompared), nCompared > 0);
    checks{end+1} = local_check('every recomputed neuron has a table row', nMissing == 0);
    checks{end+1} = local_check('phase-locked classification identical for every neuron', nClassDiff == 0);
    checks{end+1} = local_check(sprintf('resultant within 0.005 (max %.4f)', maxR), maxR < 0.005);
    checks{end+1} = local_check(sprintf('p within 0.02 (max %.4f)', maxP), maxP < 0.02);

    %% report
    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_phase_dtw ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_phase_dtw:failed', '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_CHECK One named pass/fail row.
function check = local_check(name, passed)
    check = struct('check', string(name), 'passed', logical(passed));
end

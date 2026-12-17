%% CSP_TEST_REGISTRY Check the canonical identifier scheme holds.
%
%   report = csp_test_registry()
%
% Asserts the properties that make the canonical ids trustworthy, and pins the
% scope numbers against docs/DATA.md so a registry edit
% cannot silently change what the paper analyses.
%
% Author: Charlotte Bichara

function report = csp_test_registry()
    checks = {};

    R = csp_recordings();
    D = csp_list_datasets();

    %% identity
    checks{end+1} = local_check('recording_id unique', ...
        numel(unique(R.recording_id)) == height(R));

    checks{end+1} = local_check('dataset_id unique', ...
        numel(unique(D.dataset_id)) == height(D));

    checks{end+1} = local_check('recording_id derives from mouse+session', ...
        all(strcmp(R.recording_id, ...
            cellfun(@(m, s) sprintf('m%s_s%s', m, s), R.mouse_id, R.session_id, ...
                'UniformOutput', false))));

    checks{end+1} = local_check('mouse ids keep their leading zeros', ...
        all(cellfun(@(m) ischar(m) && numel(m) == 4, R.mouse_id)));

    %% scope, pinned to the DMP
    checks{end+1} = local_check('9 recordings (DMP scope)', height(R) == 9);
    checks{end+1} = local_check('13 datasets (DMP scope)', height(D) == 13);
    checks{end+1} = local_check('124 selected trials (DMP scope)', ...
        sum(D.n_trials) == 124);
    checks{end+1} = local_check('7 known-missing trials (copy manifest)', ...
        sum(D.n_trials_known_missing) == 7);

    %% resolution
    checks{end+1} = local_check('dataset_id round-trips through resolve', ...
        all(arrayfun(@(i) strcmp( ...
            csp_resolve_recording(D.dataset_id{i}).dataset_id, D.dataset_id{i}), ...
            (1:height(D))')));

    checks{end+1} = local_check('short id form resolves', ...
        strcmp(csp_resolve_recording('0023_01', 'runway').dataset_id, ...
               'm0023_s01_runway'));

    checks{end+1} = local_check('multi-condition recording needs a condition', ...
        local_throws(@() csp_resolve_recording('m0031_s02'), ...
            'csp_resolve_recording:conditionRequired'));

    checks{end+1} = local_check('recording-level lookup needs no condition', ...
        ~isempty(csp_recording_row('m0031_s02')));

    checks{end+1} = local_check('unknown id is rejected', ...
        local_throws(@() csp_resolve_recording('m9999_s99', 'runway'), ...
            'csp_recording_row:unknownRecording'));

    checks{end+1} = local_check('a bare number is rejected', ...
        local_throws(@() csp_resolve_recording(5, 'runway'), ...
            'csp_resolve_recording:badSpec'));

    %% parameter identity
    p1 = csp_params_dataset();
    p2 = csp_params_dataset();
    checks{end+1} = local_check('params_id is stable', ...
        strcmp(csp_params_id(p1), csp_params_id(p2)));

    p3 = csp_params_dataset('spike_count_bin_size', 0.02);
    checks{end+1} = local_check('params_id changes with a parameter', ...
        ~strcmp(csp_params_id(p1), csp_params_id(p3)));

    report = struct2table(vertcat(checks{:}));

    fprintf('\n=== csp_test_registry ===\n');
    disp(report);
    nFail = sum(~report.passed);
    if nFail == 0
        fprintf('PASS: %d/%d checks.\n', height(report), height(report));
    else
        fprintf(2, 'FAIL: %d/%d checks failed.\n', nFail, height(report));
    end
end

%% LOCAL_CHECK One row of the check report: name and boolean pass/fail.
function row = local_check(name, passed)
    row = struct('check', name, 'passed', logical(passed));
end

%% LOCAL_THROWS True if calling fn() throws exactly the expected error identifier.
function tf = local_throws(fn, expectedId)
    tf = false;
    try
        fn();
    catch err
        tf = strcmp(err.identifier, expectedId);
    end
end

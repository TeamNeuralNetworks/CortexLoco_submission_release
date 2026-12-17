%% CSP_TEST_RUN_HYGIENE Regression checks for csp_begin_run's label-scoped, permanence-aware pruning.
%
%   report = csp_test_run_hygiene()
%
% csp_begin_run's pruning used to scan every run folder under runsRoot
% regardless of label: an unrelated one-off call's ordinary keep=2 default
% once deleted named batch runs (csp_run_onset_batch/csp_run_kinematics_batch,
% created with keep=Inf) simply for being the oldest folders on disk. The fix
% has two independent parts, and this file locks both down: pruning only ever
% considers folders sharing the CURRENT call's own label, and a folder whose
% own manifest declares keep=Inf is never deleted regardless of what a later
% call's keep happens to be -- even a same-label call that forgets to pass
% keep=Inf on a rerun.
%
% Runs entirely against a throwaway temp directory via the CSP_RUNS_ROOT
% override csp_paths() already supports, so this never touches the project's
% real runs/ tree. Every CSP_*_ROOT env var this touches is captured up front
% and restored via onCleanup, so a failed assertion still leaves the session's
% path state exactly as it found it.
%
% Author: Charlotte Bichara, Antoine Valera

function report = csp_test_run_hygiene()
    origEnv = local_capture_env();
    restoreEnv = onCleanup(@() local_restore_env(origEnv)); %#ok<NASGU>

    tempRoot = fullfile(tempdir, sprintf('csp_test_run_hygiene_%s', ...
        char(datetime('now', 'Format', 'yyyyMMdd_HHmmssSSS'))));
    mkdir(tempRoot);
    cleanupTempRoot = onCleanup(@() local_rmdir_if_exists(tempRoot)); %#ok<NASGU>
    setenv('CSP_RUNS_ROOT', tempRoot);
    clear csp_paths

    checks = {};

    %% build a small history of runs across two labels plus one unlabeled run,
    %% spaced a second apart so each gets its own timestamp-keyed folder
    permanentRun = csp_begin_run('label', 'batchA', 'keep', Inf);
    pause(1.1);
    diagRunOld = csp_begin_run('label', 'diag', 'keep', 1);
    pause(1.1);
    diagRunNew = csp_begin_run('label', 'diag', 'keep', 1);

    checks{end+1} = local_check( ...
        'pruning stays scoped to the caller''s own label (diag prune leaves batchA alone)', ...
        isfolder(permanentRun.run_dir) && ~isfolder(diagRunOld.run_dir) && isfolder(diagRunNew.run_dir));

    pause(1.1);
    %% a same-label rerun that forgets keep=Inf must not evict the permanent run
    batchARerun = csp_begin_run('label', 'batchA', 'keep', 1);
    checks{end+1} = local_check( ...
        'a keep=Inf run survives a same-label rerun that passes keep=1', ...
        isfolder(permanentRun.run_dir) && isfolder(batchARerun.run_dir));

    pause(1.1);
    %% unlabeled runs form their own scope too, distinct from every label above
    unlabeledOld = csp_begin_run('keep', 1);
    pause(1.1);
    unlabeledNew = csp_begin_run('keep', 1);
    checks{end+1} = local_check( ...
        'unlabeled runs prune each other without touching any labelled run', ...
        ~isfolder(unlabeledOld.run_dir) && isfolder(unlabeledNew.run_dir) && ...
        isfolder(permanentRun.run_dir) && isfolder(batchARerun.run_dir) && isfolder(diagRunNew.run_dir));

    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_run_hygiene ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_run_hygiene:failed', '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_CAPTURE_ENV Snapshot of every CSP_*_ROOT env var csp_begin_run touches.
function orig = local_capture_env()
    names = {'CSP_RUNS_ROOT', 'CSP_RESULTS_ROOT', 'CSP_FIGURES_ROOT', 'CSP_TABLES_ROOT'};
    orig = struct();
    for i = 1:numel(names)
        orig.(names{i}) = getenv(names{i});
    end
end

%% LOCAL_RESTORE_ENV Put every captured env var back and bust csp_paths' cache.
function local_restore_env(orig)
    names = fieldnames(orig);
    for i = 1:numel(names)
        setenv(names{i}, orig.(names{i}));
    end
    clear csp_paths
end

%% LOCAL_RMDIR_IF_EXISTS Best-effort cleanup of this test's own throwaway temp root.
function local_rmdir_if_exists(dirPath)
    if isfolder(dirPath)
        rmdir(dirPath, 's');
    end
end

%% LOCAL_CHECK One row of the check report: name and boolean pass/fail.
function check = local_check(name, passed)
    check = struct('check', string(name), 'passed', logical(passed));
end

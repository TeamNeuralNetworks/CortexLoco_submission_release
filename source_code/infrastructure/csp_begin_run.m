%% CSP_BEGIN_RUN Start a new timestamped run: redirect results/figures/tables into it.
%
%   info = csp_begin_run()
%   info = csp_begin_run('label', 'pls2_null_n200', 'meta', struct('n_shuffle', 200))
%   info = csp_begin_run('keep', 2)
%
% Every write for the rest of the session (csp_write_results, csp_save_figure,
% csp_export_summary_tables, csp_augment_reference_table,
% csp_export_global_model_table) lands under
% <outputRoot>/runs/<run_id>/{data,figures,tables} instead of the bare roots,
% via the same CSP_RESULTS_ROOT / CSP_FIGURES_ROOT / CSP_TABLES_ROOT overrides
% csp_paths() already supports. There is exactly one live copy of a run's
% output: the run folder itself, never a working tree plus a separately
% archived duplicate. csp_run_onset_batch and csp_run_kinematics_batch
% (csp_run_analysis_set) are built on exactly this: one csp_begin_run call
% per batch invocation, so "here's the run from yesterday" is one
% self-contained, shareable folder.
%
% Run folders beyond the most recent 'keep' (default 2, including the one just
% started) are deleted, so both disk usage and the number of folders to search
% stay bounded. csp_run_onset_batch/csp_run_kinematics_batch pass 'keep', Inf
% instead -- see CLAUDE.md's "Run hygiene" section for why, and for the
% cleanup responsibility that shifts onto the caller as a result.
%
% Pruning is scoped to runs sharing THIS call's own label -- an unlabeled call
% only ever prunes other unlabeled runs -- and any run folder whose own
% manifest declares keep=Inf is never deleted, no matter what a later,
% differently-labelled or differently-configured call's own keep happens to
% be. Both exist because pruning used to be global across every run folder in
% runsRoot regardless of label: a one-off diagnostic call's default keep=2
% once deleted unrelated named batch runs (created with keep=Inf) simply for
% being old. Scoping by label is the primary fix; the manifest marker is
% defence in depth for a keep=Inf caller that forgets to pass it on a rerun.
%
% OPTIONS
%   'label'  optional short tag appended to the run_id
%   'meta'   struct of run settings, written into the run's manifest.txt
%   'keep'   how many most-recent runs to retain, including this one (default 2)
%
% OUTPUT
%   info.run_id, info.run_dir, info.results_root, info.figures_root, info.tables_root
%
% Author: Charlotte Bichara, Antoine Valera

function info = csp_begin_run(varargin)
    opts = csp_parse_options(struct('label', '', 'meta', struct(), 'keep', 2), ...
        'csp_begin_run', varargin);

    basePaths = csp_paths();
    % Sanitized once and reused for both the folder name and the label pruning
    % matches against below, so the two can never drift apart.
    sanitizedLabel = '';
    if ~isempty(opts.label)
        sanitizedLabel = matlab.lang.makeValidName(opts.label);
    end
    runId = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
    if ~isempty(sanitizedLabel)
        runId = sprintf('%s_%s', runId, sanitizedLabel);
    end
    runDir = fullfile(basePaths.runsRoot, runId);
    if isfolder(runDir)
        error('csp_begin_run:exists', 'Run folder already exists: %s', runDir);
    end

    resultsRoot = fullfile(runDir, 'data');
    figuresRoot = fullfile(runDir, 'figures');
    tablesRoot  = fullfile(runDir, 'tables');
    mkdir(resultsRoot);
    mkdir(figuresRoot);
    mkdir(tablesRoot);

    setenv('CSP_RESULTS_ROOT', resultsRoot);
    setenv('CSP_FIGURES_ROOT', figuresRoot);
    setenv('CSP_TABLES_ROOT', tablesRoot);
    clear csp_paths

    local_write_manifest(runDir, opts.meta, sanitizedLabel, opts.keep);
    local_prune_runs(basePaths.runsRoot, opts.keep, sanitizedLabel);

    info = struct('run_id', runId, 'run_dir', runDir, 'results_root', resultsRoot, ...
        'figures_root', figuresRoot, 'tables_root', tablesRoot);
    fprintf('csp_begin_run: %s\n', runDir);
end

%% LOCAL_WRITE_MANIFEST Human-readable record of what this run is, written up front.
% Written before any analysis runs, not after, so it identifies an in-progress
% or crashed run just as well as a completed one. 'label' and 'keep' are
% written as their own top-level lines (not folded into '--- run settings
% ---', which is only ever the caller's own meta struct) so a LATER,
% unrelated csp_begin_run call can read this run's own keep value back
% without guessing -- see local_is_protected.
function local_write_manifest(runDir, meta, label, keep)
    [sha, dirty] = local_git_state();
    fid = fopen(fullfile(runDir, 'manifest.txt'), 'w');
    closeFile = onCleanup(@() fclose(fid)); %#ok<NASGU>
    fprintf(fid, 'started: %s\n', char(datetime('now', ...
        'Format', 'yyyy-MM-dd''T''HH:mm:ssXXX', 'TimeZone', 'local')));
    fprintf(fid, 'git_sha: %s\n', sha);
    fprintf(fid, 'git_dirty: %d\n', dirty);
    fprintf(fid, 'label: %s\n', label);
    fprintf(fid, 'keep: %s\n', local_value_string(keep));
    fields = fieldnames(meta);
    if ~isempty(fields)
        fprintf(fid, '--- run settings ---\n');
        for i = 1:numel(fields)
            fprintf(fid, '%s: %s\n', fields{i}, local_value_string(meta.(fields{i})));
        end
    end
end

%% LOCAL_PRUNE_RUNS Delete stale run folders sharing THIS call's label, except the most recent KEEP and any marked permanent.
% Names are timestamp-prefixed, so a plain string sort is a chronological
% sort. Scoping to LABEL first is what stops an unrelated one-off call (e.g. a
% diagnostic script with its own label, or none) from ever even considering a
% named batch run's folder for deletion -- it used to scan every run folder in
% runsRoot regardless of label, which once deleted onset/kinematics batch
% runs (created with keep=Inf) via a completely unrelated call's ordinary
% keep=2 default. local_is_protected is the second, independent line of
% defence: even among same-label folders, one whose own manifest says
% keep=Inf is skipped outright, so a same-label caller that forgets to pass
% keep=Inf on a rerun still can't evict an earlier permanent run of that kind.
function local_prune_runs(runsRoot, keep, label)
    if ~isfolder(runsRoot); return; end
    entries = dir(runsRoot);
    entries = entries([entries.isdir] & ~startsWith({entries.name}, '.'));
    names = sort({entries.name});

    sameLabel = names(cellfun(@(n) strcmp(local_folder_label(n), label), names));
    protectedMask = cellfun(@(n) local_is_protected(fullfile(runsRoot, n)), sameLabel);
    prunable = sameLabel(~protectedMask);

    stale = prunable(1:max(0, numel(prunable) - keep));
    for i = 1:numel(stale)
        rmdir(fullfile(runsRoot, stale{i}), 's');
        fprintf('csp_begin_run: pruned old run %s\n', stale{i});
    end
end

%% LOCAL_FOLDER_LABEL The label a run_id folder name encodes, decoded from its fixed 'yyyyMMdd_HHmmss[_label]' shape.
function label = local_folder_label(name)
    if numel(name) > 15 && name(16) == '_'
        label = name(17:end);
    else
        label = '';
    end
end

%% LOCAL_IS_PROTECTED True when a run folder's own manifest declares keep=Inf.
% Read from the folder being considered for deletion, not from the current
% call's own opts -- permanence is a property of the run that asked for it,
% not of whichever call happens to be pruning right now.
function tf = local_is_protected(runDir)
    tf = false;
    manifestPath = fullfile(runDir, 'manifest.txt');
    if ~isfile(manifestPath)
        return
    end
    text = fileread(manifestPath);
    m = regexp(text, '^keep:\s*(\S+)\s*$', 'once', 'tokens', 'lineanchors');
    if isempty(m)
        return
    end
    tf = strcmpi(m{1}, 'Inf');
end

%% LOCAL_VALUE_STRING A readable one-line rendering of a manifest field's value.
function s = local_value_string(value)
    if ischar(value) || (isstring(value) && isscalar(value))
        s = char(value);
    elseif iscellstr(value) || (isstring(value) && ~isscalar(value)) %#ok<ISCLSTR>
        s = strjoin(cellstr(value), ', ');
    elseif islogical(value) || isnumeric(value)
        s = mat2str(value);
    else
        s = sprintf('<%s>', class(value));
    end
end

%% LOCAL_GIT_STATE The working tree's HEAD sha and dirty flag, empty/false if not a git repo.
function [sha, dirty] = local_git_state()
    sha = '';
    dirty = false;
    p = csp_paths();
    oldDir = pwd;
    try
        cd(p.projectRoot);
        [status, out] = system('git rev-parse HEAD');
        if status == 0
            sha = strtrim(out);
        end
        [status, out] = system('git status --porcelain');
        if status == 0
            dirty = ~isempty(strtrim(out));
        end
    catch
        % Not a git repo, or git unavailable. Leave the defaults.
    end
    cd(oldDir);
end

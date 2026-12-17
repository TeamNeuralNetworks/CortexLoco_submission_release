%% CSP_PATHS Resolved roots for every data layer.
%
%   p = csp_paths()
%
% Reads config/csp_paths.ini. Every layer derives from data_root unless
% explicitly overridden, so relocating the publication package is a one-line
% change.
%
% LAYER BOUNDARIES (enforced by tests/csp_test_layer_invariants.m)
%   p.sourceRoot    read-only. Only source_data_ingestion/ may read it.
%   p.datasetsRoot  <outputRoot>/data/datasets; extraction/preparation output.
%   p.outputRoot    single umbrella for every generated analysis output.
%   p.resultsRoot   <outputRoot>/data/analyses; analysis artifacts.
%   p.figuresRoot   <outputRoot>/figures; disposable rendered output.
%   p.tablesRoot    <outputRoot>/tables; exported result tables.
%   p.runsRoot      <outputRoot>/runs; csp_begin_run redirects resultsRoot,
%                   figuresRoot and tablesRoot under runs/<run_id>/ for the
%                   rest of the session, so a run's output lives in exactly
%                   one timestamped place -- never a bare tree plus a copy.
%
% The `csp_` prefix stands for Cortico-Spinal Project. Because this codebase
% deliberately avoids MATLAB namespace folders (+foo), the prefix is what keeps
% these function names unique on the path.
%
% Author: Charlotte Bichara, Antoine Valera

function p = csp_paths()
    %% return the cached struct on every call after the first
    % Re-reading and re-resolving the ini file on every call would be wasteful
    % since none of this changes within a session.
    persistent cached
    if ~isempty(cached)
        p = cached;
        return
    end

    %% resolve the project root and read the ini overrides
    projectRoot = local_project_root();
    ini = local_read_ini(fullfile(projectRoot, 'config', 'csp_paths.ini'));

    %% project-relative roots, not overridable
    p = struct();
    p.projectRoot = projectRoot;
    p.configRoot  = fullfile(projectRoot, 'config');
    p.sourceCodeRoot = fullfile(projectRoot, 'source_code');

    %% data roots, overridable via the ini file
    p.dataRoot = local_get(ini, 'data_root', 'D:\data_package');

    p.sourceRoot    = local_get(ini, 'source_root',    fullfile(p.dataRoot, 'source'));
    p.manifestsRoot = local_get(ini, 'manifests_root', fullfile(p.dataRoot, 'manifests'));

    % All generated outputs live under one root. Individual overrides remain
    % available for unusual deployments, but the default can no longer scatter
    % figures into the repository while numerical results go to the data package.
    p.outputRoot = local_get(ini, 'output_root', fullfile(p.dataRoot, 'results'));
    p.outputRoot = local_env_override('CSP_OUTPUT_ROOT', p.outputRoot);
    p.datasetsRoot = local_get(ini, 'datasets_root', ...
        fullfile(p.outputRoot, 'data', 'datasets'));
    p.resultsRoot = local_get(ini, 'results_root', ...
        fullfile(p.outputRoot, 'data', 'analyses'));
    p.figuresRoot = local_get(ini, 'figures_root', fullfile(p.outputRoot, 'figures'));
    p.tablesRoot = local_get(ini, 'tables_root', fullfile(p.outputRoot, 'tables'));
    p.runsRoot = local_get(ini, 'runs_root', fullfile(p.outputRoot, 'runs'));
    p.runsRoot = local_env_override('CSP_RUNS_ROOT', p.runsRoot);

    % Batch runs may isolate disposable outputs without editing the tracked path
    % configuration. Inputs deliberately remain canonical. csp_begin_run sets
    % these three to point inside runs/<run_id>/ for the rest of the session.
    p.resultsRoot = local_env_override('CSP_RESULTS_ROOT', p.resultsRoot);
    p.figuresRoot = local_env_override('CSP_FIGURES_ROOT', p.figuresRoot);
    p.tablesRoot = local_env_override('CSP_TABLES_ROOT', p.tablesRoot);

    p.recordingsRoot = fullfile(p.sourceRoot, 'recordings');

    %% vendored third-party dependencies
    p.externalRoot      = local_get(ini, 'external_dependencies_root', ...
        fullfile(projectRoot, 'external'));
    p.spikesRepoRoot    = fullfile(p.externalRoot, 'spikes');
    p.npyMatlabRepoRoot = fullfile(p.externalRoot, 'npy-matlab');

    cached = p;
end

%% LOCAL_ENV_OVERRIDE An environment variable's value, or the default if unset.
function value = local_env_override(name, defaultValue)
    value = getenv(name);
    if isempty(value); value = defaultValue; end
end

%% LOCAL_PROJECT_ROOT The repo root, derived from this file's own location.
function root = local_project_root()
    here = fileparts(mfilename('fullpath'));   % <root>/source_code/infrastructure
    root = fileparts(fileparts(here));
end

%% LOCAL_READ_INI Parse a simple key=value .ini file into a struct, section headers ignored.
function ini = local_read_ini(iniPath)
    ini = struct();
    if ~isfile(iniPath)
        return
    end
    lines = regexp(fileread(iniPath), '\r\n|\n|\r', 'split');
    for i = 1:numel(lines)
        line = strtrim(lines{i});
        if isempty(line) || any(startsWith(line, {'#', ';'})) ...
                || (startsWith(line, '[') && endsWith(line, ']'))
            continue
        end
        sep = strfind(line, '=');
        if isempty(sep); continue; end
        key = strtrim(line(1:sep(1)-1));
        val = local_strip_quotes(strtrim(line(sep(1)+1:end)));
        if ~isempty(key)
            ini.(matlab.lang.makeValidName(key)) = val;
        end
    end
end

%% LOCAL_GET An ini value by key, or the default if absent/empty.
function val = local_get(ini, key, defaultValue)
    field = matlab.lang.makeValidName(key);
    if isfield(ini, field) && ~isempty(ini.(field))
        val = ini.(field);
    else
        val = defaultValue;
    end
end

%% LOCAL_STRIP_QUOTES Remove a matching pair of surrounding quotes, if present.
function s = local_strip_quotes(s)
    if numel(s) >= 2 && ((s(1) == '''' && s(end) == '''') || (s(1) == '"' && s(end) == '"'))
        s = s(2:end-1);
    end
end

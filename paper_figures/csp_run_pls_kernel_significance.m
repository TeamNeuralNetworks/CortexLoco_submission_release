%% CSP_RUN_PLS_KERNEL_SIGNIFICANCE Draw and save the PLS-vs-event-kernel significance comparison.
%
%   outPath = csp_run_pls_kernel_significance()
%   outPath = csp_run_pls_kernel_significance('close', false)
%   outPath = csp_run_pls_kernel_significance('behaviour_set', 'kinematics')
%
% Loads one explicit PLS results_root and one explicit event-kernel
% results_root when supplied; otherwise auto-discovery is allowed only when it
% is unambiguous. Dataset coverage is strict: every requested dataset must be
% present on both sides, or the function errors rather than silently
% intersecting the two sets.
%
% Both sides must fit the same channels: the onset kernel against the onset
% PLS ('behaviour_set' 'onset', the default), or the kinematics kernel against
% the kinematics PLS ('kinematics'). Pairing across behaviour sets would
% compare unrelated channels, so a mismatch is an error. Auto-discovery only
% considers runs of the requested behaviour_set.
%
% Not dispatched through csp_make_all_figures, same reason as
% csp_run_kinematic_onset_correlation.m: this reads across two run folders
% rather than one dataset-scoped Results artifact.
%
% Saved directly under runs/ (root='runs' on csp_save_figure): it is a
% cross-run view, not one run's own artifact.
%
% OPTIONS
%   'style'                csp_figure_style() struct (default csp_figure_style())
%   'close'                true to close the figure after saving (default true)
%   'datasets'             dataset subset to compare (default 'all')
%   'behaviour_set'        'onset' (default) or 'kinematics'
%   'pls_results_root'     explicit results_root for the PLS side
%   'kernel_results_root'  explicit results_root for the event-kernel side
%
% The onset figure is fig05s2e_pls_kernel_significance_agreement; the
% kinematics one carries a _kinematics suffix, so the two never overwrite.
%
% Author: Antoine Valera

function outPath = csp_run_pls_kernel_significance(varargin)
    opts = csp_parse_options(struct( ...
        'style', csp_figure_style(), 'close', true, 'datasets', 'all', ...
        'behaviour_set', 'onset', 'pls_results_root', '', 'kernel_results_root', ''), ...
        'csp_run_pls_kernel_significance', varargin);
    behaviourSet = validatestring(opts.behaviour_set, {'onset', 'kinematics'}, ...
        'csp_run_pls_kernel_significance', 'behaviour_set');

    %% find the two runs, among those of the requested behaviour set only
    p = csp_paths();
    plsResultsRoot = local_resolve_results_root(opts.pls_results_root, p.runsRoot, ...
        'pls', 'pls_results_root', behaviourSet);
    kernelResultsRoot = local_resolve_results_root(opts.kernel_results_root, p.runsRoot, ...
        'event_kernel', 'kernel_results_root', behaviourSet);
    fprintf('csp_run_pls_kernel_significance: pls <- %s\n', plsResultsRoot);
    fprintf('csp_run_pls_kernel_significance: event_kernel <- %s\n', kernelResultsRoot);

    datasets = csp_resolve_datasets(opts.datasets);

    plsList = cell(1, numel(datasets));
    kernelList = cell(1, numel(datasets));
    for i = 1:numel(datasets)
        plsList{i} = csp_load_artifact( ...
            local_results_path(plsResultsRoot, 'pls', datasets{i}), csp_results_schema('pls'));
        kernelList{i} = csp_load_artifact( ...
            local_results_path(kernelResultsRoot, 'event_kernel', datasets{i}), ...
            csp_results_schema('event_kernel'));
        local_require_behaviours(plsList{i}, kernelList{i}, datasets{i}, behaviourSet);
    end

    %% draw and save, one file name per behaviour set
    figHandle = csp_fig_pls_kernel_significance(plsList, kernelList, opts.style);
    figureName = 'fig05s2e_pls_kernel_significance_agreement';
    if strcmp(behaviourSet, 'kinematics')
        figureName = [figureName, '_kinematics'];
    end
    outPath = csp_save_figure(figHandle, figureName, 'root', 'runs', 'style', opts.style);
    if opts.close
        close(figHandle);
    end
end

%% LOCAL_RESOLVE_RESULTS_ROOT One explicit results_root, or the only run of this behaviour set that provides it.
function resultsRoot = local_resolve_results_root(explicitRoot, runsRoot, analysisType, optionName, behaviourSet)
    if ~isempty(explicitRoot)
        resultsRoot = char(explicitRoot);
        if ~isfolder(fullfile(resultsRoot, analysisType))
            error('csp_run_pls_kernel_significance:badResultsRoot', ...
                'Requested %s has no %s folder: %s', ...
                optionName, analysisType, resultsRoot);
        end
        return
    end

    entries = dir(runsRoot);
    entries = entries([entries.isdir] & ~startsWith({entries.name}, '.'));
    matches = cell(1, 0);
    for i = 1:numel(entries)
        candidate = fullfile(runsRoot, entries(i).name);
        if isfolder(fullfile(candidate, 'data', analysisType)) && ...
                strcmp(local_manifest_field(candidate, 'behaviour_set'), behaviourSet)
            matches{end+1} = fullfile(candidate, 'data'); %#ok<AGROW>
        end
    end
    if isempty(matches)
        error('csp_run_pls_kernel_significance:noRun', ...
            ['No run under %s has behaviour_set=%s and a data/%s folder. ' ...
             'Run that behaviour set''s ''%s'' analysis first.'], ...
            runsRoot, behaviourSet, analysisType, analysisType);
    end
    if numel(matches) > 1
        error('csp_run_pls_kernel_significance:ambiguousRun', ...
            ['Multiple %s runs provide %s results. Pass ''%s'' explicitly:\n  %s'], ...
            behaviourSet, analysisType, optionName, strjoin(matches, '\n  '));
    end
    resultsRoot = matches{1};
end

%% LOCAL_MANIFEST_FIELD One 'key: value' line from a run's manifest.txt, or '' if absent.
function value = local_manifest_field(runDir, key)
    value = '';
    manifestPath = fullfile(runDir, 'manifest.txt');
    if ~isfile(manifestPath); return; end
    lines = regexp(fileread(manifestPath), '\r\n|\n|\r', 'split');
    prefix = [key, ': '];
    for i = 1:numel(lines)
        if startsWith(lines{i}, prefix)
            value = strtrim(extractAfter(lines{i}, prefix));
            return
        end
    end
end

%% LOCAL_RESULTS_PATH The unique results.mat under <resultsRoot>/<analysisType>/<dataset>/<params_id>/.
function resultsPath = local_results_path(resultsRoot, analysisType, dataset)
    matches = dir(fullfile(resultsRoot, analysisType, dataset, '*', 'results.mat'));
    if isempty(matches)
        error('csp_run_pls_kernel_significance:noResults', ...
            'No results.mat under %s.', fullfile(resultsRoot, analysisType, dataset));
    end
    if numel(matches) > 1
        paths = cellfun(@(f, n) fullfile(f, n), {matches.folder}, {matches.name}, ...
            'UniformOutput', false);
        error('csp_run_pls_kernel_significance:ambiguousResults', ...
            ['Multiple %s results exist for %s. Expected exactly one params_id:\n  %s'], ...
            analysisType, dataset, strjoin(paths, '\n  '));
    end
    resultsPath = fullfile(matches(1).folder, matches(1).name);
end

%% LOCAL_REQUIRE_BEHAVIOURS Fail loudly if either side fits other channels than the other, or than the behaviour set.
function local_require_behaviours(pls, kernel, datasetId, behaviourSet)
    %% both sides must fit exactly the same channels
    if ~isequal(sort(cellstr(pls.behaviours)), sort(cellstr(kernel.behaviours)))
        error('csp_run_pls_kernel_significance:wrongBehaviourSet', ...
            'PLS and event-kernel results for %s fit different channels ({%s} vs {%s}).', ...
            datasetId, strjoin(cellstr(pls.behaviours), ', '), strjoin(cellstr(kernel.behaviours), ', '));
    end

    %% ...and they must be the requested set's channels
    onsetEvents = sort({'L stance', 'L swing', 'R stance', 'R swing'});
    isOnset = isequal(sort(cellstr(pls.behaviours)), onsetEvents);
    if isOnset ~= strcmp(behaviourSet, 'onset')
        error('csp_run_pls_kernel_significance:wrongBehaviourSet', ...
            'Results for %s are not %s outputs.', datasetId, behaviourSet);
    end
end

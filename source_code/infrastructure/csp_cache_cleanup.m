%% CSP_CACHE_CLEANUP Delete generated caches so the next run recomputes from scratch.
%
%   csp_cache_cleanup()
%   csp_cache_cleanup('target', 'analyses')                          % default
%   csp_cache_cleanup('target', 'analyses', 'analysis_type', 'psth')
%   csp_cache_cleanup('target', 'analyses', 'dataset_id', 'm0022_s01_runway')
%   csp_cache_cleanup('target', {'analyses', 'datasets'})
%   csp_cache_cleanup('dry_run', true)
%
% Results are content-addressed by params_id (see csp_params_id), not by code
% version, so fixing a bug in an analysis does not invalidate the artifacts a
% previous, buggy run already wrote at that same path -- the next run silently
% overwrites them, but only once it actually runs. This function is the manual
% "actually invalidate it now" step, for use right after a fix like that.
%
% OPTIONS
%   'target'         one of, or a cell array of, 'analyses' (results.mat +
%                    results_long.tsv under resultsRoot, default), 'datasets'
%                    (extracted Dataset artifacts -- expensive to rebuild, not
%                    included by default), 'tables' or 'figures'
%   'analysis_type'  restrict 'analyses' to one subfolder, e.g. 'psth'
%                    ('' = every analysis type, the default)
%   'dataset_id'     restrict to one dataset_id, e.g. 'm0022_s01_runway'
%                    ('' = every dataset, the default). Applies to 'analyses'
%                    and 'datasets'; 'tables' and 'figures' are not organised
%                    by dataset_id, so this filter does not apply to them.
%   'dry_run'        true to list what would be removed without removing it
%                    (default false)
%
% Author: Charlotte Bichara, Antoine Valera

function csp_cache_cleanup(varargin)
    opts = csp_parse_options(struct('target', {{'analyses'}}, 'analysis_type', '', ...
        'dataset_id', '', 'dry_run', false), 'csp_cache_cleanup', varargin);

    %% validate the requested targets
    targets = cellstr(opts.target);
    validTargets = {'analyses', 'datasets', 'tables', 'figures'};
    bad = targets(~ismember(targets, validTargets));
    if ~isempty(bad)
        error('csp_cache_cleanup:badTarget', ...
            'Unknown target(s) %s. Valid targets: %s.', ...
            strjoin(bad, ', '), strjoin(validTargets, ', '));
    end

    %% collect every path each requested target's filters resolve to
    p = csp_paths();
    removed = {};
    for i = 1:numel(targets)
        removed = [removed, local_matching_entries(targets{i}, p, opts)]; %#ok<AGROW>
    end

    %% delete (or just report, for a dry run), then summarise
    for i = 1:numel(removed)
        if ~opts.dry_run
            if isfolder(removed{i})
                rmdir(removed{i}, 's');
            elseif isfile(removed{i})
                delete(removed{i});
            end
        end
    end

    if opts.dry_run
        fprintf('csp_cache_cleanup: DRY RUN -- %d path(s) would be removed:\n', numel(removed));
    else
        fprintf('csp_cache_cleanup: removed %d path(s):\n', numel(removed));
    end
    for i = 1:numel(removed)
        fprintf('  %s\n', removed{i});
    end
end

%% LOCAL_MATCHING_ENTRIES Top-level paths one target's filters resolve to.
function entries = local_matching_entries(target, p, opts)
    switch target
        case 'analyses'
            entries = local_analyses_entries(p.resultsRoot, opts);
        case 'datasets'
            entries = local_id_filtered_entries(p.datasetsRoot, opts.dataset_id);
        case 'tables'
            entries = local_all_entries(p.tablesRoot);
        case 'figures'
            entries = local_all_entries(p.figuresRoot);
    end
end

%% LOCAL_ANALYSES_ENTRIES resultsRoot entries after the analysis_type/dataset_id filters.
function entries = local_analyses_entries(resultsRoot, opts)
    if ~isfolder(resultsRoot)
        entries = {};
        return
    end
    analysisDirs = local_all_dirs(resultsRoot);
    if ~isempty(opts.analysis_type)
        analysisDirs = analysisDirs(strcmp(local_basenames(analysisDirs), opts.analysis_type));
    end

    if isempty(opts.dataset_id)
        entries = analysisDirs;
        % A bare csp_cache_cleanup() also clears top-level files such as
        % batch_report.mat, but only when no filter narrowed the sweep.
        if isempty(opts.analysis_type)
            entries = [entries, local_all_files(resultsRoot)];
        end
        return
    end

    entries = {};
    for i = 1:numel(analysisDirs)
        candidate = fullfile(analysisDirs{i}, opts.dataset_id);
        if isfolder(candidate)
            entries{end+1} = candidate; %#ok<AGROW>
        end
    end
end

%% LOCAL_ID_FILTERED_ENTRIES root entries, or just the one matching dataset_id.
function entries = local_id_filtered_entries(root, datasetId)
    if ~isfolder(root)
        entries = {};
        return
    end
    if isempty(datasetId)
        entries = local_all_entries(root);
        return
    end
    candidate = fullfile(root, datasetId);
    entries = {};
    if isfolder(candidate)
        entries = {candidate};
    end
end

%% LOCAL_ALL_ENTRIES Every direct child (folder or file) of root.
function entries = local_all_entries(root)
    if ~isfolder(root)
        entries = {};
        return
    end
    entries = [local_all_dirs(root), local_all_files(root)];
end

%% LOCAL_ALL_DIRS Every direct subfolder of root, full paths.
function dirs = local_all_dirs(root)
    listing = dir(root);
    listing = listing([listing.isdir] & ~startsWith({listing.name}, '.'));
    dirs = fullfile(root, {listing.name});
end

%% LOCAL_ALL_FILES Every direct file of root, full paths.
function files = local_all_files(root)
    listing = dir(root);
    listing = listing(~[listing.isdir]);
    files = fullfile(root, {listing.name});
end

%% LOCAL_BASENAMES Final path component of each entry in a cell array of paths.
function names = local_basenames(paths)
    names = cell(size(paths));
    for i = 1:numel(paths)
        [~, name, ext] = fileparts(paths{i});
        names{i} = [name, ext];
    end
end

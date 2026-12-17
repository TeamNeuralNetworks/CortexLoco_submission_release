%% CSP_MAKE_ALL_FIGURES Regenerate every paper figure from Results artifacts.
%
%   csp_make_all_figures()
%   csp_make_all_figures('only', {'fig05d_pls_preferred_lag_map'})
%   csp_make_all_figures('params_id', 'pls_47156b9f')
%   csp_make_all_figures('style', csp_figure_style('font_size', 9))
%
% Reads csp_paper_manifest(), loads the named Results artifacts, and calls each
% panel's draw function. It never fits a model, never runs a shuffle and never
% reads source/ -- DMP validation rules 3 and 4.
%
% If a required artifact is missing this FAILS and names it, rather than quietly
% recomputing. Recomputing is a separate, deliberate step: run the analysis (or
% csp_demo_all), then run this.
%
% Rows with scope 'per_dataset' produce one figure per dataset, written into a
% subfolder named after it. Rows with scope 'group' produce one figure from all
% of them.
%
% OPTIONS
%   'only'       cellstr of figure_ids to draw. Matches BY NAME across every
%                row that shares it -- several figures reuse one figure_id
%                for both a 'per_dataset' row and per-condition 'group' rows,
%                so 'only' cannot select just one of those instances. Fine for
%                an interactive "show me this figure" call; csp_run_analysis_set
%                itself uses 'rows' instead, for exactly this reason.
%   'rows'       numeric indices into csp_paper_manifest()'s own row order --
%                selects those exact rows, with no by-name re-expansion. Use
%                this when the caller already computed which SPECIFIC row
%                instances are drawable (e.g. csp_run_analysis_set's
%                local_drawable, which must be able to keep a 'per_dataset'
%                row while skipping a same-named 'group' row whose condition
%                is not fully computed). Mutually exclusive with 'only'.
%   'datasets'   restrict every row to these dataset_ids, overriding the
%                manifest. Use it to draw figures for a partial sweep.
%   'params_id'  which stored run to read. A struct keyed by analysis --
%                struct('pls', 'pls_ab12', 'psth', 'psth_cd34') -- because the
%                two analyses hash their own parameters and never share an id.
%                A bare char is accepted and applied to every analysis, which is
%                only correct if you really do mean the same directory name.
%                Omitted, each dataset's single stored run is used, and it is an
%                error if there is more than one.
%   'style'      csp_figure_style struct
%   'close'      close each figure after saving (default true)
%   'formats'    export extensions, e.g. {'pdf'} or {'png'} (default {'pdf'})
%   'output_subdir' optional batch folder under figures/, preserving an older
%                export while writing a separately parameterized pass
%
% Author: Charlotte Bichara, Antoine Valera

function outPaths = csp_make_all_figures(varargin)
    opts = local_parse(varargin{:});

    M = csp_paper_manifest();
    if isempty(M)
        fprintf('csp_make_all_figures: the paper manifest is empty.\n');
        outPaths = {};
        return
    end

    if ~isempty(opts.only) && ~isempty(opts.rows)
        error('csp_make_all_figures:conflictingSelection', ...
            '''only'' and ''rows'' are mutually exclusive ways to select manifest rows.');
    elseif ~isempty(opts.rows)
        if any(opts.rows < 1 | opts.rows > numel(M))
            error('csp_make_all_figures:badRow', ...
                '''rows'' must index into csp_paper_manifest()''s %d rows.', numel(M));
        end
        M = M(opts.rows);
    elseif ~isempty(opts.only)
        M = M(ismember({M.figure_id}, opts.only));
        if isempty(M)
            error('csp_make_all_figures:noMatch', ...
                'No manifest row matches %s.', strjoin(opts.only, ', '));
        end
    end

    %% draw every manifest row: one figure per dataset, or one pooled figure
    outPaths = {};
    for i = 1:numel(M)
        entry = M(i);
        datasetIds = local_resolve_datasets(entry, opts);

        switch entry.scope
            case 'per_dataset'
                for d = 1:numel(datasetIds)
                    results = local_load_one(entry, datasetIds{d}, opts);
                    outPaths{end+1} = local_draw_and_save(entry.draw_fn, ...
                        {results, opts.style}, entry.figure_id, ...
                        local_output_subdir(opts, datasetIds{d}), opts.style, ...
                        opts.close, opts.formats); %#ok<AGROW>
                end

            case 'group'
                loaded = cell(1, numel(datasetIds));
                for d = 1:numel(datasetIds)
                    loaded{d} = local_load_one(entry, datasetIds{d}, opts);
                end
                drawArgs = {loaded, opts.style};
                % A row may name a second analysis to join in (e.g. the group
                % pie also wants the PSTH/PLS comparison, not just PLS, to
                % show the intersection). Same datasets, same unpinned/pinned
                % resolution as the primary analysis, loaded into its own list
                % rather than merged into `loaded` so draw_fn sees each
                % analysis's results in their own natural shape.
                if ~isempty(entry.secondary_analysis)
                    secondaryEntry = entry;
                    secondaryEntry.analysis = entry.secondary_analysis;
                    secondaryEntry.params_id = '';
                    secondaryLoaded = cell(1, numel(datasetIds));
                    for d = 1:numel(datasetIds)
                        secondaryLoaded{d} = local_load_one(secondaryEntry, datasetIds{d}, opts);
                    end
                    drawArgs{end+1} = secondaryLoaded;
                end
                outPaths{end+1} = local_draw_and_save(entry.draw_fn, ...
                        drawArgs, entry.figure_id, ...
                        local_group_output_subdir(opts, entry), opts.style, ...
                        opts.close, opts.formats); %#ok<AGROW>

            otherwise
                error('csp_make_all_figures:badScope', ...
                    'Row %s has scope ''%s''; expected per_dataset or group.', ...
                    entry.figure_id, entry.scope);
        end
    end

    fprintf('csp_make_all_figures: %d figure(s) written.\n', numel(outPaths));
end

%% LOCAL_GROUP_OUTPUT_SUBDIR Keep condition-level pooled figures separate.
function subdir = local_group_output_subdir(opts, entry)
    if isfield(entry, 'output_condition') && ~isempty(entry.output_condition)
        subdir = local_output_subdir(opts, fullfile('condition', char(entry.output_condition)));
        return
    end
    spec = entry.datasets;
    if ischar(spec) || isstring(spec)
        token = lower(char(spec));
        if ismember(token, {'runway', 'ladder'})
            subdir = local_output_subdir(opts, fullfile('condition', token));
            return
        end
    end
    subdir = local_output_subdir(opts, fullfile('group', 'all_conditions'));
end

%% LOCAL_DRAW_AND_SAVE Draw and export one figure, retrying a transient export failure.
%
% In -batch mode exportgraphics can intermittently see an already-invalid figure
% handle at an unpredictable point in a long export loop. Regenerating the
% figure and retrying is the practical fix when that happens.
function outPath = local_draw_and_save(drawFn, drawArgs, figureId, subdir, style, doClose, formats)
    maxAttempts = 3;
    for attempt = 1:maxAttempts
        fig = drawFn(drawArgs{:});
        try
            outPath = csp_save_figure(fig, figureId, 'subdir', subdir, ...
                'style', style, 'formats', formats);
            if doClose; close(fig); end
            return
        catch ME
            if isgraphics(fig); close(fig); end
            transient = any(strcmp(ME.identifier, ...
                {'MATLAB:hg:InvalidArray', 'csp_save_figure:invalidFigure'}));
            if attempt == maxAttempts || ~transient
                rethrow(ME);
            end
            fprintf('csp_make_all_figures: %s export failed (%s), retrying (%d/%d)...\n', ...
                figureId, ME.identifier, attempt, maxAttempts);
        end
    end
end

%% LOCAL_PARSE Name/value options.
function opts = local_parse(varargin)
    opts = struct('only', {{}}, 'rows', [], 'datasets', {{}}, 'params_id', '', ...
        'style', csp_figure_style(), 'close', true, 'output_subdir', '', ...
        'formats', {{'pdf'}});
    opts = csp_parse_options(opts, 'csp_make_all_figures', varargin);
    for name = {'only', 'datasets'}
        if ischar(opts.(name{1})) || isstring(opts.(name{1}))
            opts.(name{1}) = cellstr(opts.(name{1}));
        end
    end
    if ischar(opts.formats) || isstring(opts.formats)
        opts.formats = cellstr(opts.formats);
    end
end

%% LOCAL_OUTPUT_SUBDIR The figures-tree subfolder for one dataset (or 'group'), under any batch folder.
function subdir = local_output_subdir(opts, leaf)
    if isempty(opts.output_subdir)
        subdir = leaf;
    else
        subdir = fullfile(char(opts.output_subdir), leaf);
    end
end

%% LOCAL_RESOLVE_DATASETS The dataset_ids one manifest row should draw, honouring the 'datasets' override.
%
% An explicit datasets option restricts PER-DATASET rows, so figures can be drawn
% for a partial sweep. It must NOT touch group rows: those declare the set they
% pool, and overriding it would silently mix conditions -- a full sweep would
% pool runway and ladder into the figure labelled runway.
function datasetIds = local_resolve_datasets(entry, opts)
    if ~isempty(opts.datasets) && strcmp(entry.scope, 'per_dataset')
        datasetIds = opts.datasets(:)';
        return
    end
    spec = entry.datasets;
    if iscell(spec)
        datasetIds = spec(:)';
        return
    end
    token = lower(char(spec));
    if strcmp(token, 'all')
        datasetIds = csp_list_datasets().dataset_id';
    else
        datasetIds = csp_list_datasets(token).dataset_id';
    end
end

%% LOCAL_LOAD_ONE Load one dataset's stored results for one manifest row, schema- and freshness-checked.
function results = local_load_one(entry, datasetId, opts)
    p = csp_paths();
    paramsId = local_params_id_for(entry.analysis, entry.params_id, opts.params_id);

    analysisDir = fullfile(p.resultsRoot, entry.analysis, datasetId);
    if isempty(paramsId)
        paramsId = local_only_params_dir(analysisDir, entry, datasetId);
    end

    artifactPath = fullfile(analysisDir, paramsId, 'results.mat');
    if ~isfile(artifactPath)
        error('csp_make_all_figures:missingResults', ...
            ['Figure %s needs a Results artifact that does not exist:\n  %s\n' ...
             'Run the %s analysis for %s first -- csp_demo_all does the whole sweep. ' ...
             'Figures never recompute.'], ...
            entry.figure_id, artifactPath, entry.analysis, datasetId);
    end
    results = csp_load_artifact(artifactPath, csp_results_schema(entry.analysis));
    local_require_current_dataset(results, artifactPath);
end

%% LOCAL_REQUIRE_CURRENT_DATASET Refuse figures backed by an obsolete Dataset.
%
% There is one canonical persisted Dataset contract: the default
% csp_params_dataset() build. cleanup_v2-compatible analyses now read that same
% Dataset and consume ds.cleanup_v2_legacy rather than a second persisted
% include_edge_steps=false Dataset variant.
function local_require_current_dataset(results, artifactPath)
    expected = csp_params_id(csp_params_dataset(), 'dataset');
    actual = '';
    if isfield(results, 'provenance') && ...
            isfield(results.provenance, 'dataset_provenance') && ...
            isfield(results.provenance.dataset_provenance, 'params_id')
        actual = results.provenance.dataset_provenance.params_id;
    end
    if ~strcmp(actual, expected)
        error('csp_make_all_figures:staleDatasetResult', ...
            ['Results were computed from Dataset cache ''%s'', but the current ' ...
             'canonical Dataset contract is ''%s'':\n  %s\nRerun the analysis before ' ...
             'drawing or releasing this figure.'], actual, expected, ...
            artifactPath);
    end
end

%% LOCAL_PARAMS_ID_FOR Resolve which stored run to read for one analysis.
% The override may be a struct keyed by analysis, because pls and psth hash
% their own parameter sets and never produce the same id.
function paramsId = local_params_id_for(analysis, manifestId, override)
    paramsId = manifestId;
    if isstruct(override)
        if isfield(override, analysis)
            paramsId = override.(analysis);
        end
    elseif ~isempty(override)
        paramsId = char(override);
    end
end

%% LOCAL_ONLY_PARAMS_DIR Use the stored run when the manifest does not pin one.
function paramsId = local_only_params_dir(analysisDir, entry, datasetId)
    if ~isfolder(analysisDir)
        error('csp_make_all_figures:missingResults', ...
            ['Figure %s needs %s results for %s, but %s does not exist.\n' ...
             'Run csp_demo_all first.'], ...
            entry.figure_id, entry.analysis, datasetId, analysisDir);
    end
    d = dir(analysisDir);
    names = {d([d.isdir]).name};
    names = names(~ismember(names, {'.', '..'}));
    if isempty(names)
        error('csp_make_all_figures:missingResults', ...
            'Figure %s: no parameter run stored under %s.', entry.figure_id, analysisDir);
    end
    if numel(names) > 1
        error('csp_make_all_figures:ambiguousParams', ...
            ['Figure %s: %s holds %d parameter runs (%s).\n' ...
             'Pin one with the manifest''s params_id, or pass ''params_id''.'], ...
            entry.figure_id, analysisDir, numel(names), strjoin(names, ', '));
    end
    paramsId = names{1};
end

%% CSP_RUN_PLS_DOMAIN_ONLY_EXAMPLES Real-vs-predicted example traces for the onset-only / kinematics-only agreement slices.
%
%   report = csp_run_pls_domain_only_examples('category', 'onset_only')
%   report = csp_run_pls_domain_only_examples('category', 'kinematics_only')
%
% For every neuron csp_fig_pls_onset_kinematics_agreement.m classifies as
% "onset only" (onset PLS2 significant, kinematics PLS2 not) or "kinematics
% only" (the reverse), refits that ONE neuron's own individual PLS2 model
% (csp_kinematic_step_trace.m -- the per-neuron model, not the joint
% population one) on its own best significant behaviour in whichever domain
% IS significant for it, and draws the real-vs-predicted trace over that
% neuron's own most-varied window. There is nothing to show for the OTHER
% domain: by definition it isn't significant for these neurons, so its
% "prediction" would just be an illustration of noise, not of anything real.
%
% Each dataset's own saved PLS results.mat (found under the ref-table row's
% PLS2_onset_source_file / PLS2_kin_source_file results root) supplies the
% EXACT params that dataset's PLS fit actually used
% (results.provenance.params), so the refit here matches the run that
% decided this neuron's significance rather than guessing at defaults.
%
% Needs both csp_run_kinematics_batch and csp_run_onset_batch to have run at
% least once (the same reference-table columns
% csp_run_pls_onset_kinematics_agreement.m reads).
%
% OPTIONS
%   'category'          'onset_only' or 'kinematics_only' (required)
%   'ref_table_path'     explicit Ref_table_*.mat to read. Default '' allows
%                        auto-discovery only when exactly one candidate exists.
%   'style'              csp_figure_style() struct (default csp_figure_style())
%   'panels_per_page'     neurons per page (default 12)
%   'keep_runs'           runs to retain for this label (default Inf -- no
%                        pruning; see CLAUDE.md's "Run hygiene" section)
%   'run_label'           optional short tag appended to the run folder name
%
% Author: Antoine Valera

function report = csp_run_pls_domain_only_examples(varargin)
    opts = csp_parse_options(struct( ...
        'category', '', 'ref_table_path', '', 'style', csp_figure_style(), ...
        'panels_per_page', 12, 'keep_runs', Inf, 'run_label', ''), ...
        'csp_run_pls_domain_only_examples', varargin);
    if isempty(opts.category)
        error('csp_run_pls_domain_only_examples:missingCategory', ...
            'Pass ''category'' explicitly (''onset_only'' or ''kinematics_only'').');
    end
    opts.category = validatestring(opts.category, {'onset_only', 'kinematics_only'});

    p = csp_paths();
    refTablePath = local_resolve_ref_table_path(p.runsRoot, opts.ref_table_path);
    loaded = load(refTablePath, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
    fprintf('csp_run_pls_domain_only_examples: reading %s\n', refTablePath);

    required = {'PLS2_onset_sig_global', 'PLS2_onset_updated', 'PLS2_onset_source_file', ...
        'PLS2_onset_behavior_labels', 'PLS2_onset_best_behavior', ...
        'PLS2_kin_sig_global', 'PLS2_kin_updated', 'PLS2_kin_source_file', ...
        'PLS2_kin_behavior_labels', 'PLS2_kin_best_behavior', ...
        'Mouse', 'Recording', 'Behavior', 'Cluster_ID'};
    missing = required(~ismember(required, T.Properties.VariableNames));
    if ~isempty(missing)
        error('csp_run_pls_domain_only_examples:missingColumns', ...
            ['Reference table is missing %s. Run csp_run_kinematics_batch ' ...
             'and csp_run_onset_batch first.'], strjoin(missing, ', '));
    end

    %% pick this category's rows and which domain actually has something to show
    onsetSig = logical(T.PLS2_onset_sig_global);
    kinSig = logical(T.PLS2_kin_sig_global);
    hasBoth = logical(T.PLS2_onset_updated) & logical(T.PLS2_kin_updated);
    if strcmp(opts.category, 'onset_only')
        rows = find(hasBoth & onsetSig & ~kinSig);
        domain = 'onset';
        sourceCol = 'PLS2_onset_source_file';
        labelsCol = 'PLS2_onset_behavior_labels';
        bestCol = 'PLS2_onset_best_behavior';
    else
        rows = find(hasBoth & kinSig & ~onsetSig);
        domain = 'kinematics';
        sourceCol = 'PLS2_kin_source_file';
        labelsCol = 'PLS2_kin_behavior_labels';
        bestCol = 'PLS2_kin_best_behavior';
    end
    if isempty(rows)
        error('csp_run_pls_domain_only_examples:noRows', ...
            'No neuron falls in the %s category.', opts.category);
    end
    fprintf('csp_run_pls_domain_only_examples: %d neurons in %s\n', numel(rows), opts.category);

    %% reverse-lookup: legacy (mouse, recording, condition label) -> dataset_id, built once
    allIds = csp_resolve_datasets('all');
    lut = local_legacy_lookup(allIds);

    %% one trace per neuron, refit from that dataset's own saved PLS params
    records = local_empty_records();
    datasetCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for i = 1:numel(rows)
        r = rows(i);
        datasetId = local_resolve_dataset_id(lut, allIds, T.Mouse{r}, T.Recording(r), T.Behavior{r});
        if isempty(datasetId)
            warning('csp_run_pls_domain_only_examples:noDataset', ...
                'Could not resolve a dataset for Mouse=%s Recording=%d Behavior=%s -- skipped.', ...
                T.Mouse{r}, T.Recording(r), T.Behavior{r});
            continue
        end

        labels = T.(labelsCol){r};
        bestIdx = T.(bestCol)(r);
        if ~isfinite(bestIdx) || bestIdx < 1 || bestIdx > numel(labels)
            continue
        end
        behaviour = labels{bestIdx};

        cacheKey = [datasetId '|' domain];
        if ~isKey(datasetCache, cacheKey)
            entry = local_build_design(T.(sourceCol){r}, datasetId, domain);
            if isempty(entry)
                warning('csp_run_pls_domain_only_examples:noSourceResult', ...
                    'No saved %s PLS result found for %s under %s -- skipped.', ...
                    domain, datasetId, T.(sourceCol){r});
                continue
            end
            datasetCache(cacheKey) = entry;
        end
        entry = datasetCache(cacheKey);

        try
            trace = csp_kinematic_step_trace(entry.design, entry.foldIndex, entry.params, ...
                T.Cluster_ID(r), behaviour);
        catch err
            warning('csp_run_pls_domain_only_examples:traceFailed', ...
                '%s cluster %d, %s: %s -- skipped.', datasetId, T.Cluster_ID(r), behaviour, err.message);
            continue
        end

        rec = struct();
        rec.dataset_id = datasetId;
        rec.mouse_id = T.Mouse{r};
        rec.cluster_id = trace.cluster_id;
        rec.behaviour = trace.behaviour;
        rec.ev = trace.ev;
        rec.time_ms = trace.time_ms;
        rec.real = trace.real;
        rec.predicted = trace.predicted;
        rec.step_boundaries_ms = trace.step_boundaries_ms;
        records(end+1) = rec; %#ok<AGROW>
    end
    if isempty(records)
        error('csp_run_pls_domain_only_examples:noTraces', ...
            'Every candidate neuron failed to produce a trace; see warnings above.');
    end

    %% draw and save
    label = sprintf('pls_domain_only_examples_%s', opts.category);
    if ~isempty(opts.run_label)
        label = sprintf('%s_%s', label, opts.run_label);
    end
    runInfo = csp_begin_run('label', label, 'keep', opts.keep_runs, 'meta', struct( ...
        'purpose', sprintf('%s real-vs-predicted example traces', opts.category), ...
        'n_neurons', numel(records), 'ref_table_path', refTablePath));

    figHandles = csp_fig_pls_domain_only_traces(records, domain, opts.style, ...
        'panels_per_page', opts.panels_per_page);
    for page = 1:numel(figHandles)
        csp_save_figure(figHandles(page), sprintf('fig_pls_%s_page%02d', opts.category, page), ...
            'subdir', 'examples', 'style', opts.style);
        close(figHandles(page));
    end

    report = struct('run_id', runInfo.run_id, 'figures_root', runInfo.figures_root, ...
        'category', opts.category, 'n_neurons', numel(records), 'n_candidates', numel(rows), ...
        'n_pages', numel(figHandles));
    fprintf('csp_run_pls_domain_only_examples: %s complete (%d/%d neurons traced, %d pages).\n', ...
        runInfo.run_id, numel(records), numel(rows), numel(figHandles));
end

%% LOCAL_RESOLVE_REF_TABLE_PATH One explicit reference-table path, or the only available one.
function tablePath = local_resolve_ref_table_path(runsRoot, requestedPath)
    if ~isempty(requestedPath)
        tablePath = char(requestedPath);
        if ~isfile(tablePath)
            error('csp_run_pls_domain_only_examples:refTableNotFound', ...
                'Requested ref_table_path does not exist: %s', tablePath);
        end
        return
    end

    copies = dir(fullfile(runsRoot, '*', 'tables', 'Ref_table_*.mat'));
    if isempty(copies)
        error('csp_run_pls_domain_only_examples:noAugmentedTable', ...
            ['No Ref_table_*.mat found under any run in %s. Run csp_run_kinematics_batch ' ...
             'and csp_run_onset_batch first.'], runsRoot);
    end
    if numel(copies) > 1
        paths = cellfun(@(f, n) fullfile(f, n), {copies.folder}, {copies.name}, ...
            'UniformOutput', false);
        error('csp_run_pls_domain_only_examples:ambiguousRefTable', ...
            ['Multiple Ref_table_*.mat files exist under %s. Pass ''ref_table_path'' ' ...
             'explicitly:\n  %s'], runsRoot, strjoin(paths, '\n  '));
    end
    tablePath = fullfile(copies(1).folder, copies(1).name);
end

%% LOCAL_LEGACY_LOOKUP Every resolved dataset's legacy (mouse, recording, condition label) triple.
function lut = local_legacy_lookup(allIds)
    n = numel(allIds);
    lut.mouse = cell(n, 1);
    lut.recording = nan(n, 1);
    lut.condLabel = cell(n, 1);
    for i = 1:n
        [row, recordingId, condition] = csp_recording_row(allIds{i});
        lut.mouse{i} = row.mouse_id{1};
        lut.recording(i) = csp_legacy_recording_number(recordingId);
        lut.condLabel{i} = csp_legacy_condition_label(condition);
    end
end

%% LOCAL_RESOLVE_DATASET_ID The one dataset whose legacy label matches this reference-table row.
function datasetId = local_resolve_dataset_id(lut, allIds, mouse, recording, behaviorLabel)
    hit = strcmp(lut.mouse, mouse) & lut.recording == recording & ...
        strcmpi(lut.condLabel, behaviorLabel);
    idx = find(hit);
    if numel(idx) ~= 1
        datasetId = '';
        return
    end
    datasetId = allIds{idx};
end

%% LOCAL_BUILD_DESIGN That dataset's PLS design/CV, refit from its OWN saved run's exact params.
function entry = local_build_design(sourceRoot, datasetId, domain)
    entry = [];
    matches = dir(fullfile(sourceRoot, 'pls', datasetId, '*', 'results.mat'));
    if numel(matches) ~= 1
        return
    end
    plsResults = csp_load_artifact(fullfile(matches(1).folder, matches(1).name), csp_results_schema('pls'));
    params = plsResults.provenance.params;

    ds = csp_load_dataset(datasetId);
    design = csp_pls_design(ds, params);
    [foldIndex, ~] = csp_pls_cv(design, params);
    entry = struct('design', design, 'foldIndex', foldIndex, 'params', params, 'domain', domain);
end

%% LOCAL_EMPTY_RECORDS Typed empty structure for robust record accumulation.
function records = local_empty_records()
    records = struct('dataset_id', {}, 'mouse_id', {}, 'cluster_id', {}, 'behaviour', {}, ...
        'ev', {}, 'time_ms', {}, 'real', {}, 'predicted', {}, 'step_boundaries_ms', {});
end

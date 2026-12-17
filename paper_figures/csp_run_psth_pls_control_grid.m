%% CSP_RUN_PSTH_PLS_CONTROL_GRID Full per-neuron PSTH+PLS overlay/raster control sheet, one condition.
%
%   report = csp_run_psth_pls_control_grid('condition', 'ladder')
%   report = csp_run_psth_pls_control_grid('condition', 'ladder', 'onset_results_root', root)
%
% Draws csp_fig_psth_pls_control_grid.m for every matched (PSTH, PLS) neuron
% in one condition's onset sweep: 4 behaviours x {PSTH+PLS overlay, raster} =
% 8 columns, one row per neuron. This is the exhaustive control view behind
% csp_fig_psth_pls_agreement.m's pie -- every pair the pie counts, laid out so
% it can be inspected directly rather than only summarized.
%
% Rows are ordered by mouse_id (lexicographic), then cluster_id (ascending)
% within each mouse. ASSUMPTION: read as "one row per neuron, animal-major" --
% flag if a different within-animal ordering was intended.
%
% Requires an onset sweep that included both 'psth' and 'pls' to have run at
% least once (csp_run_onset_batch / csp_demo_all).
%
% OPTIONS
%   'condition'           'runway' or 'ladder' (required)
%   'datasets'            dataset subset to include (default 'all')
%   'onset_results_root'  explicit onset batch results_root (report.results_root)
%                         to read PSTH/PLS from. Default '' allows
%                         auto-discovery only when exactly one onset result
%                         exists per requested dataset.
%   'pls_correction'      passed to csp_compare_psth_pls (default 'raw',
%                         matching csp_run_analysis_set's legacy_cleanup_v2
%                         convention -- see csp_compare_psth_pls's header)
%   'alpha'               significance threshold (default 0.05)
%   'mismatch_only'       restrict to csp_fig_psth_pls_agreement's "Mismatch"
%                         category: PSTH significant somewhere AND PLS
%                         significant somewhere, but never on the SAME
%                         behaviour at once -- equivalently (since "preferred"
%                         only ever names a SIGNIFICANT behaviour, see
%                         csp_preferred_behaviour_index), the neurons whose
%                         PSTH-preferred and PLS-preferred behaviours differ
%                         AND who share no jointly-significant behaviour.
%                         Default false, the full unfiltered grid.
%   'match_diff_preferred_only'  restrict to csp_fig_psth_pls_agreement's
%                         "Match (++)" category (PSTH and PLS ARE jointly
%                         significant on at least one SHARED behaviour) whose
%                         own significant PREFERRED (best-scoring) behaviour
%                         nonetheless differs between the two methods -- e.g.
%                         both call R swing significant, but PSTH's own best
%                         behaviour is R swing while PLS's own best is
%                         L stance. Mutually exclusive with 'mismatch_only'
%                         (that category has no shared significant behaviour
%                         at all, so this one and Mismatch never overlap).
%                         Default false.
%   'rows_per_page'        neurons per PDF page (default 6)
%   'keep_runs'            runs to retain for this label (default Inf -- no
%                         pruning; see CLAUDE.md's "Run hygiene" section)
%   'run_label'            optional short tag appended to the run folder name
%
% Author: Charlotte Bichara, Antoine Valera

function report = csp_run_psth_pls_control_grid(varargin)
    opts = csp_parse_options(struct( ...
        'condition', '', 'datasets', 'all', 'onset_results_root', '', ...
        'pls_correction', 'raw', 'alpha', 0.05, 'rows_per_page', 6, ...
        'keep_runs', Inf, 'run_label', '', 'mismatch_only', false, ...
        'match_diff_preferred_only', false), ...
        'csp_run_psth_pls_control_grid', varargin);
    if isempty(opts.condition)
        error('csp_run_psth_pls_control_grid:missingCondition', ...
            'Pass ''condition'' explicitly (''runway'' or ''ladder'').');
    end
    opts.condition = validatestring(opts.condition, {'runway', 'ladder'});
    if opts.mismatch_only && opts.match_diff_preferred_only
        error('csp_run_psth_pls_control_grid:conflictingFilters', ...
            '''mismatch_only'' and ''match_diff_preferred_only'' select disjoint, mutually exclusive categories -- pass only one.');
    end

    p = csp_paths();
    requestedDatasetIds = csp_resolve_datasets(opts.datasets);
    conditionDatasetIds = intersect( ...
        csp_list_datasets(opts.condition).dataset_id', requestedDatasetIds, 'stable');
    if isempty(conditionDatasetIds)
        error('csp_run_psth_pls_control_grid:noDatasets', ...
            'No %s dataset among the requested datasets.', opts.condition);
    end

    %% gather every matched (PSTH, PLS) neuron across this condition's datasets
    onsetEvents = sort({'L stance', 'L swing', 'R stance', 'R swing'});
    canonicalBehaviours = {'R swing', 'R stance', 'L swing', 'L stance'};
    records = local_empty_records();
    nDatasetsUsed = 0;
    for d = 1:numel(conditionDatasetIds)
        datasetId = conditionDatasetIds{d};
        [psth, pls] = local_load_pair(datasetId, opts.onset_results_root, p.runsRoot, onsetEvents);
        if isempty(psth) || isempty(pls)
            continue
        end
        comparison = csp_compare_psth_pls(pls, psth, 'alpha', opts.alpha, ...
            'pls_correction', opts.pls_correction);
        records = [records, local_dataset_records(psth, pls, comparison, canonicalBehaviours)]; %#ok<AGROW>
        nDatasetsUsed = nDatasetsUsed + 1;
    end
    if isempty(records)
        error('csp_run_psth_pls_control_grid:noRecords', ...
            ['No matched (PSTH, PLS) onset neuron found for %s. Run an onset sweep with ' ...
             'both psth and pls first (csp_run_onset_batch / csp_demo_all).'], opts.condition);
    end
    fprintf('csp_run_psth_pls_control_grid: %d neurons across %d dataset(s) for %s.\n', ...
        numel(records), nDatasetsUsed, opts.condition);

    if opts.mismatch_only
        keep = [records.category] == 5;
        fprintf('csp_run_psth_pls_control_grid: restricting to Mismatch -- %d/%d neurons.\n', ...
            nnz(keep), numel(records));
        records = records(keep);
        if isempty(records)
            error('csp_run_psth_pls_control_grid:noMismatch', ...
                'No neuron in %s falls in the Mismatch category.', opts.condition);
        end
    end

    if opts.match_diff_preferred_only
        keep = ([records.category] == 1) & ...
            ~strcmp({records.psth_preferred_behaviour}, {records.pls_preferred_behaviour});
        fprintf(['csp_run_psth_pls_control_grid: restricting to Match(++) with differing preferred ' ...
                 'behaviour -- %d/%d neurons.\n'], nnz(keep), numel(records));
        records = records(keep);
        if isempty(records)
            error('csp_run_psth_pls_control_grid:noMatchDiffPreferred', ...
                ['No neuron in %s is Match(++) with PSTH and PLS preferring different ' ...
                 'behaviours.'], opts.condition);
        end
    end

    %% order rows: mouse_id (lexicographic), then cluster_id ascending within mouse
    T = table({records.mouse_id}', [records.cluster_id]', (1:numel(records))', ...
        'VariableNames', {'mouse', 'cluster', 'idx'});
    T = sortrows(T, {'mouse', 'cluster'});
    records = records(T.idx);

    %% draw and save
    label = 'psth_pls_control_grid';
    figTag = 'fig_control_psth_pls';
    if opts.mismatch_only
        label = [label '_mismatch'];
        figTag = [figTag '_mismatch'];
    end
    if opts.match_diff_preferred_only
        label = [label '_match_diff_preferred'];
        figTag = [figTag '_match_diff_preferred'];
    end
    if ~isempty(opts.run_label)
        label = sprintf('%s_%s', label, opts.run_label);
    end
    runInfo = csp_begin_run('label', label, 'keep', opts.keep_runs, 'meta', struct( ...
        'purpose', 'per-neuron PSTH+PLS overlay/raster control sheet', ...
        'condition', opts.condition, 'n_neurons', numel(records), ...
        'pls_correction', opts.pls_correction, 'alpha', opts.alpha, ...
        'mismatch_only', opts.mismatch_only, ...
        'match_diff_preferred_only', opts.match_diff_preferred_only));
    style = csp_figure_style();

    figHandles = csp_fig_psth_pls_control_grid(records, opts.condition, style, ...
        'rows_per_page', opts.rows_per_page);
    for page = 1:numel(figHandles)
        csp_save_figure(figHandles(page), ...
            sprintf('%s_%s_page%02d', figTag, opts.condition, page), ...
            'subdir', fullfile('condition', opts.condition), 'style', style);
        close(figHandles(page));
    end

    report = struct('run_id', runInfo.run_id, 'figures_root', runInfo.figures_root, ...
        'condition', opts.condition, 'n_neurons', numel(records), 'n_pages', numel(figHandles));
    fprintf('csp_run_psth_pls_control_grid: %s complete (%d neurons, %d pages).\n', ...
        runInfo.run_id, numel(records), numel(figHandles));
end

%% LOCAL_LOAD_PAIR One dataset's onset PSTH and onset PLS results, identified by behaviour/event
%% content (not folder label), so a kinematics result for the same dataset is never picked up.
function [psth, pls] = local_load_pair(datasetId, onsetResultsRoot, runsRoot, onsetEvents)
    if ~isempty(onsetResultsRoot)
        psthMatches = dir(fullfile(onsetResultsRoot, 'psth', datasetId, '*', 'results.mat'));
        plsMatches = dir(fullfile(onsetResultsRoot, 'pls', datasetId, '*', 'results.mat'));
    else
        psthMatches = dir(fullfile(runsRoot, '*', 'data', 'psth', datasetId, '*', 'results.mat'));
        plsMatches = dir(fullfile(runsRoot, '*', 'data', 'pls', datasetId, '*', 'results.mat'));
    end
    psth = local_pick_onset(psthMatches, csp_results_schema('psth'), onsetEvents, 'events', datasetId, onsetResultsRoot);
    pls = local_pick_onset(plsMatches, csp_results_schema('pls'), onsetEvents, 'behaviours', datasetId, onsetResultsRoot);
end

%% LOCAL_PICK_ONSET The one onset-behaviour-set result among candidate result.mat matches.
function result = local_pick_onset(matches, schema, onsetEvents, eventField, datasetId, explicitRoot)
    result = [];
    hits = {};
    hitPaths = {};
    for m = 1:numel(matches)
        artifactPath = fullfile(matches(m).folder, matches(m).name);
        candidate = csp_load_artifact(artifactPath, schema);
        if isequal(sort(candidate.(eventField)), onsetEvents)
            hits{end+1} = candidate; %#ok<AGROW>
            hitPaths{end+1} = artifactPath; %#ok<AGROW>
        end
    end
    if isempty(hits)
        return
    end
    if numel(hits) > 1
        note = '';
        if isempty(explicitRoot)
            note = ' Pass ''onset_results_root'' explicitly.';
        end
        error('csp_run_psth_pls_control_grid:ambiguousResult', ...
            'Multiple onset %s results found for %s.%s\n  %s', ...
            schema, datasetId, note, strjoin(hitPaths, '\n  '));
    end
    result = hits{1};
end

%% LOCAL_DATASET_RECORDS One row per matched (PSTH, PLS) neuron in this dataset, columns
%% reordered to CANONICALBEHAVIOURS so every row in the final grid lines up on the same
%% behaviour regardless of the order either analysis happened to store it in.
function records = local_dataset_records(psth, pls, comparison, canonicalBehaviours)
    records = local_empty_records();
    zAll = csp_psth_figure_data(psth); % errors loudly if no PSTH null was computed

    [foundInPsth, psthBehaviourIdx] = ismember(canonicalBehaviours, psth.events);
    [foundInPls, plsBehaviourIdx] = ismember(canonicalBehaviours, pls.behaviours);
    [foundInComparison, compBehaviourIdx] = ismember(canonicalBehaviours, comparison.behaviours);
    if ~all(foundInPsth) || ~all(foundInPls) || ~all(foundInComparison)
        missing = canonicalBehaviours(~(foundInPsth & foundInPls & foundInComparison));
        error('csp_run_psth_pls_control_grid:missingBehaviour', ...
            '%s is missing behaviour(s): %s', psth.dataset_id, strjoin(missing, ', '));
    end

    [~, iPsth] = ismember(comparison.cluster_ids, psth.cluster_ids);
    [~, iPls] = ismember(comparison.cluster_ids, pls.cluster_ids);
    psthSig = comparison.psth_sig(:, compBehaviourIdx);
    plsSig = comparison.pls_sig(:, compBehaviourIdx);
    % Significance-aware preferred behaviour, same helper and same convention
    % (best score AMONG significant behaviours) as csp_fig_group_pie /
    % csp_fig_population_map, so "preferred" means the same thing here as
    % everywhere else in the codebase.
    [~, psthPreferredIdx] = csp_preferred_behaviour_index( ...
        comparison.psth_peak_z(:, compBehaviourIdx), psthSig);
    [~, plsPreferredIdx] = csp_preferred_behaviour_index( ...
        comparison.pls_ev(:, compBehaviourIdx), plsSig);

    for k = 1:numel(comparison.cluster_ids)
        rec = struct();
        rec.dataset_id = comparison.dataset_id;
        rec.mouse_id = comparison.mouse_id;
        rec.cluster_id = comparison.cluster_ids(k);
        rec.behaviours = canonicalBehaviours;
        rec.psth_time_ms = psth.time_ms;
        rec.psth_z = squeeze(zAll(iPsth(k), psthBehaviourIdx, :));
        rec.psth_sig = psthSig(k, :);
        rec.pls_lags_ms = pls.lags_ms;
        rec.pls_ev_percent = 100 * squeeze(pls.ev(iPls(k), plsBehaviourIdx, :));
        rec.pls_sig = plsSig(k, :);
        rec.aligned = psth.aligned(iPsth(k), psthBehaviourIdx);

        % Same five-way split as csp_fig_psth_pls_agreement.m's pie, computed
        % across this neuron's own behaviours -- keep both figures reading as
        % the same claim.
        anyPsth = any(rec.psth_sig);
        anyPls = any(rec.pls_sig);
        anyBoth = any(rec.psth_sig & rec.pls_sig);
        if anyBoth
            rec.category = 1;
        elseif ~anyPsth && ~anyPls
            rec.category = 2;
        elseif anyPsth && ~anyPls
            rec.category = 3;
        elseif anyPls && ~anyPsth
            rec.category = 4;
        else
            rec.category = 5;
        end

        % Named for display (row title) -- 'none' when that side has no
        % significant behaviour at all, since csp_preferred_behaviour_index
        % otherwise falls back to the best NON-significant one, which would
        % misleadingly read as a real preference.
        if anyPsth
            rec.psth_preferred_behaviour = canonicalBehaviours{psthPreferredIdx(k)};
        else
            rec.psth_preferred_behaviour = 'none';
        end
        if anyPls
            rec.pls_preferred_behaviour = canonicalBehaviours{plsPreferredIdx(k)};
        else
            rec.pls_preferred_behaviour = 'none';
        end

        records(end+1) = rec; %#ok<AGROW>
    end
end

%% LOCAL_EMPTY_RECORDS Typed empty structure for robust record accumulation across datasets.
function records = local_empty_records()
    records = struct('dataset_id', {}, 'mouse_id', {}, 'cluster_id', {}, 'behaviours', {}, ...
        'psth_time_ms', {}, 'psth_z', {}, 'psth_sig', {}, ...
        'pls_lags_ms', {}, 'pls_ev_percent', {}, 'pls_sig', {}, ...
        'aligned', {}, 'category', {}, ...
        'psth_preferred_behaviour', {}, 'pls_preferred_behaviour', {});
end

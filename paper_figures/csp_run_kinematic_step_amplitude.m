%% CSP_RUN_KINEMATIC_STEP_AMPLITUDE Is a neuron's kinematic tuning real detail, or just the step rhythm?
%
%   report = csp_run_kinematic_step_amplitude()
%   report = csp_run_kinematic_step_amplitude('significance_alpha', 0.01)
%   report = csp_run_kinematic_step_amplitude('datasets', 'm0023_s01_runway')
%   % match a csp_demo_all('legacy_psth', true) sweep's own neuron population and kernel:
%   report = csp_run_kinematic_step_amplitude('min_spikes_source', 'legacy_ref_table', ...
%       'tau_decay', 2, 'kernel_length', 10, 'segment_edge_crop_ms', 400)
%
% For every dataset, fits the per-neuron kinematics PLS2 model (the same six
% bilateral hindlimb joint-angle targets csp_run_kinematics_batch uses) and,
% for every (neuron, behaviour) pair flagged SIGNIFICANT by that same
% dataset's own already-computed kinematics PLS null (the per-neuron joint
% model's full-model EV, max-stat FWER-corrected across every neuron x
% behaviour cell -- or, on a run whose own null opted out of that correction,
% raw p < 'significance_alpha' instead, matching whichever test that run's
% own sibling significance figures use; see local_load_significant_pairs) --
% the same significance test csp_fig_kinematic_group_map and
% csp_fig_group_channel_pairs already use -- compares each step's REAL
% kinematic amplitude against that neuron's held-out
% PREDICTED amplitude for the same step
% (csp_kinematic_step_amplitude). A neuron whose predicted amplitude tracks
% the real step-to-step variation is encoding kinematic detail; one whose
% predictions barely move regardless of the real amplitude has only learned
% the average step shape -- the timing of the rhythm, not the kinematics
% itself.
%
% Significance is READ, not recomputed: this function loads the newest saved
% results.mat for each dataset under csp_paths().resultsRoot/pls/<dataset_id>/
% (i.e. this same kinematics batch's own 'pls' step, which already ran with a
% real null) rather than paying for a second permutation null inside its own
% refit. Run csp_run_kinematics_batch (or csp_run_pls with 'n_shuffle' >= 1)
% for every requested dataset first -- this errors clearly if no such results
% can be found, rather than silently falling back to something cheaper.
%
% Five figures, all saved into the 'group' figures subfolder:
%   fig_kinematic_step_amplitude_group   scatter grid, every qualifying pair,
%                                        ranked by EV (csp_fig_kinematic_step_amplitude)
%   fig_kinematic_step_examples_group    two hand-picked example traces, real
%                                        vs predicted over time: the pair that
%                                        best shows real tracking, and the pair
%                                        that best shows confident-EV-but-rhythm
%                                        (csp_kinematic_step_examples picks them,
%                                        csp_kinematic_step_trace extracts each
%                                        one's most step-varied contiguous window,
%                                        csp_fig_kinematic_step_examples draws them)
%   fig_kinematic_step_stats_group       population view across every qualifying
%                                        pair: r distribution, r vs EV, the same
%                                        pass/fail split collapsed to distinct
%                                        neurons, and a one-sample Wilcoxon
%                                        signed-rank test of r against 0
%                                        (csp_fig_kinematic_step_stats)
%   fig_kinematic_step_stats_runway      the same population view, runway only
%   fig_kinematic_step_stats_ladder      the same population view, ladder only
%
% Three tables, written by csp_export_kinematic_step_amplitude_tables into
% csp_paths().tablesRoot -- runs/<run_id>/tables/ inside a batch -- so the
% numbers under the figures survive without refitting:
%   kinematic_step_amplitude_steps.tsv    every step's real and predicted amplitude
%   kinematic_step_amplitude_pairs.tsv    one row per pair: r, p_value, n_steps,
%                                         pred_rel_var, ev, condition
%   kinematic_step_amplitude_summary.tsv  per scope (pooled, runway, ladder):
%                                         median r, share of positive r, exact
%                                         sign test, Wilcoxon signed-rank, and
%                                         any-pair / best-pair neuron tracking
%                                         (csp_kinematic_step_amplitude_summary)
%
% Called from csp_run_kinematics_batch (so csp_demo_all/every future kinematics
% sweep produces this automatically) as well as standalone. This refits the
% kinematics PLS2 model itself rather than reading csp_run_pls's stored
% Results -- csp_pls2_analysis computes but discards the held-out prediction
% this needs, and adding it to the stored schema was out of scope here -- so
% calling this after a kinematics batch roughly doubles that sweep's PLS
% compute (on top of the 'pls' step's own null, which this reads but does not
% redo). This analysis is not (yet) part of the schema-versioned
% paper_manifest pipeline.
%
% OPTIONS
%   'datasets'          'all' or any csp_resolve_datasets specification (default 'all')
%   'significance_alpha' max-stat FWER-corrected p-value (at each neuron's own
%                        peak lag) a (neuron, behaviour) pair must clear to be
%                        scored, read from that dataset's own already-computed
%                        kinematics PLS null (default 0.05)
%   'amplitude_metric'  'range' (max - min within a step, default) or 'max'
%   'min_spikes_source' 'legacy_ref_table' (default) or 'core', as in csp_params_pls
%   'tau_decay'         causal-kernel decay tau in samples (default 5, csp_params_pls's
%                        own default; pass 2 to match a legacy_psth sweep)
%   'kernel_length'     causal-kernel length in samples (default 25; pass 10 to
%                        match a legacy_psth sweep)
%   'segment_edge_crop_ms' symmetric interior crop in ms (default 0; pass 400 to
%                        match a legacy_psth sweep's own interior crop)
%   'min_n_steps'       minimum steps a pair needs to be an example/stats
%                        candidate (default 8; see csp_kinematic_step_examples)
%   'min_ev_for_examples' minimum EV for the example picks (default 0.15;
%                        looser than this, a "confident EV" story is not credible)
%   'min_pred_rel_var'  minimum ratio of std(predicted_amplitude) to
%                        std(real_amplitude) for the 'good' pick, below which
%                        its predicted trace would read as flat even though
%                        "significant" (default 0.15; see csp_kinematic_step_examples)
%   'window_n_steps'    steps requested for each example's displayed window
%                        (default 10; csp_kinematic_step_trace shortens it if no
%                        run that long is physically contiguous)
%   'dataset_params'    csp_params_dataset() struct (default csp_params_dataset())
%   'render'            draw and save all three figures (default true)
%   'save_tables'       write the three tables above (default true); the
%                        summary is computed and returned either way
%   'close'             close each figure after saving (default true)
%   'style'             csp_figure_style() struct (default csp_figure_style())
%
% OUTPUT (report struct)
%   T           tidy table across every dataset: dataset_id, cluster_id,
%               behaviour, ev, step_id, real_amplitude, predicted_amplitude
%   groupStats  one row per qualifying pair: dataset_id, cluster_id,
%               behaviour, ev, n_steps, r, p_value, pred_rel_var
%               (csp_kinematic_step_examples), plus the registry condition
%   summary     csp_kinematic_step_amplitude_summary(groupStats)
%   tablePaths  struct with fields steps/pairs/summary, each a written path
%               or '' when 'save_tables' is false
%   examples    up to 2 rows (label 'good'/'rhythm') of groupStats picked as
%               the example traces; empty for a story with no eligible pair
%   outPaths    struct with fields amplitude/examples/stats/stats_runway/
%               stats_ladder, each a saved figure path or '' if not drawn
%   population_n paired per-(neuron, behaviour) and distinct-neuron counts
%               used in the pooled, runway-only and ladder-only stats plots.
%               Both pooled counts are checked to equal runway + ladder.
%
% Author: Antoine Valera

function report = csp_run_kinematic_step_amplitude(varargin)
    opts = local_parse(varargin{:});
    datasetIds = csp_resolve_datasets(opts.datasets);

    plsParams = csp_params_pls( ...
        'behaviour_spec', local_kinematics_behaviour_spec(), ...
        'smooth_behaviour', false, ...
        'n_shuffle', 0, ...
        'min_spikes_source', opts.min_spikes_source, ...
        'tau_decay', opts.tau_decay, 'kernel_length', opts.kernel_length, ...
        'segment_edge_crop_ms', opts.segment_edge_crop_ms);

    tables = {};
    emptyDatasets = {};
    designByDataset = struct();
    for i = 1:numel(datasetIds)
        ds = csp_load_dataset(datasetIds{i}, 'params', opts.dataset_params);
        fprintf('csp_run_kinematic_step_amplitude: %s\n', ds.dataset_id);

        design = csp_pls_design(ds, plsParams);
        foldIndex = csp_pls_cv(design, plsParams);
        % Kept for the example traces below -- cheap (design/foldIndex only,
        % not the per-neuron fits) and saves reloading + rebuilding once the
        % winning pairs' dataset_ids are known.
        designByDataset.(matlab.lang.makeValidName(ds.dataset_id)) = ...
            struct('design', design, 'foldIndex', foldIndex);

        sigPairs = local_load_significant_pairs(ds.dataset_id, design.cluster_ids, opts.significance_alpha);
        Td = csp_kinematic_step_amplitude(design, foldIndex, plsParams, sigPairs, ...
            'amplitude_metric', opts.amplitude_metric);
        if isempty(Td)
            emptyDatasets{end+1} = ds.dataset_id; %#ok<AGROW>
            fprintf(['csp_run_kinematic_step_amplitude: %s -- no (neuron, behaviour) pair ' ...
                'was significant at alpha = %.3g\n'], ds.dataset_id, opts.significance_alpha);
            continue
        end
        Td.dataset_id = repmat({ds.dataset_id}, height(Td), 1);
        tables{end+1} = Td; %#ok<AGROW>
    end

    if isempty(tables)
        error('csp_run_kinematic_step_amplitude:noQualifyingPairs', ...
            ['No (neuron, behaviour) pair was significant at alpha = %.3g across %d dataset(s). ' ...
             'Loosen significance_alpha or check the datasets have kinematic targets with real signal.'], ...
            opts.significance_alpha, numel(datasetIds));
    end
    T = vertcat(tables{:});
    T = movevars(T, 'dataset_id', 'Before', 1);
    if ~isempty(emptyDatasets)
        fprintf(['csp_run_kinematic_step_amplitude: %d dataset(s) contributed zero qualifying ' ...
                 'pairs and are absent from the group tables:\n  %s\n'], ...
            numel(emptyDatasets), strjoin(emptyDatasets, '\n  '));
    end

    [examples, groupStats] = csp_kinematic_step_examples(T, 'min_n_steps', opts.min_n_steps, ...
        'min_ev', opts.min_ev_for_examples, 'min_pred_rel_var', opts.min_pred_rel_var);
    % Carried on every pair so the exported table and its summary can be split
    % by condition without consulting the registry again.
    groupStats.condition = local_condition_of(groupStats.dataset_id);

    report = struct('T', T, 'groupStats', groupStats, 'examples', examples, ...
        'datasets_without_qualifying_pairs', {emptyDatasets}, ...
        'outPaths', struct('amplitude', '', 'examples', '', 'stats', '', ...
            'stats_runway', '', 'stats_ladder', ''), ...
        'population_n', local_population_n(groupStats));

    %% persist the numbers under the figures, before the render gate
    % Written even when 'render' is false: the tables are the result, the
    % figures only a view of it.
    exported = csp_export_kinematic_step_amplitude_tables(T, groupStats, 'save', opts.save_tables);
    report.summary = exported.summary;
    report.tablePaths = struct('steps', exported.steps_path, 'pairs', exported.pairs_path, ...
        'summary', exported.summary_path);

    if ~opts.render
        return
    end

    %% fig 1: scatter grid, every qualifying pair
    fh = csp_fig_kinematic_step_amplitude(T, opts.style);
    report.outPaths.amplitude = csp_save_figure(fh, 'fig_kinematic_step_amplitude_group', ...
        'subdir', 'group', 'style', opts.style);
    if opts.close; close(fh); end

    %% fig 2: the two example traces, if at least one story had an eligible pair
    exampleTraces = local_build_example_traces(examples, designByDataset, plsParams, opts);
    if ~isempty(exampleTraces)
        fh = csp_fig_kinematic_step_examples(exampleTraces, opts.style);
        report.outPaths.examples = csp_save_figure(fh, 'fig_kinematic_step_examples_group', ...
            'subdir', 'group', 'style', opts.style);
        if opts.close; close(fh); end
    else
        fprintf(['csp_run_kinematic_step_amplitude: no pair was eligible for either example ' ...
            'story (min_n_steps=%d, min_ev=%.2f) -- skipping fig_kinematic_step_examples_group.\n'], ...
            opts.min_n_steps, opts.min_ev_for_examples);
    end

    %% fig 3: population stats, pooled and separated by behavioural condition.
    % Each condition is selected from the registry, never inferred from a
    % partial string match.  Therefore the pooled pair count is exactly the
    % sum of the two condition figures' pair counts.
    [runwayStats, ladderStats] = local_split_condition_stats(groupStats);
    local_assert_condition_counts(groupStats, runwayStats, ladderStats);

    fh = csp_fig_kinematic_step_stats(groupStats, opts.style, 'label', 'Runway + ladder');
    report.outPaths.stats = csp_save_figure(fh, 'fig_kinematic_step_stats_group', ...
        'subdir', 'group', 'style', opts.style);
    if opts.close; close(fh); end

    fh = csp_fig_kinematic_step_stats(runwayStats, opts.style, 'label', 'Runway');
    report.outPaths.stats_runway = csp_save_figure(fh, 'fig_kinematic_step_stats_runway', ...
        'subdir', 'group', 'style', opts.style);
    if opts.close; close(fh); end

    fh = csp_fig_kinematic_step_stats(ladderStats, opts.style, 'label', 'Ladder');
    report.outPaths.stats_ladder = csp_save_figure(fh, 'fig_kinematic_step_stats_ladder', ...
        'subdir', 'group', 'style', opts.style);
    if opts.close; close(fh); end
end

%% LOCAL_SPLIT_CONDITION_STATS Select statistics rows by the registry condition.
function [runwayStats, ladderStats] = local_split_condition_stats(groupStats)
    registry = csp_list_datasets();
    [known, idx] = ismember(groupStats.dataset_id, registry.dataset_id);
    if ~all(known)
        unknown = unique(groupStats.dataset_id(~known));
        error('csp_run_kinematic_step_amplitude:unknownStatsDataset', ...
            'Could not assign condition to group-stats dataset(s): %s.', strjoin(unknown, ', '));
    end
    condition = registry.condition(idx);
    runwayStats = groupStats(strcmp(condition, 'runway'), :);
    ladderStats = groupStats(strcmp(condition, 'ladder'), :);
end

%% LOCAL_CONDITION_OF Registry condition for each dataset id, never inferred from the id string.
function condition = local_condition_of(datasetIds)
    registry = csp_list_datasets();
    [known, idx] = ismember(datasetIds, registry.dataset_id);
    if ~all(known)
        unknown = unique(datasetIds(~known));
        error('csp_run_kinematic_step_amplitude:unknownStatsDataset', ...
            'Could not assign condition to group-stats dataset(s): %s.', strjoin(unknown, ', '));
    end
    condition = cellstr(registry.condition(idx));
end

%% LOCAL_POPULATION_N Count only the finite Pearson pairs plotted in each population figure.
function counts = local_population_n(groupStats)
    [runwayStats, ladderStats] = local_split_condition_stats(groupStats);
    pooled = local_stats_counts(groupStats);
    runway = local_stats_counts(runwayStats);
    ladder = local_stats_counts(ladderStats);
    counts = struct('pooled_pairs', pooled.pairs, ...
        'runway_pairs', runway.pairs, 'ladder_pairs', ladder.pairs, ...
        'pooled_neurons', pooled.neurons, ...
        'runway_neurons', runway.neurons, 'ladder_neurons', ladder.neurons);
    local_assert_condition_counts(groupStats, runwayStats, ladderStats);
end

%% LOCAL_ASSERT_CONDITION_COUNTS Ensure the label N is reconcilable across outputs.
function local_assert_condition_counts(groupStats, runwayStats, ladderStats)
    pooled = local_stats_counts(groupStats);
    runway = local_stats_counts(runwayStats);
    ladder = local_stats_counts(ladderStats);
    if pooled.pairs ~= runway.pairs + ladder.pairs
        error('csp_run_kinematic_step_amplitude:conditionCountMismatch', ...
            'Pooled Pearson-pair N (%d) does not equal runway + ladder (%d).', ...
            pooled.pairs, runway.pairs + ladder.pairs);
    end
    if pooled.neurons ~= runway.neurons + ladder.neurons
        error('csp_run_kinematic_step_amplitude:conditionNeuronCountMismatch', ...
            'Pooled distinct-neuron N (%d) does not equal runway + ladder (%d).', ...
            pooled.neurons, runway.neurons + ladder.neurons);
    end
end

%% LOCAL_STATS_COUNTS Match the pair and neuron populations plotted in csp_fig_kinematic_step_stats.
function counts = local_stats_counts(groupStats)
    valid = isfinite(groupStats.r) & isfinite(groupStats.p_value);
    validStats = groupStats(valid, :);
    counts = struct('pairs', height(validStats), 'neurons', 0);
    if isempty(validStats)
        return
    end
    neuronKey = strcat(validStats.dataset_id, {'#'}, ...
        arrayfun(@(c) sprintf('%d', c), validStats.cluster_id, 'UniformOutput', false));
    counts.neurons = numel(unique(neuronKey));
end

%% LOCAL_BUILD_EXAMPLE_TRACES Extract csp_kinematic_step_trace for each non-empty example row.
function traces = local_build_example_traces(examples, designByDataset, plsParams, opts)
    traces = struct('label', {}, 'dataset_id', {}, 'cluster_id', {}, 'behaviour', {}, ...
        'ev', {}, 'r', {}, 'p_value', {}, 'time_ms', {}, 'real', {}, 'predicted', {}, ...
        'step_id', {}, 'step_boundaries_ms', {});
    for i = 1:height(examples)
        row = examples(i, :);
        key = matlab.lang.makeValidName(row.dataset_id{1});
        entry = designByDataset.(key);
        trace = csp_kinematic_step_trace(entry.design, entry.foldIndex, plsParams, ...
            row.cluster_id, row.behaviour{1}, 'window_n_steps', opts.window_n_steps, ...
            'amplitude_metric', opts.amplitude_metric, ...
            'require_predicted_variation', strcmp(row.label{1}, 'good'));
        trace.label = row.label{1};
        trace.dataset_id = row.dataset_id{1};
        trace.r = row.r;
        trace.p_value = row.p_value;
        traces(end+1) = trace; %#ok<AGROW>
    end
end

%% LOCAL_LOAD_SIGNIFICANT_PAIRS Read (not recompute) this dataset's kinematics PLS significance.
%
% Loads the newest saved results.mat for DATASETID under
% csp_paths().resultsRoot/pls/<datasetId>/pls_*/ -- the same run's own 'pls'
% step, which already paid for a real permutation null -- and reads the
% per-neuron JOINT model's full-model-EV null (see csp_pls2_null.m's own
% header): max-statistic FWER-corrected across every neuron x behaviour cell
% (null.p_value_fwer) normally, but when that dataset's own null was computed
% with multiple_comparison = 'none', null.p_value_raw instead -- exactly
% csp_fig_group_channel_pairs.m's own local_resolve_correction logic, so this
% analysis's "significant" always agrees with that run's sibling significance
% figures (csp_fig_kinematic_group_map, csp_fig_group_channel_pairs) rather
% than silently switching to a stricter, incompatible test on a run that
% deliberately opted out of FWER correction. Deliberately NOT
% null.lag.p_value_at_peak, which corrects each neuron against only its own
% lags (a narrower, more lenient family) and would answer a different
% question. No null is recomputed here.
function sigPairs = local_load_significant_pairs(datasetId, expectedClusterIds, alpha)
    paths = csp_paths();
    datasetDir = fullfile(paths.resultsRoot, 'pls', datasetId);
    matches = dir(fullfile(datasetDir, 'pls_*', 'results.mat'));
    if isempty(matches)
        error('csp_run_kinematic_step_amplitude:noPlsResults', ...
            ['csp_run_kinematic_step_amplitude now selects pairs by significance, read from an ' ...
             'already-computed kinematics PLS null rather than recomputed here -- but no saved PLS ' ...
             'results were found for %s under %s. Run csp_run_kinematics_batch (or csp_run_pls with ' ...
             '''n_shuffle'' >= 1) for this dataset first.'], datasetId, datasetDir);
    end
    [~, newest] = max([matches.datenum]);
    res = load(fullfile(matches(newest).folder, matches(newest).name), 'cluster_ids', 'behaviours', 'null');
    if ~res.null.computed
        error('csp_run_kinematic_step_amplitude:noPlsNull', ...
            ['Saved PLS results for %s (%s) have no null (n_shuffle = 0). Run csp_run_kinematics_batch ' ...
             '(or csp_run_pls with ''n_shuffle'' >= 1) for this dataset first.'], ...
            datasetId, fullfile(matches(newest).folder, matches(newest).name));
    end
    if ~all(ismember(expectedClusterIds, res.cluster_ids))
        error('csp_run_kinematic_step_amplitude:clusterMismatch', ...
            ['This refit''s own neuron population for %s is not a subset of the saved PLS results'' ' ...
             'population (%s) -- likely a min_spikes_source/dataset mismatch between this call and the ' ...
             'kinematics batch that produced those results. Re-run the kinematics batch with matching ' ...
             'options first.'], datasetId, fullfile(matches(newest).folder, matches(newest).name));
    end

    if strcmp(res.null.correction, 'none')
        pValue = res.null.p_value_raw;
    else
        pValue = res.null.p_value_fwer;
    end
    sigPairs = containers.Map('KeyType', 'char', 'ValueType', 'logical');
    for n = 1:numel(res.cluster_ids)
        for b = 1:numel(res.behaviours)
            if isfinite(pValue(n, b)) && pValue(n, b) < alpha
                sigPairs(local_pair_key(res.cluster_ids(n), res.behaviours{b})) = true;
            end
        end
    end
end

%% LOCAL_PAIR_KEY containers.Map key for one (cluster, behaviour) pair -- must match
% csp_kinematic_step_amplitude's own local_pair_key exactly, since that is
% what reads the map this function builds.
function key = local_pair_key(clusterId, behaviour)
    key = sprintf('%d#%s', clusterId, behaviour);
end

%% LOCAL_PARSE Name/value options and their defaults.
function opts = local_parse(varargin)
    defaults = struct( ...
        'datasets', 'all', ...
        'significance_alpha', 0.05, ...
        'amplitude_metric', 'range', ...
        'min_spikes_source', 'legacy_ref_table', ...
        'tau_decay', 5, 'kernel_length', 25, 'segment_edge_crop_ms', 0, ...
        'min_n_steps', 8, 'min_ev_for_examples', 0.15, 'min_pred_rel_var', 0.15, 'window_n_steps', 10, ...
        'dataset_params', csp_params_dataset(), ...
        'render', true, ...
        'save_tables', true, ...
        'close', true, ...
        'style', csp_figure_style());
    opts = csp_parse_options(defaults, 'csp_run_kinematic_step_amplitude', varargin);
end

%% LOCAL_KINEMATICS_BEHAVIOUR_SPEC The bilateral hindlimb joint-angle continuous-target preset.
% Same six targets as csp_run_analysis_set.m's local_kinematics_behaviour_spec
% -- kept as its own copy here, matching the precedent already set by
% csp_regenerate_usage_figures.m's local_kinematic_spec, since this script has
% no other dependency on paper_figures/csp_run_analysis_set.m.
function spec = local_kinematics_behaviour_spec()
    spec = { ...
        'right_ankle_*[angle]', ...
        'right_knee_*[angle]', ...
        'right_hip_*[angle]', ...
        'left_ankle_*[angle]', ...
        'left_knee_*[angle]', ...
        'left_hip_*[angle]'};
end

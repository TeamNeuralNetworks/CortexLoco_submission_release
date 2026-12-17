%% CSP_RUN_PLS PLS lag analysis for one dataset. Computes. Draws only when asked.
%
%   results = csp_run_pls('m0023_s01_runway')
%   results = csp_run_pls('m0023_s01_runway', 'params', csp_params_pls('n_shuffle', 200))
%   [results, longTable] = csp_run_pls('m0023_s01_runway', 'save', false)
%   results = csp_run_pls(D, 'save', false, 'render', true)   % and draw them
%
% Answers: which behaviour does each neuron jointly predict, and at what delay?
%
% Three population models are fitted:
%   zero-lag     instantaneous activity only
%   optimal-lag  each neuron entered at its own best lag
%   all-lag      every lag of every neuron (upper bound on available information)
% The zero -> optimal gap measures how much temporal delay matters; the
% optimal -> all gap says whether one lag per neuron is enough.
%
% OPTIONS
%   'params'          csp_params_pls() struct
%   'dataset_params'  csp_params_dataset() struct
%   'save'            write the artifact (default true)
%   'render'          draw this analysis's manifest figures afterwards, via
%                     csp_show (default false). The figures are drawn from the
%                     returned struct, so the same call works later on a stored
%                     artifact -- nothing here needs the fit to be fresh.
%
% OUTPUT
%   results    schema 'csp.results.pls/6', with .provenance
%   longTable  tidy: one row per (cluster x behaviour x lag)
%
% SPEED
% The default runs 200 surrogates for corrected p-values. Set n_shuffle = 0
% explicitly for a fast descriptive run with no inferential output.
%
% BOUNDARIES
% Neural smoothing and lagging use the wider ephys support stored around each
% behaviour segment. Targets remain restricted to observed behaviour, and no
% predictor can cross an ephys segment. Outer CV uses trial-contained,
% step-scaled blocks; cv_unit='trial' retains the stricter sensitivity mode.
%
% Author: Antoine Valera

function [results, longTable] = csp_run_pls(datasetRef, varargin)
    opts = local_parse(varargin{:});
    params = opts.params;

    ds = csp_load_dataset(datasetRef, 'params', opts.dataset_params);
    fprintf('csp_run_pls: %s\n', ds.dataset_id);
    runTimer = tic;

    design = csp_pls_design(ds, params);
    [foldIndex, cvInfo] = csp_pls_cv(design, params);
    % Real-time alignment for the analysis rows, kept only so a figure can read
    % it back directly rather than rebuilding the Dataset -- the same reason
    % csp_run_event_kernel keeps results.analysis_time.
    analysisTime = ds.time(design.analysis_rows);

    %% joint multi-output analysis
    [pls2, traces] = csp_pls2_analysis(design, foldIndex, params);

    %% optional segment-circular surrogate nulls
    pls2.null = csp_pls2_null(design, foldIndex, pls2, params);

    %% assemble the results struct
    results = struct();
    results.schema      = csp_results_schema('pls');
    results.dataset_id  = ds.dataset_id;
    results.recording_id = ds.recording_id;
    results.condition   = ds.condition;
    results.mouse_id    = ds.mouse_id;
    results.session_id  = ds.session_id;

    results.cluster_ids  = design.cluster_ids;
    results.spike_counts = design.spike_counts;
    results.behaviours   = design.behaviours;
    results.lags_ms      = design.lags_ms;
    results.boundaries   = local_boundary_summary(design, foldIndex, cvInfo);

    % The canonical top-level PLS artifact means the joint-output model.
    results.ev           = pls2.per_neuron.lag_effect;
    results.best_lag_idx = pls2.per_neuron.best_lag_idx;
    results.best_lag_ms  = pls2.per_neuron.best_lag_ms;
    results.best_ev      = pls2.per_neuron.ev;
    results.preferred    = pls2.per_neuron.preferred;
    results.population   = pls2.population;
    results.pls2         = pls2;
    results.null         = pls2.null;

    % Kept so a figure can show observed-vs-predicted behaviour over a real
    % time window as a pure reader of the artifact, the same way
    % csp_run_event_kernel keeps results.observed_rate/predicted_rate: nothing
    % it draws requires the Dataset or design to still exist.
    results.analysis_rows = design.analysis_rows;
    results.analysis_time = analysisTime;
    results.observed_behaviour = traces.observed;
    results.predicted_behaviour_zero_lag    = traces.zero_lag;
    results.predicted_behaviour_optimal_lag = traces.optimal_lag;
    results.predicted_behaviour_all_lag     = traces.all_lag;

    results.provenance = csp_provenance( ...
        'inputs', {}, 'params', params, ...
        'params_id', csp_params_id(params, 'pls'));
    % The Dataset is the real input; record its identity and provenance rather than
    % re-hashing the raw files it already accounts for.
    results.provenance.dataset_id = ds.dataset_id;
    results.provenance.dataset_provenance = ds.provenance;

    longTable = csp_pls_long_table(results);

    fprintf(['csp_run_pls: %s done in %.1fs -- %d neurons x %d behaviours x %d lags, ' ...
             'PLS2 population EV (zero/opt/all) = %.3f / %.3f / %.3f\n'], ...
        ds.dataset_id, toc(runTimer), numel(results.cluster_ids), ...
        numel(results.behaviours), numel(results.lags_ms), ...
        pls2.population.zero_lag_joint_ev, ...
        pls2.population.optimal_lag_joint_ev, ...
        pls2.population.all_lag_joint_ev);

    if opts.save
        csp_write_results('pls', results, longTable);
    end

    % Drawing is delegated to csp_show, which reads the manifest and calls the same
    % csp_fig_* functions csp_make_all_figures would. Nothing is drawn here, so a
    % figure never depends on having just run the fit.
    if opts.render
        csp_show(results);
    end
end

%% LOCAL_PARSE Name/value options: 'params', 'dataset_params', 'save', 'render'.
function opts = local_parse(varargin)
    opts = csp_parse_options( ...
        struct('params', [], 'dataset_params', [], 'save', true, 'render', false), ...
        'csp_run_pls', varargin, csp_no_draw_hint('pls'));
    if isempty(opts.params);         opts.params = csp_params_pls();         end
    if isempty(opts.dataset_params); opts.dataset_params = csp_params_dataset(); end
end

%% LOCAL_BOUNDARY_SUMMARY Auditable accounting for segment-aware analysis rows.
function summary = local_boundary_summary(design, foldIndex, cvInfo)
    rows = design.analysis_rows;
    summary = struct();
    summary.n_total_clusters = design.n_total_clusters;
    summary.n_excluded_min_spikes = design.n_excluded_min_spikes;
    summary.n_total_rows = design.n_timepoints;
    summary.n_analysis_rows = numel(rows);
    summary.n_behaviour_rows = nnz(design.segment_id > 0);
    summary.n_ephys_context_rows = ...
        nnz(design.ephys_segment_id > 0 & design.segment_id == 0);
    summary.segment_edge_crop_samples = design.segment_edge_crop_samples;
    summary.segment_edge_crop_ms = design.segment_edge_crop_samples / design.sr * 1000;
    summary.n_requested_behaviour_rows = design.n_requested_target_rows;
    summary.n_cropped_rows = design.n_cropped_target_rows;
    summary.n_excluded_support_rows = design.n_requested_target_rows - numel(rows);
    summary.n_excluded_rows = summary.n_behaviour_rows - numel(rows);
    summary.excluded_fraction = summary.n_excluded_rows / summary.n_behaviour_rows;
    summary.n_segments = numel(unique(design.segment_id(design.segment_id > 0)));
    summary.n_trials = numel(unique(design.trial_id(rows)));
    summary.n_folds = numel(unique(foldIndex));
    summary.rows_per_fold = accumarray(foldIndex, 1)';
    summary.cv = cvInfo;
end

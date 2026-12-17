%% CSP_RUN_KINEMATICS_BATCH Run the June/July continuous PLS preset (joint angles).
%
%   report = csp_run_kinematics_batch()
%   report = csp_run_kinematics_batch('n_shuffle', 0, 'render', false)
%
% A thin preset over csp_run_analysis_set('behaviour_set', 'kinematics',
% 'analyses', {'pls'}, ...): ports the target selection from commit 9fa7069
% into the restructured Dataset/Results pipeline -- six bilateral hindlimb
% joint angles, behaviour smoothing disabled, matching the historical preset.
% Replaces the old csp_run_joint_angles_mouse_x_batch. The historical preset
% also included mouse-x position/speed/acceleration as three more targets;
% those are dropped -- back1_x (the "mouse-x" marker) is still read as raw
% data, just no longer a PLS target itself, since it's what the joint angles
% and X-coordinates are normalized against (csp_segment_behaviour.m).
%
% The restructured PLS reports the same three population model classes:
% zero-lag, optimal-lag and all-lag. It is not numerically identical to the
% old paper_pls_lag_analysis implementation: the current implementation fits
% each target separately and selects lags inside held-out folds, whereas the
% old implementation used a joint multi-output coordinate-descent lag search.
%
% See csp_run_analysis_set.m for what gets written where -- everything from
% one call lands in its own runs/<timestamp>_kinematics/ folder.
%
% OPTIONS
%   every csp_run_analysis_set option except 'behaviour_set' and 'analyses'
%   (built from 'event_kernel' below, defaulting to {'pls'}): 'datasets',
%   'n_shuffle', 'rebuild_datasets', 'render', 'multiple_comparison',
%   'min_spikes_source', 'segment_edge_crop_ms', 'tau_decay', 'kernel_length',
%   'keep_runs', 'run_label'. This validated preset now defaults
%   min_spikes_source to 'legacy_ref_table' so neuron inclusion matches the
%   reference-table spike counts by default. Unlike csp_run_analysis_set's own
%   onset path, this preset never sees a 'psth_mode' -- kinematics has no PSTH
%   step -- so the last three stay at their modern defaults (0, 5, 25) unless a
%   caller (such as csp_demo_all under legacy_psth) passes the
%   legacy-consistent values explicitly, to keep this sweep's neuron population
%   and smoothing comparable to a legacy onset sweep run alongside it.
%
%   'event_kernel'        also run the event-kernel encoding model on these
%                          same continuous joint-angle channels (default
%                          false, so the historical PLS-only preset is
%                          unchanged unless asked for). Its cycle-period guard
%                          reads the dataset's own onset events regardless of
%                          behaviour_set, so it stays meaningful on continuous
%                          channels; see csp_event_kernel_design.m. Forwards
%                          'kernel_window', 'kernel_window_source' and
%                          'kernel_positioning_root' when set. A positioned run
%                          here needs a kinematics PLS (not an onset one) under
%                          'kernel_positioning_root', since the window is
%                          placed from the same channels the kernel fits.
%   'kernel_window'        forwarded to csp_run_analysis_set (default 'fixed')
%   'kernel_window_source' forwarded to csp_run_analysis_set (default 'pls')
%   'kernel_positioning_root' forwarded to csp_run_analysis_set
%
%   'step_amplitude'            also run csp_run_kinematic_step_amplitude
%                                afterwards, into this same run's figures/group/,
%                                with its per-step, per-pair and summary tables
%                                in this run's tables/ (default true). It reuses this call's own
%                                'datasets', 'min_spikes_source', 'tau_decay',
%                                'kernel_length' and 'segment_edge_crop_ms', so
%                                its neuron population and kernel always match
%                                this sweep's; 'render' also gates its figures.
%                                It refits the kinematics PLS2 model itself
%                                (csp_pls2_analysis discards the held-out
%                                prediction this needs), so this roughly
%                                doubles the sweep's PLS compute -- set false
%                                to skip it.
%   'step_amplitude_alpha'       max-stat FWER-corrected significance a
%                                (neuron, behaviour) pair must clear (at its
%                                own peak lag, read from this same call's own
%                                'pls' step) to enter that analysis
%                                (default 0.05; see csp_run_kinematic_step_amplitude)
%   'group_map'                  also run csp_run_kinematic_group_map afterwards
%                                (default true): one dot per behaviour (mean lag,
%                                mean EV, 2D SEM, dot area scaled by neuron count),
%                                once for kinematics and once for onset, axis-matched
%                                to Fig. 5D's own onset population map so all three can
%                                be overlaid. Saved directly under runs/, not this
%                                run's own figures/. Pass onset_results_root to pin
%                                the onset side explicitly; otherwise this errors if
%                                more than one onset run could satisfy the request.
%   'group_pie'                  also draw the Fig. 6E kinematic
%                                channel-preference pies from this run's saved
%                                PLS Results (default true). Unlike Fig. 5E,
%                                these include no PSTH intersection panels.
%   'onset_results_root'         explicit onset batch results_root (the report.results_root
%                                from csp_run_onset_batch / csp_run_analysis_set) to use
%                                for the group-map onset side. Default '' means auto-
%                                discovery is only allowed when it is unambiguous.
%   'onset_correlation'          also draw Fig. 6D, the individual-neuron
%                                kinematics-vs-onset EV scatter (default true),
%                                via csp_run_kinematic_onset_correlation, reading
%                                THIS run's own just-written reference-table
%                                snapshot (report.reference_table_path) -- which
%                                already carries forward the latest onset
%                                columns, since every augmentation reads the
%                                latest snapshot before adding its own. Saved
%                                to runs/group/, not this run's own figures/
%                                (see csp_run_kinematic_onset_correlation.m).
%                                Set false for a kinematics-only sweep with no
%                                onset run to compare against yet.
%   'global_model_correlation'   also draw Fig. S6.1A, the population-level
%                                (PLS2 global model) kinematics-vs-onset
%                                comparison (default true), via
%                                csp_run_global_model_kinematic_onset, reading
%                                THIS run's own just-written
%                                global_model_summary.tsv. Saved to
%                                runs/group/, same reasoning as
%                                'onset_correlation'. Set false alongside it
%                                for a kinematics-only sweep.
%
% Author: Charlotte Bichara, Antoine Valera

function report = csp_run_kinematics_batch(varargin)
    defaults = struct( ...
        'datasets', 'all', ...
        'n_shuffle', 200, ...
        'rebuild_datasets', false, ...
        'render', true, ...
        'multiple_comparison', 'max_stat_fwer', ...
        'min_spikes_source', 'legacy_ref_table', ...
        'segment_edge_crop_ms', 0, ...
        'tau_decay', 5, ...
        'kernel_length', 25, ...
        'event_kernel', false, ...
        'kernel_window', 'fixed', ...
        'kernel_window_source', 'pls', ...
        'kernel_positioning_root', '', ...
        'keep_runs', Inf, ...
        'run_label', '', ...
        'step_amplitude', true, ...
        'step_amplitude_alpha', 0.05, ...
        'group_map', true, ...
        'group_pie', true, ...
        'onset_results_root', '', ...
        'onset_correlation', true, ...
        'global_model_correlation', true);
    opts = csp_parse_options(defaults, 'csp_run_kinematics_batch', varargin);

    analyses = {'pls'};
    if opts.event_kernel
        analyses{end+1} = 'event_kernel';
    end
    report = csp_run_analysis_set('behaviour_set', 'kinematics', 'analyses', analyses, ...
        'datasets', opts.datasets, 'n_shuffle', opts.n_shuffle, ...
        'rebuild_datasets', opts.rebuild_datasets, 'render', opts.render, ...
        'multiple_comparison', opts.multiple_comparison, ...
        'min_spikes_source', opts.min_spikes_source, ...
        'segment_edge_crop_ms', opts.segment_edge_crop_ms, ...
        'tau_decay', opts.tau_decay, 'kernel_length', opts.kernel_length, ...
        'kernel_window', opts.kernel_window, 'kernel_window_source', opts.kernel_window_source, ...
        'kernel_positioning_root', opts.kernel_positioning_root, ...
        'keep_runs', opts.keep_runs, 'run_label', opts.run_label);

    % Runs inside the SAME csp_begin_run session csp_run_analysis_set just
    % used (its CSP_RESULTS_ROOT/CSP_FIGURES_ROOT env vars are still active),
    % so this lands in that run's own figures/group/ without any extra
    % path plumbing here.
    if opts.step_amplitude
        report.step_amplitude = csp_run_kinematic_step_amplitude( ...
            'datasets', opts.datasets, 'significance_alpha', opts.step_amplitude_alpha, ...
            'min_spikes_source', opts.min_spikes_source, ...
            'tau_decay', opts.tau_decay, 'kernel_length', opts.kernel_length, ...
            'segment_edge_crop_ms', opts.segment_edge_crop_ms, ...
            'render', opts.render);
    end

    if opts.group_map && opts.render
        datasetIds = csp_resolve_datasets(opts.datasets);
        report.group_map = csp_run_kinematic_group_map(report.results_root, datasetIds, ...
            'onset_results_root', opts.onset_results_root);
    end

    if opts.group_pie && opts.render
        datasetIds = csp_resolve_datasets(opts.datasets);
        report.group_pie = csp_run_kinematic_group_pie(report.results_root, datasetIds);
    end

    if opts.onset_correlation && opts.render
        report.onset_correlation = csp_run_kinematic_onset_correlation( ...
            'ref_table_path', report.reference_table_path);
    end

    if opts.global_model_correlation && opts.render
        report.global_model_correlation = csp_run_global_model_kinematic_onset( ...
            'global_model_table_path', report.global_model_table_path);
    end
end

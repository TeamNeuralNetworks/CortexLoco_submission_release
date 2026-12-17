function params = locomotor_analysis_config()
%LOCOMOTOR_ANALYSIS_CONFIG Unified configuration for PSTH and PLS analyses.
% Settings are grouped under params.psth and params.pls. The scripts use
% params.runtime.psth and params.runtime.pls as compact compatibility views.

params = struct();

%% Shared Recording And Behaviour Selection
% These fields are the single source of truth for both PSTH export and PLS.
% Recordings are slots into params.psth.recordings.loco/ladder, not raw
% mouse IDs: use 2 for one recording, [1,3,5] for a subset, or
% 1:numel(params.psth.recordings.loco) for every configured recording.
% Conditions use 1 = Catwalk and 2 = Ladder: use 1 for Catwalk only, 2 for
% Ladder only, or [1,2] for both conditions.
% Event behaviours use 1 = R swing, 2 = R stance, 3 = L swing, 4 = L stance:
% use one index for one behaviour, [1,2] for the two right-limb behaviours,
% or 1:4 for all behaviours.
% paper_pls_lag_analysis runs one recording x one condition and uses the
% first selected recording/condition. group_pls_lag_analysis uses the full
% selected vectors.
params.shared.selection.recording_indices = [1:7];
params.shared.selection.condition_indices = [1,2];
params.shared.selection.behaviour_indices = [1,2,3,4];
params.shared.selection.condition_labels = {'Catwalk', 'Ladder'};
params.shared.selection.event_labels = {'R swing','R stance','L swing','L stance'};
params.shared.selection.observation_labels = {'Swing R', 'Stance R', 'Swing L', 'Stance L'};

%% Shared Data Products
% Empty eventlock_pls_source_file means the project data folder file named
% eventlock_pls_source.mat. PSTH writes this file; PLS reads the same file.
params.shared.data.eventlock_pls_source_file = '';
% Relative eventlock_psth_table_file values are resolved inside the project
% data folder. PSTH reloads this table as its source, updates it, and saves
% it back on exit when enabled.
params.shared.data.eventlock_psth_table_file = 'eventlock_psth_table_4events.mat';
params.shared.data.auto_prepare_pls_source = true;

%% Shared Behaviour Bout Margins
% Used by PLS pause masking and residualization. Keep these together so the
% behavioural time masks stay coupled when PSTH/PLS are run as one workflow.
params.shared.behaviour_bouts.gap_ms = 500;
params.shared.behaviour_bouts.pre_ms = 200;
params.shared.behaviour_bouts.post_ms = 200;

%% PSTH Analysis - Execution Scope
params.psth.execution.random_seed = 12345;     % Base seed used to derive deterministic sub-seeds
params.psth.execution.iteration_indices = 1;   % Outer-loop repetitions to execute

%% PSTH Analysis - Display And Save Flags
params.psth.display.save_fig = 0;              % Save correlation figures to disk
params.psth.display.save_fig3 = 0;             % Save heatmaps and firing-rate summary figures
params.psth.display.save_fig6 = 0;             % Save scatter / stride summary figures
params.psth.display.plot_raster = 0;           % Show diagnostic spike raster plots for phase analyses
params.psth.display.plot_speed = 0;            % Show locomotor speed diagnostics
params.psth.display.correl_fr = 0;             % Run firing-rate correlation analyses
params.psth.display.plot_steps = 0;            % Show detected step intervals on mocap traces
params.psth.display.stride_measure = 0;        % Compute stride-measure summary outputs
params.psth.display.plot_heatmap_fr = 1;       % Show DTW-warped firing-rate heatmaps
params.psth.display.plot_phase_figures = 1;    % Show FRalignStepsDTW raster/PSTH and polar summary figures
params.psth.display.binary = 0;                % Use binary event regressors when enabled downstream
params.psth.display.z_thresh = 1.96;           % Nominal z-threshold used by older plotting code

%% PSTH Analysis - Phase-Lock Analysis
params.psth.phase_lock.enabled = 1;            % Enable DTW-based phase-lock analysis block
params.psth.phase_lock.shuffle_count = 2000;   % Null shuffles for phase-lock z-score estimation

%% PSTH Analysis - Plot Colors
params.psth.colors.left_swing = [204,0,204]/255;
params.psth.colors.left_stance = [76,0,153]/255;

%% Shared Causal Smoothing Kernel
% PLS always uses this kernel for causal behavioural/neural smoothing. PSTH
% can optionally use the same kernel for spike counts before event locking.
params.shared.causal_kernel.tau_rise = 1;      % 10 ms at 100 Hz
params.shared.causal_kernel.tau_decay = 2;     % 20 ms at 100 Hz
params.shared.causal_kernel.length = 10;       % 100 ms support

%% PSTH Analysis - Sampling And Smoothing
params.psth.sampling.sigma_detrend = 0.3;          % 300 ms smoothing for detrending
params.psth.sampling.sigma_smooth = 0.02;          % 20 ms smoothing for firing rate
params.psth.sampling.firing_rate_bin_size = 0.02;  % Bin used for firing-rate traces
params.psth.sampling.cluster_spike_threshold = 20; % Minimum spikes for cluster summaries
params.psth.sampling.spike_count_bin_size = 0.01;  % 10 ms bins for event-locked spike counts
params.psth.sampling.fs_mocap = 200;               % Mocap sampling rate in Hz
params.psth.sampling.fs_ephys = 20000;             % Electrophysiology sampling rate in Hz
params.psth.sampling.kinematic_smoothing_window = 10; % Moving-average width for mocap traces

%% PSTH Analysis - Event-Locked Statistics
params.psth.statistics.shuffle_count = 200;          % Circular-shift shuffles for the event-lock null
params.psth.statistics.smooth_bins = 3;              % Gaussian smoothing width in PSTH bins
params.psth.statistics.z_threshold_percentile = 95;  % Shuffle max |z| percentile for FWE threshold
params.psth.statistics.window_seconds = 0.4;         % 400 ms on each side of the event
params.psth.statistics.min_aligned_spike_count = 20; % Minimum aligned spikes before trusting estimates
params.psth.statistics.apply_spike_kernel_smoothing = 0; % Set to 1 to match PLS predictors exactly

%% PSTH Analysis - PLS Source Export
params.psth.export.enabled = 1;             % Save PLS-ready raw events/spikes from this preprocessing path

%% PSTH Analysis - Recording Sets
% Legacy alternatives kept here as guidance when expanding the cohort.
% recording_loco = [1,8,0,16,18,19,21,23,24]; % 14 == 0 until TTL issue solved
% recording_ladder = [0,10,15,16,18,20,21,23,0];
params.psth.recordings.loco = [1,8,16,18,19,21,23];
params.psth.recordings.ladder = [0,10,16,18,20,21,23];

%% PSTH Analysis - Gait Binning
params.psth.gait.per_phase_swing = 1/5;   % Fractional bin width used to bin spikes during swing
params.psth.gait.per_phase_stance = 1/20; % Fractional bin width used to bin spikes during stance
params.psth.gait.added_window_frames = 0; % Extra pre-swing frames when reconstructing full steps

%% PSTH Analysis - Mocap Segment Quality Filters
params.psth.mocap_quality.min_nan_frames = 10;       % 50 ms at 200 Hz
params.psth.mocap_quality.min_interval_frames = 200; % 1 second at 200 Hz

%% PSTH Analysis - Pause Detection
params.psth.pause.speed_threshold = 50;             % Threshold for body speed
params.psth.pause.min_duration_seconds = 0.4;       % Minimum pause duration
params.psth.pause.exclusion_enabled = 1;%;1            % Exclude long low-speed pauses from stance handling
params.psth.pause.min_retained_stance_seconds = 0.05; % Minimum stance duration retained after pause trimming
params.psth.pause.plot_diagnostics = 0;             % Show pause-detection debug plots

%% PSTH Analysis - Peak Detection
params.psth.peak_detection.step_peak_prominence = 15;
params.psth.peak_detection.step_peak_min_distance = 5;
params.psth.peak_detection.special_step_peak_mouse = 26;
params.psth.peak_detection.special_step_peak_condition = 1;
params.psth.peak_detection.special_step_peak_trial = 7;
params.psth.peak_detection.special_step_peak_prominence = 10;
params.psth.peak_detection.special_step_peak_min_distance = 5;
params.psth.peak_detection.left_step_peak_prominence = 5;
params.psth.peak_detection.left_swing_peak_prominence = 15;
params.psth.peak_detection.left_swing_min_peak_distance = 5;

%% PSTH Analysis - Step Outlier Rules
params.psth.step_outliers.swing_multiplier = 3;

%% PSTH Analysis - Recording-Specific Metadata Quirks
params.psth.recording_quirks.special_depth_column_rec_index = 7;
params.psth.recording_quirks.default_depth_column = 5;
params.psth.recording_quirks.special_depth_column = 7;
params.psth.recording_quirks.special_trial_selection_offset_rec_index = 3;
params.psth.recording_quirks.special_trial_selection_offset_condition = 2;
params.psth.recording_quirks.special_trial_selection_offset = 11;

%% PSTH Analysis - Trial Lists Per Recording
params.psth.trial_selections = struct();
params.psth.trial_selections.r1 = 4:13;
params.psth.trial_selections.r2 = 1;
params.psth.trial_selections.r8 = [2,3,6:8,10];
params.psth.trial_selections.r10 = [4,7,10,13,14,15,16];
params.psth.trial_selections.r14 = 3:10;
params.psth.trial_selections.r15 = [12:19,21:22,24:25,27:29,33];
params.psth.trial_selections.r16.catwalk = [1:6,9:13];
params.psth.trial_selections.r16.ladder = [21:25,30:31];
params.psth.trial_selections.r18.catwalk = [4:11,13,15:18,20];
params.psth.trial_selections.r18.ladder = [24,25,27:29,31:34];
params.psth.trial_selections.r19 = [1:7,10];
params.psth.trial_selections.r20 = 1:16;
params.psth.trial_selections.r21.catwalk = 1:12;
params.psth.trial_selections.r21.ladder = 13:21;
params.psth.trial_selections.r23.catwalk = [1:5,7:10];
params.psth.trial_selections.r23.ladder = 21:26;
params.psth.trial_selections.r24 = 1:13;

%% PSTH Analysis - Task Labels Per Recording
params.psth.task_labels = struct();
params.psth.task_labels.r1.defaultWGO = 'Catwalk';
params.psth.task_labels.r2.defaultWGO = 'Obstacle';
params.psth.task_labels.r3.defaultWGO = 'Ladder';
params.psth.task_labels.r8.defaultWGO = 'Catwalk';
params.psth.task_labels.r10.defaultWGO = 'Ladder';
params.psth.task_labels.r14.catwalkTrialMax = 10;
params.psth.task_labels.r14.catwalkWGO = 'Catwalk';
params.psth.task_labels.r14.otherWGO = 'Obstacle';
params.psth.task_labels.r15.defaultWGO = 'Ladder';
params.psth.task_labels.r16.catwalkTrialMax = 20;
params.psth.task_labels.r16.catwalkWGO = 'Catwalk';
params.psth.task_labels.r16.otherWGO = 'Ladder';
params.psth.task_labels.r18.catwalkTrialMax = 20;
params.psth.task_labels.r18.catwalkWGO = 'Catwalk';
params.psth.task_labels.r18.otherWGO = 'Ladder';
params.psth.task_labels.r19.defaultWGO = 'Catwalk';
params.psth.task_labels.r20.defaultWGO = 'Ladder';
params.psth.task_labels.r21.catwalkTrialMax = 12;
params.psth.task_labels.r21.catwalkWGO = 'Catwalk';
params.psth.task_labels.r21.otherWGO = 'Ladder';
params.psth.task_labels.r23.catwalkTrialMax = 10;
params.psth.task_labels.r23.catwalkWGO = 'Catwalk';
params.psth.task_labels.r23.ladderTrialMin = 21;
params.psth.task_labels.r23.ladderWGO = 'Ladder';
params.psth.task_labels.r24.catwalkTrialMax = 13;
params.psth.task_labels.r24.catwalkWGO = 'Catwalk';

%% PSTH Analysis - Trial-Specific Time Windows
params.psth.trial_windows = struct();
params.psth.trial_windows.r2.t5 = [11.2,13];
params.psth.trial_windows.r2.t6 = [21.6,23.6];
params.psth.trial_windows.r2.t7 = [9.7,12.5];
params.psth.trial_windows.r2.t8 = [32.7,34.8];
params.psth.trial_windows.r2.t9 = [6.3,8.7];
params.psth.trial_windows.r8.t2 = [30,32];
params.psth.trial_windows.r8.t3 = [35.3,39];
params.psth.trial_windows.r8.t6 = [53.9,57];
params.psth.trial_windows.r8.t7 = [45.5,50];
params.psth.trial_windows.r8.t8 = [41.3,42.5];
params.psth.trial_windows.r8.t10 = [20.7,26];
params.psth.trial_windows.r10.t7 = [59.4,65];
params.psth.trial_windows.r10.t16 = [9.6,14];
params.psth.trial_windows.r15.t12 = [34.4,35.5];
params.psth.trial_windows.r15.t14 = [27.5,29.5];
params.psth.trial_windows.r15.t15 = [10,12.6];
params.psth.trial_windows.r15.t21 = [64.5,66];
params.psth.trial_windows.r15.t22 = [22.6,24.5];
params.psth.trial_windows.r15.t24 = [5.2,8.6];
params.psth.trial_windows.r15.t29 = [34,41.8];
params.psth.trial_windows.r15.t32 = [4,7];
params.psth.trial_windows.r15.t33 = [10,12];
params.psth.trial_windows.r16.t3 = [11.6,13.5];
params.psth.trial_windows.r16.t4 = [0.005,5];
params.psth.trial_windows.r19.t4 = [16,20];
params.psth.trial_windows.r19.t5 = [10.8,19];
params.psth.trial_windows.r19.t7 = [11.6,13.5];
params.psth.trial_windows.r20.t1 = [8,23];
params.psth.trial_windows.r20.t2 = [25.5,30];
params.psth.trial_windows.r20.t3 = [6,15];
params.psth.trial_windows.r20.t5 = [44,51];
params.psth.trial_windows.r20.t7 = [28,34];
params.psth.trial_windows.r20.t8 = [5,15];
params.psth.trial_windows.r20.t10 = [18,23];
params.psth.trial_windows.r20.t12 = [7,11];
params.psth.trial_windows.r20.t13 = [6,13];
params.psth.trial_windows.r20.t15 = [11,14];
params.psth.trial_windows.r21.t4 = [6.4,7.5];
params.psth.trial_windows.r21.t14 = [5,7];
params.psth.trial_windows.r24.t2 = [23,41];
params.psth.trial_windows.r24.t7 = [25.5,27];

%% PLS Analysis - Model And Cross-Validation
params.pls.model.lag_range = -40:40;
params.pls.model.min_valid_tp = 100;
params.pls.model.min_spikes_individual = 20;
params.pls.model.max_pls_components = 10;
params.pls.model.pls_component_rule = 'one_se';
params.pls.model.population_lag_max_passes = 3;
params.pls.model.population_lag_n_restarts_observed = 2;
params.pls.model.population_lag_n_restarts_null = 1;
params.pls.model.freeze_n_comp_during_lag_search = true;
params.pls.cross_validation.k_fold = 5;
params.pls.cross_validation.cv_block_size = 200;
params.pls.cross_validation.inner_folds = 4;

%% PLS Analysis - Permutation Statistics
params.pls.statistics.seed = 42;
params.pls.statistics.alpha = 0.05;
params.pls.statistics.n_shuffle = 50;
params.pls.statistics.null_block_size = [];
params.pls.statistics.null_optimize_lags = true;
params.pls.statistics.use_parallel = []; % Empty = auto-detect in paper_pls_lag_analysis

%% PLS Analysis - Signal Smoothing
params.pls.smoothing.sr = 100;
params.pls.smoothing.smooth_behavior_targets = true;
params.pls.smoothing.smooth_neural_predictors = true;

%% PLS Analysis - Pause Mask
params.pls.pause.apply_mask = true;

%% PLS Analysis - Residualization
params.pls.residualization.ridge_lambda = 0.1;

%% PLS Analysis - Figures
params.pls.figure.example_window_s = 12;
params.pls.figure.save_pdf = true;
params.pls.figure.output_dir = ''; % Empty = folder containing paper_pls_lag_analysis.m
params.pls.figure.suffix = '';     % Empty = default_figure_suffix(cfg)

%% PLS Analysis - Comparison Figure Defaults
params.pls.compare.animal_mode = 'aggregate';

%% PLS Analysis - Figure Style
params.pls.figure_style = struct();
params.pls.figure_style.font_name       = 'Helvetica';
params.pls.figure_style.font_size       = 7;
params.pls.figure_style.title_size      = 8;
params.pls.figure_style.line_width      = 1.0;
params.pls.figure_style.thin_line       = 0.5;
params.pls.figure_style.marker_size     = 4;
params.pls.figure_style.single_col_cm   = 8.8;
params.pls.figure_style.double_col_cm   = 18.0;
params.pls.figure_style.beh_colors      = [0.20 0.47 0.80; 0.80 0.36 0.27; 0.35 0.70 0.55; 0.75 0.50 0.75];
params.pls.figure_style.raw_color       = [0.45 0.45 0.45];
params.pls.figure_style.unique_color    = [0.85 0.20 0.20];
params.pls.figure_style.null_color      = [0.70 0.70 0.70];
params.pls.figure_style.zero_lag_color  = [0.45 0.62 0.84];
params.pls.figure_style.opt_lag_color   = [0.85 0.42 0.22];
params.pls.figure_style.all_lag_color   = [0.35 0.70 0.38];
params.pls.figure_style.ns_marker_color = [0.65 0.65 0.65];
params.pls.figure_style.pause_mask_color = [0.85 0.85 0.85];
params.pls.figure_style.pause_mask_alpha = 0.35;

%% Runtime Views
params.runtime.psth = local_build_psth_runtime(params);
params.runtime.pls = local_build_pls_runtime(params);
end

function cfg = local_build_psth_runtime(params)
cfg = struct();
behaviour_indices = local_validate_behaviour_indices(params);
cfg.randomSeed = params.psth.execution.random_seed;
cfg.iterationIndices = params.psth.execution.iteration_indices;
cfg.recordingIndices = params.shared.selection.recording_indices;
cfg.conditionIndices = params.shared.selection.condition_indices;
cfg.conditions = params.shared.selection.condition_labels;
cfg.behaviourIndices = behaviour_indices;
cfg.allOnsetLabels = params.shared.selection.event_labels;
cfg.allObservationLabels = params.shared.selection.observation_labels;
cfg.onsetLabels = params.shared.selection.event_labels(behaviour_indices);
cfg.observationLabels = params.shared.selection.observation_labels(behaviour_indices);

cfg.saveFig = params.psth.display.save_fig;
cfg.saveFig3 = params.psth.display.save_fig3;
cfg.saveFig6 = params.psth.display.save_fig6;
cfg.plotRaster = params.psth.display.plot_raster;
cfg.plotSpeed = params.psth.display.plot_speed;
cfg.correlFR = params.psth.display.correl_fr;
cfg.plotSteps = params.psth.display.plot_steps;
cfg.strideMeasure = params.psth.display.stride_measure;
cfg.plotHeatmapFR = params.psth.display.plot_heatmap_fr;
cfg.plotPhaseFigures = params.psth.display.plot_phase_figures;
cfg.binary = params.psth.display.binary;
cfg.zThresh = params.psth.display.z_thresh;

cfg.phaseLockAnalysis = params.psth.phase_lock.enabled;
cfg.phaseShuffleCount = params.psth.phase_lock.shuffle_count;
cfg.leftSwingColor = params.psth.colors.left_swing;
cfg.leftStanceColor = params.psth.colors.left_stance;

cfg.sigmaDetrend = params.psth.sampling.sigma_detrend;
cfg.sigmaSmooth = params.psth.sampling.sigma_smooth;
cfg.firingRateBinSize = params.psth.sampling.firing_rate_bin_size;
cfg.clusterSpikeThreshold = params.psth.sampling.cluster_spike_threshold;
cfg.spikeCountBinSize = params.psth.sampling.spike_count_bin_size;
cfg.fsMocap = params.psth.sampling.fs_mocap;
cfg.fsEphys = params.psth.sampling.fs_ephys;
cfg.kinematicSmoothingWindow = params.psth.sampling.kinematic_smoothing_window;

cfg.eventPsthShuffleCount = params.psth.statistics.shuffle_count;
cfg.eventPsthSmoothBins = params.psth.statistics.smooth_bins;
cfg.eventPsthZThresholdPercentile = params.psth.statistics.z_threshold_percentile;
cfg.psthWindowSeconds = params.psth.statistics.window_seconds;
cfg.minAlignedSpikeCount = params.psth.statistics.min_aligned_spike_count;
cfg.applySpikeKernelSmoothing = params.psth.statistics.apply_spike_kernel_smoothing;
cfg.kernelTauRise = params.shared.causal_kernel.tau_rise;
cfg.kernelTauDecay = params.shared.causal_kernel.tau_decay;
cfg.kernelLength = params.shared.causal_kernel.length;

cfg.exportPlsSource = params.psth.export.enabled;
cfg.plsSourceOutputPath = params.shared.data.eventlock_pls_source_file;
cfg.psthTableSourcePath = params.shared.data.eventlock_psth_table_file;
cfg.recordingLoco = params.psth.recordings.loco;
cfg.recordingLadder = params.psth.recordings.ladder;
cfg.perPhaseSwing = params.psth.gait.per_phase_swing;
cfg.perPhaseStance = params.psth.gait.per_phase_stance;
cfg.addedWindowFrames = params.psth.gait.added_window_frames;

cfg.minNanFrames = params.psth.mocap_quality.min_nan_frames;
cfg.minIntervalFrames = params.psth.mocap_quality.min_interval_frames;
cfg.pauseSpeedThreshold = params.psth.pause.speed_threshold;
cfg.pauseMinDurationSeconds = params.psth.pause.min_duration_seconds;
cfg.pauseExclusionEnabled = params.psth.pause.exclusion_enabled;
cfg.pauseMinRetainedStanceSeconds = params.psth.pause.min_retained_stance_seconds;
cfg.plotPauseDiagnostics = params.psth.pause.plot_diagnostics;

cfg.stepPeakProminence = params.psth.peak_detection.step_peak_prominence;
cfg.stepPeakMinDistance = params.psth.peak_detection.step_peak_min_distance;
cfg.specialStepPeakMouse = params.psth.peak_detection.special_step_peak_mouse;
cfg.specialStepPeakCondition = params.psth.peak_detection.special_step_peak_condition;
cfg.specialStepPeakTrial = params.psth.peak_detection.special_step_peak_trial;
cfg.specialStepPeakProminence = params.psth.peak_detection.special_step_peak_prominence;
cfg.specialStepPeakMinDistance = params.psth.peak_detection.special_step_peak_min_distance;
cfg.leftStepPeakProminence = params.psth.peak_detection.left_step_peak_prominence;
cfg.leftSwingPeakProminence = params.psth.peak_detection.left_swing_peak_prominence;
cfg.leftSwingMinPeakDistance = params.psth.peak_detection.left_swing_min_peak_distance;
cfg.swingOutlierMultiplier = params.psth.step_outliers.swing_multiplier;

cfg.specialDepthColumnRecIndex = params.psth.recording_quirks.special_depth_column_rec_index;
cfg.defaultDepthColumn = params.psth.recording_quirks.default_depth_column;
cfg.specialDepthColumn = params.psth.recording_quirks.special_depth_column;
cfg.specialTrialSelectionOffsetRecIndex = params.psth.recording_quirks.special_trial_selection_offset_rec_index;
cfg.specialTrialSelectionOffsetCondition = params.psth.recording_quirks.special_trial_selection_offset_condition;
cfg.specialTrialSelectionOffset = params.psth.recording_quirks.special_trial_selection_offset;

cfg.trialSelections = params.psth.trial_selections;
cfg.taskLabels = params.psth.task_labels;
cfg.trialWindows = params.psth.trial_windows;
end

function cfg = local_build_pls_runtime(params)
cfg = struct();
behaviour_indices = local_validate_behaviour_indices(params);
condition_idx = params.shared.selection.condition_indices(1);
cfg.condition = lower(params.shared.selection.condition_labels{condition_idx});
cfg.animal_idx = params.shared.selection.recording_indices(1);
cfg.source_file = params.shared.data.eventlock_pls_source_file;
cfg.psth_table_file = params.shared.data.eventlock_psth_table_file;
cfg.auto_prepare_source = params.shared.data.auto_prepare_pls_source;
cfg.sr = params.pls.smoothing.sr;
cfg.all_observation_labels = params.shared.selection.observation_labels;
cfg.all_event_labels = params.shared.selection.event_labels;
cfg.all_observation_colors = params.pls.figure_style.beh_colors;
cfg.selected_observation_indices = behaviour_indices;
cfg.observation_labels = params.shared.selection.observation_labels(behaviour_indices);
cfg.observation_colors = params.pls.figure_style.beh_colors(behaviour_indices, :);
cfg.lag_range = params.pls.model.lag_range;
cfg.lag_ms = cfg.lag_range * (1000 / cfg.sr);

cfg.kFold = params.pls.cross_validation.k_fold;
cfg.cv_block_size = params.pls.cross_validation.cv_block_size;
cfg.null_block_size = params.pls.statistics.null_block_size;
cfg.inner_folds = params.pls.cross_validation.inner_folds;
cfg.max_pls_components = params.pls.model.max_pls_components;
cfg.pls_component_rule = params.pls.model.pls_component_rule;
cfg.population_lag_max_passes = params.pls.model.population_lag_max_passes;
cfg.population_lag_n_restarts_observed = params.pls.model.population_lag_n_restarts_observed;
cfg.population_lag_n_restarts_null = params.pls.model.population_lag_n_restarts_null;
cfg.freeze_n_comp_during_lag_search = params.pls.model.freeze_n_comp_during_lag_search;
cfg.min_valid_tp = params.pls.model.min_valid_tp;
cfg.alpha = params.pls.statistics.alpha;
cfg.n_shuffle = params.pls.statistics.n_shuffle;
cfg.null_optimize_lags = params.pls.statistics.null_optimize_lags;
cfg.use_parallel = params.pls.statistics.use_parallel;

cfg.smooth_behavior_targets = params.pls.smoothing.smooth_behavior_targets;
cfg.smooth_neural_predictors = params.pls.smoothing.smooth_neural_predictors;
cfg.tau_rise = params.shared.causal_kernel.tau_rise;
cfg.tau_decay = params.shared.causal_kernel.tau_decay;
cfg.kernel_length = params.shared.causal_kernel.length;

cfg.example_window_s = params.pls.figure.example_window_s;
cfg.min_spikes_individual = params.pls.model.min_spikes_individual;
cfg.seed = params.pls.statistics.seed;
cfg.apply_pause_mask = params.pls.pause.apply_mask;
cfg.pause_mask_gap_ms = params.shared.behaviour_bouts.gap_ms;
cfg.pause_mask_pre_ms = params.shared.behaviour_bouts.pre_ms;
cfg.pause_mask_post_ms = params.shared.behaviour_bouts.post_ms;
cfg.save_figures_pdf = params.pls.figure.save_pdf;
cfg.figure_output_dir = params.pls.figure.output_dir;
cfg.figure_suffix = params.pls.figure.suffix;
cfg.compare_animal_mode = params.pls.compare.animal_mode;
cfg.ridge_lambda = params.pls.residualization.ridge_lambda;
cfg.bout_gap_ms = params.shared.behaviour_bouts.gap_ms;
cfg.event_labels = cfg.observation_labels;
cfg.cv_folds = cfg.kFold;
end

function behaviour_indices = local_validate_behaviour_indices(params)
behaviour_indices = params.shared.selection.behaviour_indices(:)';
n_behaviours = numel(params.shared.selection.event_labels);
if isempty(behaviour_indices) || any(~isfinite(behaviour_indices)) || ...
		any(behaviour_indices ~= round(behaviour_indices)) || ...
		any(behaviour_indices < 1 | behaviour_indices > n_behaviours)
	error('locomotor_analysis_config:badBehaviourSelection', ...
		'params.shared.selection.behaviour_indices must contain integer indices between 1 and %d.', n_behaviours);
end
end

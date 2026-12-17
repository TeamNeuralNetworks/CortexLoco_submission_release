%% Analysis Overview
% ANALYSIS_KINEMATIC_VS_EPHYS_V5_EVENTLOCKPSTH2
% This script aligns locomotor events extracted from mocap recordings with
% spike trains from sorted extracellular recordings.
%
% Main goals:
% - Load recording metadata and cluster labels.
% - Iterate through selected recordings, conditions, trials, and valid
%   mocap sub-intervals.
% - Detect swing and stance epochs for each limb from kinematic traces.
% - Concatenate trial-wise spike times and event times into a common time
%   base.
% - Build event-locked spike matrices and compute PSTH-based timing metrics.
% - Optionally capture deterministic validation snapshots before shuffle-
%   based statistics are applied.
%
% Notes:
% - This is a script, not a function, so it relies on workspace variables
%   and helper scripts already available on the MATLAB path.
% - The validation path is activated by setting EVENTLOCK_CAPTURE_SNAPSHOT
%   before running the script.

plot_spk_kin = 0;
joint_angles = 0;
% Set to 1 to enable, 0 to disable
plot_event_lag = 1;

%% Load Recording Metadata And Global Analysis Parameters
% Load project-wide recording metadata and the table that will be updated
% with event-locking metrics for each cluster.
%% sync mocap recordings   % Doesn't include Event lock, just new time lock analysis
Recording_Database
%parfor (iteration = 1:27, 15)%iterations
[Maps_all_rec_catwalk_iter, Maps_all_rec_ladder_iter, ...
    nullDistributions_cat_iter, nullDistributions_lad_iter] = deal({});

%% Deterministic Analysis Configuration
% Load all tunable constants and curated recording tables from the unified
% PSTH/PLS configuration tree. analysisConfig is the PSTH runtime view.
analysisRoot = fileparts(fileparts(mfilename('fullpath')));
if exist('locomotor_analysis_config', 'file') ~= 2 && exist(analysisRoot, 'dir') == 7
    addpath(analysisRoot);
end
params = locomotor_analysis_config();
if exist('eventlock_psth_override', 'var') && isstruct(eventlock_psth_override)
    params = local_apply_eventlock_psth_override(params, eventlock_psth_override);
end
analysisConfig = params.runtime.psth;
eventPsthConfig = struct( ...
    'shuffleCount', analysisConfig.eventPsthShuffleCount, ...
    'smoothBins', analysisConfig.eventPsthSmoothBins, ...
    'zThresholdPercentile', analysisConfig.eventPsthZThresholdPercentile);

projectConfig = project_paths();
plsSourceOutputPath = resolve_eventlock_pls_source_file(analysisConfig.plsSourceOutputPath, projectConfig.projectDataRoot);
% [~, psthTablePath] = load_eventlock_psth_table( ...
%     'table_file', analysisConfig.psthTableSourcePath, ...
%     'data_dir', projectConfig.projectDataRoot);

% Fix the ambient RNG once for any remaining code path that still relies on
% global state. Random sections that must be order-independent use explicit
% per-case sub-seeds later in the script.
rng(analysisConfig.randomSeed, 'twister');
set(groot, 'defaultFigureColor', 'w');

sigmaDetrend = analysisConfig.sigmaDetrend;        % 300 ms smoothing for detrending
sigmaSmooth = analysisConfig.sigmaSmooth;          % 20 ms smoothing for firing rate

S=analysisConfig.firingRateBinSize; % BIN for firing rate   UNUSED
SS = analysisConfig.clusterSpikeThreshold;
binSize = analysisConfig.spikeCountBinSize;
Fs_bin = 1/binSize;
recordingLoco = analysisConfig.recordingLoco;
recordingLadder = analysisConfig.recordingLadder;
perPhase_swing = analysisConfig.perPhaseSwing;
perPhase_stance = analysisConfig.perPhaseStance;
spikeCountPerEvent = cell(7,2);
spikeCountPerAllEventSig = cell(7,2);


%% Iterate Over Analysis Repetitions
% The outer loop is kept for compatibility with earlier versions where
% multiple parameter sets or repetitions could be evaluated.
for iteration = analysisConfig.iterationIndices
    mean_all_step= load('mean_all_step_per_task_warped.mat');
    
    Onset_labels = analysisConfig.onsetLabels;
    save_fig = analysisConfig.saveFig; % saves correlations only
    save_fig3 = analysisConfig.saveFig3; % saves heatmaps, and FR only
    save_fig6 = analysisConfig.saveFig6; % saves Scatter step only
    
    if save_fig == 1 || save_fig6 == 1 || save_fig3 == 1
        certitude = input('Are you sure you want to save? (y/n): ', 's');
        if strcmpi(certitude, 'n')
            save_fig = 0;
            save_fig3 = 0;
            save_fig6 = 0;
        end
    end
            

    plot_raster = analysisConfig.plotRaster;
    plot_speed = analysisConfig.plotSpeed;
    correl_fr = analysisConfig.correlFR;
    plot_steps = analysisConfig.plotSteps;
    stride_measure = analysisConfig.strideMeasure;
    plot_heatmap_fr = analysisConfig.plotHeatmapFR;
    binary = analysisConfig.binary;
    z_thresh = analysisConfig.zThresh;
    peak_analysis = analysisConfig.phaseLockAnalysis;
    
    %% Event lag visualization: overlay red dots on DTW raster at anticipatory lag
    
    colLsw = analysisConfig.leftSwingColor;
    colLst = analysisConfig.leftStanceColor;

    eventLockSnapshotEnabled = exist('EVENTLOCK_CAPTURE_SNAPSHOT', 'var') && isequal(EVENTLOCK_CAPTURE_SNAPSHOT, true);
    if eventLockSnapshotEnabled
        eventLockSnapshot = eventlock_init_snapshot(mfilename, struct( ...
            'randomSeed', analysisConfig.randomSeed, ...
            'iterationIndices', analysisConfig.iterationIndices, ...
            'recordingIndices', analysisConfig.recordingIndices, ...
            'conditionIndices', analysisConfig.conditionIndices, ...
            'recordingLoco', recordingLoco, ...
            'recordingLadder', recordingLadder, ...
            'binSize', binSize, ...
            'Fs_bin', Fs_bin, ...
            'sigmaDetrend', sigmaDetrend, ...
            'sigmaSmooth', sigmaSmooth, ...
            'perPhase_swing', perPhase_swing, ...
            'perPhase_stance', perPhase_stance, ...
            'pauseExclusionEnabled', analysisConfig.pauseExclusionEnabled, ...
            'pauseSpeedThreshold', analysisConfig.pauseSpeedThreshold, ...
            'pauseMinDurationSeconds', analysisConfig.pauseMinDurationSeconds));
    end

    [All_time_trials, FR_filtered, Tagged_all_rec_ladder, Tagged_all_rec_catwalk, labelsMouse, ...
    AlignedSteps, Aligned_X_Steps, transition_idx, FR, alignedFR, FRmean, ...
    Maps_all_rec_FR_catwalk, Maps_all_rec_FR_ladder, Maps_all_rec_Z_catwalk, Maps_all_rec_Z_ladder, ...
    All_full_step_kinematic_catwalk, All_full_step_kinematic_ladder, ...
    All_swing_length_L_catwalk, All_swing_length_catwalk, All_swing_length_L_ladder, All_swing_length_ladder, ...
    All_swing_duration_catwalk, All_swing_duration_ladder, ...
    All_full_step_catwalk, All_full_step_ladder, spiketimes_all_catwalk, spiketimes_all_ladder, ...
    eventList_all_catwalk, eventList_all_ladder, nullDistributions_cat, nullDistributions_lad, ...
    cluster_ids_all_catwalk, cluster_ids_all_ladder, validTimeSegments_all_catwalk, validTimeSegments_all_ladder, ...
    recording_id_all_catwalk, recording_id_all_ladder, mouse_id_all_catwalk, mouse_id_all_ladder, ...
    session_id_all_catwalk, session_id_all_ladder, kinCorrPos_r, kinCorrPos_p, kinCorrVel_r, kinCorrVel_p, kinCorrN,...
    reliabilityRatio,group,deltaWindow,reliabilityRatioAllSig,Z_Best,eventGroupAllSig,NumFirstStep, Z_BestAllSig, deltaWindowFS, reliabilityRatioFS] = deal({});
    
    conditions = analysisConfig.conditions;
    
    %% Loop Over Recordings
    % Each recording is processed independently before condition-specific
    % outputs are stored in the containers above.
    count_all=0;  Criteria_Spk_number=[];
    firstStepLog = {};
    firstStepNeuronLog = {};
    videoFrameRate = 100; % Hz, read from the AVI header of mouse 0022 videos
    for rec = analysisConfig.recordingIndices
         [neuron_spikes,eventList] = deal({});

    
        if plot_heatmap_fr ==1
            fig33 = figure('Color','w');
        end
        
        All_Clusters_cat = {};
        All_Clusters_lad = {};
        All_depths_cat = {};
        All_depths_lad = {};
        depths = {};

        %% Loop Over Conditions For The Current Recording
        % Reset all condition-specific buffers that collect trial-wise
        % kinematics, spike times, and event timings.
        for condition = analysisConfig.conditionIndices
            [time_trials, All_St_time2L, All_Sw_time2L,All_Sw_time2,All_St_time2, full_time_mocap, firing_rate_BL, fr_concatenated,...
             All_spiketimes_trial, time_mocap_concatenated, fr_concatenated_no_warping, ...
             Z_foot_R_concatenated, Z_ankle_R_concatenated, Z_knee_R_concatenated, Z_hip_R_concatenated, ...
             Y_foot_R_concatenated, Y_ankle_R_concatenated, Y_knee_R_concatenated, Y_hip_R_concatenated, ...
             X_foot_R_concatenated, X_ankle_R_concatenated, X_knee_R_concatenated, X_hip_R_concatenated, ...
             Z_foot_L_concatenated, Z_ankle_L_concatenated, Z_knee_L_concatenated, Z_hip_L_concatenated, ...
             Y_foot_L_concatenated, Y_ankle_L_concatenated, Y_knee_L_concatenated, Y_hip_L_concatenated, ...
             X_foot_L_concatenated, X_ankle_L_concatenated, X_knee_L_concatenated, X_hip_L_concatenated, ...
             X_foot_RawR_concatenated,X_foot_RawL_concatenated,Z_foot_RawR_concatenated,Z_foot_RawL_concatenated,...
             Instant_3Dspeed_concatenated, Instant_3Dspeed_body_concatenated, detected_pause_concatenated, ...
             All_St_time_L, All_Sw_time_L, All_full_step_time_vec, swing_length_var,...
             All_full_step_kinematic, All_swing_length_L_concatenated, All_swing_length_concatenated, All_swing_duration_concatenated, ...
             All_spiketimes_step,transition_ref, transition_idx, step_per_trial, validTimeSegments,...
             All_Z_at_St_R,All_Z_at_St_L,All_X_at_St_R,All_X_at_St_L, All_isfirststep_R, All_isfirststep_L,...
             All_isfirststance_R, All_isfirststance_L, All_fsTrial_R, All_fsTrial_L, All_fsPause_R, All_fsPause_L] = deal([]);
            
           if condition == 1
               if recordingLoco(rec) == 0
                   continue
               end
           else
               if recordingLadder(rec) ==0
                   continue
               end
           end
    
            All_full_step =[]; All_full_stepL =[]; All_transition = [];All_transitionL = [];
            All_Sw_time_ephysT=[];All_St_time_ephysT=[];All_Sw_timeL_ephysT=[];All_St_timeL_ephysT=[];
            lifts =[]; 
    
            %% Initialize Optional Diagnostic Figures
            % These figures are only created when the corresponding display
            % flags are enabled above.
            if plot_steps == 1
                fig1 = figure('Color','w');
                tiledlayout('flow')
            end
    
            if plot_raster ==1
                fig_raster = figure('Color','w');
                figure(fig_raster)
            end
    
            
    
            Instant_3Dspeed_swing=[];
            Instant_3Dspeed_stance=[];
    
                %% Select The Recording Identifier For This Condition
                % Catwalk and ladder conditions map to separate curated arrays
                % of recording indices.
            if condition == 1
               recording = recordingLoco(rec);
               ladder_ON =0;
               if recordingLoco(rec) == 0
                   continue
               end
               
            else
               recording = recordingLadder(rec);
               ladder_ON =1;
               
            end
            labelsMouse{rec} = sprintf('Mouse %04d', mouse_name(recording));
    
            Mouse_name = mouse_name(recording); % Define mouse number
            session = session_mocap(recording);
        
            %% Load Sorted Spikes And Cluster Metadata
            % Keep only good clusters and recover their depth information
            % from the sorting export files.
            % extract FR
            path_sorted = List_Recordings{recording};
            spk = loadKSdir(path_sorted);
            clusters = spk.cids(spk.cgs ==2);
            
            if condition == 1
                All_Clusters_cat{rec} = clusters;
            else
                All_Clusters_lad{rec} = clusters;
            end
            [cldata, clheader, xlraw] = tsvread(fullfile(path_sorted,'cluster_info.tsv'));
            [~, idx] = ismember(clusters, cldata(:,1));
            
            if rec == analysisConfig.specialDepthColumnRecIndex
                depths.depth = cldata(idx,analysisConfig.specialDepthColumn);
            else
                depths.depth = cldata(idx,analysisConfig.defaultDepthColumn);
            end
    
            if condition == 1
                All_depths_cat{rec} = depths.depth;
            else
                All_depths_lad{rec} = depths.depth;
            end
            
            tableOpto=[];
            if exist(fullfile(path_sorted, 'EventOpto.mat'), 'file')
                % extract optotagging
                tableOpto = check_optotagging(path_sorted,recording);
                
            else
                % create list of zeros (no tag)
                tableOpto.optotagged(1:length(clusters))= zeros(length(clusters),1);
            end
            
            % set parameters
            fs_mocap= analysisConfig.fsMocap;
            fs_ephys= analysisConfig.fsEphys;
            
            
            C= linspecer(length(clusters));
            
            % to check that bin size are equivalent
            binsizestance = [];
            binsizeswing = []; 
            
            skipped=0;
            
            
            spk_stance= [];spk_swing= [];
            fr = [];
            freq_stance= [];
            freq_swing= [];
            nb_spk_per_swing= [];
            nb_spk_per_stance= [];
            count = 0;
            stride_length=[];
            Z_foot_R_all = [];X_foot_R_all = [];Y_foot_R_all = [];
            
            %% Choose Trials To Analyze For The Current Recording
            % Trial inclusion is manually curated per recording to skip bad
            % or irrelevant segments.
            rec_field = sprintf('r%d', recording);
            trials = analysisConfig.trialSelections.(rec_field);
            if isstruct(trials)
                if ladder_ON == 1
                    trials = trials.ladder;
                else
                    trials = trials.catwalk;
                end
            end
        
            %% Iterate Through Trials
            % cumulative_offset keeps a continuous time base across trials so
            % event times and spike times can be concatenated safely.
           cumulative_offset = 0;
            for trial = trials
                TF = [];
                trial_field = sprintf('t%d', trial);
                if isfield(analysisConfig.trialWindows, rec_field) && isfield(analysisConfig.trialWindows.(rec_field), trial_field)
                    TF = analysisConfig.trialWindows.(rec_field).(trial_field);
                end
                
                %% Define The Behavioral Context And Optional Trial Window
                % WGO stores the task label. TF optionally restricts analysis
                % to a manually selected locomotor period inside the trial.
                task_info = analysisConfig.taskLabels.(rec_field);
                if isfield(task_info, 'defaultWGO')
                    WGO = task_info.defaultWGO;
                elseif isfield(task_info, 'catwalkTrialMax') && trial <= task_info.catwalkTrialMax
                    WGO = task_info.catwalkWGO;
                elseif isfield(task_info, 'ladderTrialMin') && trial >= task_info.ladderTrialMin
                    WGO = task_info.ladderWGO;
                elseif isfield(task_info, 'otherWGO')
                    WGO = task_info.otherWGO;
                else
                    error('No task label configured for recording %d trial %d.', recording, trial);
                end
                
                
                %% Load Mocap Table (cache or xlsx fallback)
                trial_str   = sprintf('%02d', trial);
                mouse_str   = sprintf('%04d', Mouse_name);
                session_str = sprintf('%02d', session);
                mocap_table = load_mocap_table(mouse_str, session_str, trial_str);
                if isempty(mocap_table)
                    fprintf('Mocap not found, skipping rec %d session %d trial %d\n', ...
                        recording, session, trial);
                    skipped = skipped + 1;
                    continue;
                end
                
                % load TTL mocap
                data = load(fullfile(path_sorted,'ttl_mocap.mat'));
                duration_mocap = mocap_table.Var1(end)/fs_mocap;
                
                % Smooth Mocap data (fill gaps with moving average)
                SS_Kin = analysisConfig.kinematicSmoothingWindow; % Moving-average smoothing window for mocap traces
                
                ttl_mocap_on = data.ttl_mocap(1:2:end);
            
                %% Convert TTL Pulses To Mocap Time
                % TTL onsets define the alignment between electrophysiology
                % time and mocap time for each trial.
                durations = (ttl_mocap_on(2:2:end) - ttl_mocap_on(1:2:end-1)) / fs_ephys;
                
                ttl_mocap_on_s = ttl_mocap_on/fs_ephys; % in sec
            
                %% Split The Trial Into Valid NaN-Free Mocap Segments
                % Long NaN stretches are excluded so downstream step detection
                % only uses reliable kinematic intervals.
                % ── After TF is defined, split into NaN-free sub-intervals ─────────────
                % Get the full candidate frame range
                if isempty(TF)
                    nonNanValues = find(~isnan(mocap_table.left_foot_z));
                    TF_frames = [nonNanValues(1), nonNanValues(end)];
                else
                    if numel(TF) ~= 2
                        error('Trial window for recording %d trial %d must be [start end] seconds.', recording, trial);
                    end
                    TF_frames = [round(TF(1)*200), round(TF(end)*200)];
                end
                
                % Detect long NaN stretches in the raw foot Z signals within TF
                raw_L = mocap_table.left_foot_z(TF_frames(1):TF_frames(2));
                raw_R = mocap_table.right_foot_z(TF_frames(1):TF_frames(2));
                raw_back = mocap_table.back1_x(TF_frames(1):TF_frames(2));
                nan_mask = isnan(raw_L) | isnan(raw_R) | isnan(raw_back);
                
                min_nan_frames = analysisConfig.minNanFrames; % 50 ms at 200 Hz — adjust as needed

                if plot_spk_kin == 1 & rec == 5
                    min_nan_frames = 50;
                    warning('remove plot_spk_kin or change min_nan_frames if full run')
                end
                
                % Find starts/ends of NaN stretches
                nan_starts = strfind([0, nan_mask'], [0 1]);
                nan_ends   = strfind([nan_mask', 0], [1 0]);
                
                % Keep only long ones
                long_nan = (nan_ends - nan_starts + 1) >= min_nan_frames;
                nan_starts = nan_starts(long_nan);
                nan_ends   = nan_ends(long_nan);
                
                % Build valid sub-intervals (in absolute frame indices)
                interval_starts = TF_frames(1);
                interval_ends   = [];
                for k = 1:length(nan_starts)
                    interval_ends   = [interval_ends,   TF_frames(1) + nan_starts(k) - 2];
                    interval_starts = [interval_starts, TF_frames(1) + nan_ends(k)];
                end
                interval_ends = [interval_ends, TF_frames(2)];
                
                % Remove intervals that are too short (e.g. < 1 second = 200 frames)
                min_interval_frames = analysisConfig.minIntervalFrames; % 1 second at 200 Hz — adjust as needed
                valid = (interval_ends - interval_starts) >= min_interval_frames;
                interval_starts = interval_starts(valid);
                interval_ends   = interval_ends(valid);
                % ───────────────────────────────────────────────────────────────────────
                
                %% Iterate Over Valid Mocap Sub-Intervals
                % Each retained sub-interval is treated as an independent
                % locomotor segment inside the current trial.
                for sub = 1:length(interval_starts)
                    firing_rate=[];firing_rateWarped=[];
                    
                    %% Extract And Smooth Kinematic Coordinates
                    % Build smoothed x, y, and z trajectories for both limbs
                    % and the body over the current sub-interval.
                    time_Values = interval_starts(sub):interval_ends(sub);
                    time_mocap = mocap_table.Var1(time_Values(1):time_Values(end))./200;
                    X_foot_R_raw2 = mocap_table.right_foot_x(time_Values(1):time_Values(end))-min(mocap_table.right_foot_x(time_Values(1):time_Values(end)));
                    X_foot_R_raw = smooth(-X_foot_R_raw2,SS_Kin);
                    X_foot_L_raw2 = mocap_table.left_foot_x(time_Values(1):time_Values(end))-min(mocap_table.left_foot_x(time_Values(1):time_Values(end)));
                    X_foot_L_raw = smooth(-X_foot_L_raw2,SS_Kin);
                    X_body_raw = mocap_table.back1_x(time_Values(1):time_Values(end))-min(mocap_table.back1_x(time_Values(1):time_Values(end)));
                    X_body_raw = smooth(-X_body_raw,SS_Kin);

                    X_foot_R_raw3 = mocap_table.right_foot_x(time_Values(1):time_Values(end));
                    X_foot_L_raw3 = mocap_table.left_foot_x(time_Values(1):time_Values(end));
                    % Z coordinate min to zero
                    Z_foot_L2 = mocap_table.left_foot_z(time_Values(1):time_Values(end))-min(mocap_table.left_foot_z(time_Values(1):time_Values(end)));
                    Z_foot_L = smooth(Z_foot_L2,SS_Kin);
                    Z_foot_L3 = mocap_table.left_foot_z(time_Values(1):time_Values(end));
                    
                    Z_foot_R2 = mocap_table.right_foot_z(time_Values(1):time_Values(end))-min(mocap_table.right_foot_z(time_Values(1):time_Values(end)));
                    Z_foot_R = smooth(Z_foot_R2,SS_Kin);
                    Z_foot_R3 = mocap_table.right_foot_z(time_Values(1):time_Values(end));
                
                    Z_ankle_R2 = mocap_table.right_ankle_z(time_Values(1):time_Values(end))-min(mocap_table.right_ankle_z(time_Values(1):time_Values(end)));
                    Z_ankle_R = smooth(Z_ankle_R2,SS_Kin);
                
                    Z_knee_R2 = mocap_table.right_knee_z(time_Values(1):time_Values(end))-min(mocap_table.right_knee_z(time_Values(1):time_Values(end)));
                    Z_knee_R = smooth(Z_knee_R2,SS_Kin);
                
                    Z_hip_R2 = mocap_table.right_hip_z(time_Values(1):time_Values(end))-min(mocap_table.right_hip_z(time_Values(1):time_Values(end)));
                    Z_hip_R = smooth(Z_hip_R2,SS_Kin);
                
                    Z_ankle_L2 = mocap_table.left_ankle_z(time_Values(1):time_Values(end))-min(mocap_table.left_ankle_z(time_Values(1):time_Values(end)));
                    Z_ankle_L = smooth(Z_ankle_L2,SS_Kin);
                
                    Z_knee_L2 = mocap_table.left_knee_z(time_Values(1):time_Values(end))-min(mocap_table.left_knee_z(time_Values(1):time_Values(end)));
                    Z_knee_L = smooth(Z_knee_L2,SS_Kin);
                
                    Z_hip_L2 = mocap_table.left_hip_z(time_Values(1):time_Values(end))-min(mocap_table.left_hip_z(time_Values(1):time_Values(end)));
                    Z_hip_L = smooth(Z_hip_L2,SS_Kin);
        
                    Z_body2 =  mocap_table.back1_z(time_Values(1):time_Values(end))-min(mocap_table.back1_z(time_Values(1):time_Values(end)));
                    Z_body = smooth(Z_body2,SS_Kin);
                    % X coordinates normalize to tail
                    X_foot_L2 = mocap_table.left_foot_x(time_Values(1):time_Values(end))-mocap_table.back1_x(time_Values(1):time_Values(end));
                    X_foot_L = smooth(-X_foot_L2,SS_Kin);
                    
                    X_foot_R2 = mocap_table.right_foot_x(time_Values(1):time_Values(end))-mocap_table.back1_x(time_Values(1):time_Values(end));
                    X_foot_R = smooth(-X_foot_R2,SS_Kin);
                
                    X_ankle_R2 = mocap_table.right_ankle_x(time_Values(1):time_Values(end))-mocap_table.back1_x(time_Values(1):time_Values(end));
                    X_ankle_R = smooth(-X_ankle_R2,SS_Kin);
                
                    X_knee_R2 = mocap_table.right_knee_x(time_Values(1):time_Values(end))-mocap_table.back1_x(time_Values(1):time_Values(end));
                    X_knee_R = smooth(-X_knee_R2,SS_Kin);
                
                    X_hip_R2 = mocap_table.right_hip_x(time_Values(1):time_Values(end))-mocap_table.back1_x(time_Values(1):time_Values(end));
                    X_hip_R = smooth(-X_hip_R2,SS_Kin);
                
                    X_ankle_L2 = mocap_table.left_ankle_x(time_Values(1):time_Values(end))-mocap_table.back1_x(time_Values(1):time_Values(end));
                    X_ankle_L = smooth(-X_ankle_L2,SS_Kin);
                
                    X_knee_L2 = mocap_table.left_knee_x(time_Values(1):time_Values(end))-mocap_table.back1_x(time_Values(1):time_Values(end));
                    X_knee_L = smooth(-X_knee_L2,SS_Kin);
                
                    X_hip_L2 = mocap_table.left_hip_x(time_Values(1):time_Values(end))-mocap_table.back1_x(time_Values(1):time_Values(end));
                    X_hip_L = smooth(-X_hip_L2,SS_Kin);
                    
                    % Y coordinates  raw?
                    Y_foot_L2 = mocap_table.left_foot_y(time_Values(1):time_Values(end));
                    Y_foot_L = smooth(Y_foot_L2,SS_Kin);
                    
                    Y_foot_R2 = mocap_table.right_foot_y(time_Values(1):time_Values(end));
                    Y_foot_R = smooth(Y_foot_R2,SS_Kin);
                
                    Y_ankle_R2 = mocap_table.right_ankle_y(time_Values(1):time_Values(end));
                    Y_ankle_R = smooth(Y_ankle_R2,SS_Kin);
                
                    Y_knee_R2 = mocap_table.right_knee_y(time_Values(1):time_Values(end));
                    Y_knee_R = smooth(Y_knee_R2,SS_Kin);
                
                    Y_hip_R2 = mocap_table.right_hip_y(time_Values(1):time_Values(end));
                    Y_hip_R = smooth(Y_hip_R2,SS_Kin);
                
                    Y_ankle_L2 = mocap_table.left_ankle_y(time_Values(1):time_Values(end));
                    Y_ankle_L = smooth(Y_ankle_L2,SS_Kin);
                
                    Y_knee_L2 = mocap_table.left_knee_y(time_Values(1):time_Values(end));
                    Y_knee_L = smooth(Y_knee_L2,SS_Kin);
                
                    Y_hip_L2 = mocap_table.left_hip_y(time_Values(1):time_Values(end));
                    Y_hip_L = smooth(Y_hip_L2,SS_Kin);
        
                    Y_body2 =  mocap_table.back1_y(time_Values(1):time_Values(end));
                    Y_body = smooth(Y_body2,SS_Kin);
    
                    if joint_angles == 1
                        % Compute Hip, Knee, And Ankle Joint Angles (3D)
                        % Angle at each joint is the angle (in degrees) between the
                        % two adjacent segments, computed from the full 3D (X,Y,Z)
                        % marker coordinates via local_joint_angle_3d.
                        %   Ankle angle: vertex = ankle,  segments = knee-ankle & ankle-foot
                        %   Knee angle : vertex = knee,   segments = hip-knee  & knee-ankle
                        %   Hip angle  : vertex = hip,    segments = body-hip  & hip-knee
                        Angle_ankle_R = local_joint_angle_3d([X_knee_R, Y_knee_R, Z_knee_R], ...
                            [X_ankle_R, Y_ankle_R, Z_ankle_R], ...
                            [X_foot_R,  Y_foot_R,  Z_foot_R]);
                        Angle_knee_R  = local_joint_angle_3d([X_hip_R,  Y_hip_R,  Z_hip_R], ...
                            [X_knee_R, Y_knee_R, Z_knee_R], ...
                            [X_ankle_R, Y_ankle_R, Z_ankle_R]);
                        Angle_hip_R   = local_joint_angle_3d([X_body_raw, Y_body, Z_body], ...
                            [X_hip_R,  Y_hip_R,  Z_hip_R], ...
                            [X_knee_R, Y_knee_R, Z_knee_R]);
    
                        Angle_ankle_L = local_joint_angle_3d([X_knee_L, Y_knee_L, Z_knee_L], ...
                            [X_ankle_L, Y_ankle_L, Z_ankle_L], ...
                            [X_foot_L,  Y_foot_L,  Z_foot_L]);
                        Angle_knee_L  = local_joint_angle_3d([X_hip_L,  Y_hip_L,  Z_hip_L], ...
                            [X_knee_L, Y_knee_L, Z_knee_L], ...
                            [X_ankle_L, Y_ankle_L, Z_ankle_L]);
                        Angle_hip_L   = local_joint_angle_3d([X_body_raw, Y_body, Z_body], ...
                            [X_hip_L,  Y_hip_L,  Z_hip_L], ...
                            [X_knee_L, Y_knee_L, Z_knee_L]);
                    end
                    
                    
                    % window_baseline = [ttl_mocap_on_s(Baseline_trial)+Baseline_time(1); ttl_mocap_on_s(Baseline_trial)+Baseline_time(2)];
                    if rec == analysisConfig.specialTrialSelectionOffsetRecIndex & condition == analysisConfig.specialTrialSelectionOffsetCondition
                        trial_sel = trial-analysisConfig.specialTrialSelectionOffset;
                    else
                        trial_sel = trial;
                    end
                    
                    %% Bin Spikes Inside The Current Mocap Window
                    % Spike times are aligned both to the local trial onset
                    % and to the global concatenated time base.
                    window = [ttl_mocap_on_s(trial_sel)+(time_Values(1)/fs_mocap); ttl_mocap_on_s(trial_sel)+(time_Values(end)/fs_mocap)];
        
                    edges = window(1):S:window(2);
                    % edges_BL2 = window_baseline(1):S:window_baseline(1)+5; % 5 sec of baseline
                    spiketimes_all = [];
                    spiketimes_trial =[];
                    window_mocap = [ttl_mocap_on_s(trial_sel)+(time_Values(1)/fs_mocap); ttl_mocap_on_s(trial_sel)+(time_Values(end)/fs_mocap)];
                    for i = 1:length(clusters)
                        spike_times = spk.st(spk.clu == clusters(i));
                        fr_temp{i} = spike_times(spike_times >= window(1) & spike_times <= window(2))-ttl_mocap_on_s(trial_sel); % Aligned to trial onset
                        spiketimes_all{i} = spike_times;
        
                        firing_rate(i,:) = histcounts(spike_times, edges);
                        % firing_rate_BL(i,:) = histcounts(spk.st(spk.clu == clusters(i)),edges_BL2);
        
                        orig_time = linspace(0, 1, length(firing_rate(i,:)));
                        % New time vector for interpolation
                        new_time = linspace(0, 1, length(time_mocap));
                        % Interpolate speed to new time points
                        firing_rateWarped(i,:) = interp1(orig_time, firing_rate(i,:), new_time, 'linear');
    
                        spiketimes_trial_ = spike_times(spike_times >= window_mocap(1) & spike_times <= window_mocap(2));
                        spiketimes_trial{i} = spiketimes_trial_ - window_mocap(1) + cumulative_offset;
        
                    end
                            %% Compute Whole-Body And Foot Speed
                            % Instantaneous speed is derived from finite differences
                            % of the smoothed trajectories.
                    % Instant 3D speed whole trial
                    dt = diff(time_mocap);
        
                    % Velocity 
                    Vx = diff(X_foot_R_raw) ./ dt;
                    Vy = diff(Y_foot_R) ./ dt;
                    Vz = diff(Z_foot_R) ./ dt;
        
                    Instant_3Dspeed = [0; sqrt(Vx.^2 + Vy.^2 + Vz.^2)]; % zreo shifts speed to make it same size as kin and fr (diff donc remove une case a chaque loop et autrement, risque de decallage)
                    
                    % Velocity 
                    Vx = diff(X_body_raw) ./ dt;
                    Vy = diff(Y_body) ./ dt;
                    Vz = diff(Z_body) ./ dt;
        
                    Instant_3Dspeed_body = [0; sqrt(Vx.^2 + Vy.^2 + Vz.^2)];
                    
                    % Define parameters for pause
                    speed_threshold = analysisConfig.pauseSpeedThreshold;  % Threshold for speed
                    min_duration = analysisConfig.pauseMinDurationSeconds*fs_mocap; % Minimum consecutive time points below threshold
                    
                    % Identify points where speed is below the threshold
                    below_threshold = Instant_3Dspeed_body' < speed_threshold;
                    
                    % Find consecutive segments below threshold
                    start_idx = strfind([0 below_threshold], [0 1]); % Find start indices
                    end_idx = strfind([below_threshold 0], [1 0]);   % Find end indices
                  
                    valid_intervals = find((end_idx - start_idx + 1) >= min_duration);
                    
                    % Store results
                    detected_pause = time_mocap([start_idx(valid_intervals); end_idx(valid_intervals)]);
                    detected_pause_frames = [start_idx(valid_intervals)', end_idx(valid_intervals)'];

                    if analysisConfig.plotPauseDiagnostics == 1 && ~isempty(detected_pause_frames)
                        figure('Color','w');
                        hold on
                        plot(time_mocap, Instant_3Dspeed_body, 'k', 'LineWidth', 1.2)
                        yline(speed_threshold, '--r', 'Pause threshold', 'LineWidth', 1)
                        yMaxPause = max(Instant_3Dspeed_body);
                        for pauseIdx = 1:size(detected_pause_frames,1)
                            x0 = time_mocap(detected_pause_frames(pauseIdx,1));
                            x1 = time_mocap(detected_pause_frames(pauseIdx,2));
                            rectangle('Position', [x0, 0, x1-x0, yMaxPause], ...
                                'FaceColor', [0.2, 0.2, 0.2, 0.15], ...
                                'EdgeColor', 'none');
                        end
                        xlabel('Time in trial (s)')
                        ylabel('Body speed')
                        title(sprintf('Detected pauses | mouse %04d trial %02d sub %d', Mouse_name, trial, sub))
                        box on
                    end
                    
        
                    %% Detect Swing And Stance Epochs For Each Limb
                    % Peaks and troughs in x-position are paired into swing
                    % and stance intervals for left and right limbs.
                    % detect Steps
                
                    for side = ["L","R"]
                        % Assign foot data to generic variables
                        if side == "R"
                            X_foot = X_foot_R;
                            Y_foot = Y_foot_R;
                            Z_foot = Z_foot_R;
                        else
                            X_foot = X_foot_L;
                            Y_foot = Y_foot_L;
                            Z_foot = Z_foot_L;
                        end
                        % pad = 30;
                        % X_padded = [X_foot(end:-1:end-pad+1); X_foot; X_foot(1:pad)];
                        % 
                        % [Py, Px] = findpeaks(X_padded, 'MinPeakProminence', 15);
                        % [Py2, Px2] = findpeaks(-X_padded, 'MinPeakProminence', 15, 'MinPeakDistance', 5);
                        % 
                        % if Mouse_name == 26 & condition ==1  & trial == 7
                        %     [Py, Px] = findpeaks(X_padded, 'MinPeakProminence', 10);
                        %     [Py2, Px2] = findpeaks(-X_padded, 'MinPeakProminence', 10, 'MinPeakDistance', 5);
                        % end
                        % 
                        % % Shift back and clip to valid range
                        % Px  = Px  - pad;  Px  = Px( Px >= 1 & Px <= length(X_foot));
                        % Px2 = Px2 - pad;  Px2 = Px2(Px2 >= 1 & Px2 <= length(X_foot));
                        % 
                        % % Remove peaks/troughs too close to the edges (<400ms = 80 frames)
                        % edge_margin = round(0.4 * fs_mocap); % 80 frames
                        % Px  = Px( Px  > edge_margin & Px  <= length(X_foot) - edge_margin);
                        % Px2 = Px2(Px2 > edge_margin & Px2 <= length(X_foot) - edge_margin);
                    
                        [Py, Px] = findpeaks(X_foot, 'MinPeakProminence', analysisConfig.stepPeakProminence);
                        [Py2, Px2] = findpeaks(-X_foot, 'MinPeakProminence', analysisConfig.stepPeakProminence, 'MinPeakDistance', analysisConfig.stepPeakMinDistance);

                        if Mouse_name == analysisConfig.specialStepPeakMouse & condition == analysisConfig.specialStepPeakCondition  & trial == analysisConfig.specialStepPeakTrial
                            [Py, Px] = findpeaks(X_foot, 'MinPeakProminence', analysisConfig.specialStepPeakProminence);
                            [Py2, Px2] = findpeaks(-X_foot, 'MinPeakProminence', analysisConfig.specialStepPeakProminence, 'MinPeakDistance', analysisConfig.specialStepPeakMinDistance);
                        end
                        
                        if side == "R"
                            lifts = [lifts; ttl_mocap_on_s(trial_sel) + time_mocap(Px)];
                        end
                    
                        
                    
                        Px = sort(Px);
                        Px2 = sort(Px2);
                    
                        idx_swing = {};
                        idx_stance = {};
                        sw1 = 0; st1 = 0;
                        ii = 1; j = 1;
                        if isempty(Px) | isempty(Px2)
                            continue
                        end
                        if Px(1) < Px2(1)
                            while ii <= length(Px) && j <= length(Px2)
                                st1 = st1 + 1;
                                idx_stance{st1} = Px(ii):Px2(j);
                                if j < length(Px2) && ii < length(Px)
                                    sw1 = sw1 + 1;
                                    idx_swing{sw1} = Px2(j):Px(ii+1);
                                end
                                ii = ii + 1;
                                j = j + 1;
                            end
                        else
                            while ii <= length(Px) && j <= length(Px2)
                                sw1 = sw1 + 1;
                                idx_swing{sw1} = Px2(j):Px(ii);
                                if ii < length(Px) && j < length(Px2)
                                    st1 = st1 + 1;
                                    idx_stance{st1} = Px(ii):Px2(j+1);
                                end
                                ii = ii + 1;
                                j = j + 1;
                            end
                        end
                    
                        % Remove only the samples that overlap detected body-speed pauses.
                        if analysisConfig.pauseExclusionEnabled == 1 && ~isempty(detected_pause_frames)
                            minRetainedStanceFrames = max(1, round(analysisConfig.pauseMinRetainedStanceSeconds * fs_mocap));
                            idx_stance = local_remove_pause_frames_from_stances(idx_stance, detected_pause_frames, minRetainedStanceFrames);
                        end
                    
                        % Remove fake swings (too long)
                        swing_length = cellfun(@length, idx_swing);
                        med_swing = median(swing_length);
                        to_rmv = find(swing_length > med_swing + analysisConfig.swingOutlierMultiplier * med_swing);
                        idx_swing(to_rmv) = [];
                    
                        % Only keep the right foot variables for downstream use
                        if side == "L"
                            idx_swing_L = idx_swing;
                            idx_stance_L = idx_stance;
                            idx_swing =[];
                            idx_stance=[];
                        end
                    end
        
                    % All_swing_length = [All_swing_length, cellfun(@length, idx_swing)];
                    % All_swing_length_L = [All_swing_length_L, cellfun(@length, idx_swing_L)];

                    if isempty(idx_swing) | isempty(idx_stance)
                        continue
                    end

                    %% Cache Trial-Level Signals For Later Concatenation
                    % Keep the current spike trains and step-wise kinematics
                    % so they can be merged across sub-intervals and trials.
                    count = count+1;
                    time_trials(count) =cumulative_offset;
                    for i = 1:length(clusters)
                        fr{count, i} = fr_temp{i};
                    end
        
                    for i = 1:length(Px2)-1
                        Z_foot_R_all{count, i} = Z_foot(Px2(i):Px2(i+1));
                        X_foot_R_all{count, i} = X_foot(Px2(i):Px2(i+1));
                        Y_foot_R_all{count, i} = Y_foot(Px2(i):Px2(i+1));
                    end

                    %% Optionally Plot Detected Steps
                    % This diagnostic panel overlays limb trajectories, body
                    % speed, and detected gait epochs for visual inspection.
                    if plot_steps ==1
                        figure(fig1);
                        ax = nexttile;
                        %subplot(length(trials),1,count)
                        hold on
                    
                    
                        % for xl = 1:length(clusters)
                        %     hold on
                        %     if length(fr{count,xl})>0
                        %         scatter(fr{count,xl},xl*ones(length(fr{count,xl}),1),'+','MarkerEdgeColor',C(xl,:))
                        %     end
                        % end
                        % plot(time_mocap,X_foot_R,'b','LineWidth',2)
                        % plot(time_mocap,X_foot_L,'c','LineWidth',2)
                        plot(time_mocap,Z_foot_L,'c','LineWidth',2)
                        plot(time_mocap,Z_foot_R,'b','LineWidth',2)
                        %plot(time_mocap,Instant_3Dspeed_body,'r')
                        for pauseIdx = 1:size(detected_pause_frames,1)
                            x0 = time_mocap(detected_pause_frames(pauseIdx,1));
                            x1 = time_mocap(detected_pause_frames(pauseIdx,2));
                            rectangle('Position', [x0, 0, x1-x0, max(X_foot_R)], ...
                                'FaceColor', [0.2, 0.2, 0.2, 0.18], ...
                                'EdgeColor', 'none');
                        end
                        
                        hold on
                    end
                    for i = 1:length(idx_stance) 
                        if plot_steps ==1
                            hold on
                            h = rectangle('Position', [time_mocap(idx_stance{i}(1)), 0, length(idx_stance{i})/fs_mocap,  max(X_foot_R)], ...
                                'FaceColor', [0, 0, 0, 0.7], ...
                                'FaceAlpha',0.2, ...
                                'EdgeColor','none');
                        end
                            % Instant 3D speed
                            dt = diff(time_mocap(idx_stance{i}));
        
                            % Velocity 
                            Vx = diff(X_foot_R_raw(idx_stance{i})) ./ dt;
                            Vy = diff(Y_foot_R(idx_stance{i})) ./ dt;
                            Vz = diff(Z_foot_R(idx_stance{i})) ./ dt;
        
                            Instant_3Dspeed_stance{count}{i} = sqrt(Vx.^2 + Vy.^2 + Vz.^2);
                    end
                    for i = 1:length(idx_swing)
                        if plot_steps ==1
                            hold on
                            h = rectangle('Position', [time_mocap(idx_swing{i}(1)), 0, length(idx_swing{i})/fs_mocap,  max(X_foot_R)], ...
                                'FaceColor', [1, 0, 0, 0.7], ...
                                'FaceAlpha',0.2, ...
                                'EdgeColor','none');
                            
                        end
                            stride_length = [stride_length; X_foot_R(idx_swing{i}(end))-X_foot_R(idx_swing{i}(1))];
                            periodSw = time_mocap(idx_swing{i}(end))-time_mocap(idx_swing{i}(1));
                            binsizeswing = [binsizeswing perPhase_swing*periodSw];
        
                            % Instant 3D speed
                            dt = diff(time_mocap(idx_swing{i}));
        
                            % Velocity 
                            Vx = diff(X_foot_R_raw(idx_swing{i})) ./ dt;
                            Vy = diff(Y_foot_R(idx_swing{i})) ./ dt;
                            Vz = diff(Z_foot_R(idx_swing{i})) ./ dt;
        
                            Instant_3Dspeed_swing{count}{i} =  sqrt(Vx.^2 + Vy.^2 + Vz.^2); 
                    end
    
                    for i = 1:length(idx_stance_L) 
                        if plot_steps ==1
                            hold on
                            h = rectangle('Position', [time_mocap(idx_stance_L{i}(1)), max(X_foot_R), length(idx_stance_L{i})/fs_mocap,  10], ...
                                'FaceColor', [0, 0, 0, 0.7], ...
                                'EdgeColor','none');
                        end
    
                    end
                    for i = 1:length(idx_swing_L)
                        if plot_steps ==1
                            hold on
                            h = rectangle('Position', [time_mocap(idx_swing_L{i}(1)), max(X_foot_R), length(idx_swing_L{i})/fs_mocap,  10], ...
                                'FaceColor', [1, 0, 0, 0.7], ...
                                'EdgeColor','none');
                            
                        end
                    end
                    
                    
                    
                    if plot_steps ==1
                       XX=sprintf('trial %02d  sub %d', trial, sub);
                       title(XX) 
                       xlim([time_mocap(1) time_mocap(end)])
                    end
%%
                    if joint_angles == 1
                        % Plot Hip, Knee, And Ankle Angles Aligned With The Kinematic Tile Above
                        % New tile placed right next to the foot-Z / speed tile in
                        % the same 'flow' tiledlayout (fig1), with its x-axis
                        % linked to time_mocap so panning/zooming stay in sync.
                        if plot_steps ==1
                            figure(fig1);
                            %axAngle = nexttile;
                            hold on
                            plot(time_mocap, Angle_hip_R,   'Color',[0.85 0.33 0.10],'LineWidth',2)
                            plot(time_mocap, Angle_knee_R,  'Color',[0.00 0.45 0.74],'LineWidth',2)
                            plot(time_mocap, Angle_ankle_R, 'Color',[0.47 0.67 0.19],'LineWidth',2)
                            plot(time_mocap, Angle_hip_L,   '--','Color',[0.85 0.33 0.10],'LineWidth',1.2)
                            plot(time_mocap, Angle_knee_L,  '--','Color',[0.00 0.45 0.74],'LineWidth',1.2)
                            plot(time_mocap, Angle_ankle_L, '--','Color',[0.47 0.67 0.19],'LineWidth',1.2)
                            for pauseIdx = 1:size(detected_pause_frames,1)
                                x0 = time_mocap(detected_pause_frames(pauseIdx,1));
                                x1 = time_mocap(detected_pause_frames(pauseIdx,2));
                                rectangle('Position', [x0, 0, x1-x0, 180], ...
                                    'FaceColor', [0.2, 0.2, 0.2, 0.15], ...
                                    'EdgeColor', 'none');
                            end
                            ylabel('Joint angle (deg)')
                            xlabel('Time in trial (s)')
                            legend({'Hip R','Knee R','Ankle R','Hip L','Knee L','Ankle L'}, ...
                                'Location','eastoutside','Box','off')
                            title(sprintf('Joint angles | trial %02d  sub %d', trial, sub))
                            xlim([time_mocap(1) time_mocap(end)])
                            ylim([0 180])
                            box on
                            %linkaxes([ax, axAngle], 'x')
                        end
                    end
                    
                          %% Reconstruct Complete Right-Limb Steps
                          % Pair the detected right swing and stance intervals to
                          % build complete steps and extract within-step spikes.
                    % reconstitue les pas complets pour concat : attention
                    % timepoints are aligned to full seesion, not indiv trials
                    yes_pas = 0;transition=[];full_step=[];left_pos_during_right_steps=[];Sw_time_raw=[];St_time_raw=[];
                    St_time_L=[];Sw_time_L=[];full_step_kinematic=[];All_swing_length=[];All_swing_duration=[];full_step_time_vec=[];Sw_time2=[];St_time2=[];z_at_stance=[];x_at_stance=[];
                    spiketimes_step =[];Sw_time_ephysT=[];St_time_ephysT=[]; Added_window = analysisConfig.addedWindowFrames;
                    for pas = 1: length(idx_swing)
                        for st = 1:length(idx_stance)
                            if ismember(idx_swing{pas}(end), idx_stance{st})
                                yes_pas = yes_pas+1;
                                full_step{yes_pas} = ttl_mocap_on_s(trial_sel)+time_mocap(idx_swing{pas}(1):idx_stance{st}(end));
                                Sw_time_ephysT{yes_pas} = ttl_mocap_on_s(trial_sel)+time_mocap(idx_swing{pas}(1));
                                St_time_ephysT{yes_pas} = ttl_mocap_on_s(trial_sel)+time_mocap(idx_stance{st}(1));
                                transition(yes_pas) = ttl_mocap_on_s(trial_sel)+time_mocap(idx_swing{pas}(end));
                                full_step_kinematic{1,yes_pas} = Z_foot_R(idx_swing{pas}(1)-Added_window:idx_stance{st}(end));
                                full_step_kinematic{2,yes_pas} = Y_foot_R(idx_swing{pas}(1)-Added_window:idx_stance{st}(end));
                                full_step_kinematic{3,yes_pas} = X_foot_R(idx_swing{pas}(1)-Added_window:idx_stance{st}(end));
                                full_step_time_vec{yes_pas} = time_mocap(idx_swing{pas}(1)-Added_window:idx_stance{st}(end));
                                % extract left foot position during R detected steps
                                time_full_step = full_step{yes_pas}-ttl_mocap_on_s(trial_sel);
                                idx = ismembertol(time_mocap, time_full_step, 1e-6);
                                left_pos_during_right_steps{yes_pas} = X_foot_L(idx);
                                [~, St_time_L1] = findpeaks(left_pos_during_right_steps{yes_pas}, 'MinPeakProminence', analysisConfig.leftStepPeakProminence);
                                [~, Sw_time_L1] = findpeaks(-left_pos_during_right_steps{yes_pas}, 'MinPeakProminence', analysisConfig.leftSwingPeakProminence, 'MinPeakDistance', analysisConfig.leftSwingMinPeakDistance);
                                St_time_L{yes_pas} = ttl_mocap_on_s(trial_sel)+time_full_step(St_time_L1);
                                Sw_time_L{yes_pas} = ttl_mocap_on_s(trial_sel)+time_full_step(Sw_time_L1);                          
                                All_swing_length(yes_pas) = X_foot_R_raw(idx_swing{pas}(end)) - X_foot_R_raw(idx_swing{pas}(1));
    
                                Sw_time2{yes_pas} = time_mocap(idx_swing{pas}(1))  - time_mocap(1) + cumulative_offset;
                                St_time2{yes_pas} = time_mocap(idx_stance{st}(1))  - time_mocap(1) + cumulative_offset;

                                z_at_stance{yes_pas} = nanmin(Z_foot_R(idx_stance{st}));
                                x_at_stance{yes_pas} = nanmin(X_foot_R_raw3(idx_stance{st}));

                                Sw_time_raw(yes_pas) = time_mocap(idx_swing{pas}(1)); %on time mocap
                                St_time_raw(yes_pas) = time_mocap(idx_stance{st}(1));
                                All_swing_duration(yes_pas) = St_time_raw(yes_pas) - Sw_time_raw(yes_pas); % swing onset -> stance onset, in seconds
                                for clu = 1:length(clusters)
                                    fr_for_trial = fr{count,clu};
                                    spiketimes_step{clu,yes_pas} = fr_for_trial(find(fr_for_trial >= time_mocap(idx_swing{pas}(1)-Added_window) & fr_for_trial <= time_mocap(idx_stance{st}(end))));
                                end
                                
                            end
                        end
                    end

                    %% Reconstruct Complete Left-Limb Steps
                    % Repeat the step reconstruction logic for the left limb
                    % so both sides share the same concatenated time base.
                    % reconstitue les pas complets pour concat : GAUCHE / LEFT
                    yes_pasL = 0;full_stepL=[];transitionL=[];
                    Sw_time2L=[];St_time2L=[];z_at_stanceL=[];x_at_stanceL=[];St_time_rawL=[];Sw_time_rawL=[];Sw_timeL_ephysT=[];St_timeL_ephysT=[];
                    for pasL = 1: length(idx_swing_L)
                        for stL = 1:length(idx_stance_L)
                            if ismember(idx_swing_L{pasL}(end), idx_stance_L{stL})
                                yes_pasL = yes_pasL+1;
                                full_stepL{yes_pasL} = ttl_mocap_on_s(trial_sel)+time_mocap(idx_swing_L{pasL}(1):idx_stance_L{stL}(end));
                                transitionL(yes_pasL) = ttl_mocap_on_s(trial_sel)+time_mocap(idx_swing_L{pasL}(end));
                                Sw_time2L{yes_pasL} = time_mocap(idx_swing_L{pasL}(1))  - time_mocap(1) + cumulative_offset;
                                St_time2L{yes_pasL} = time_mocap(idx_stance_L{stL}(1))  - time_mocap(1) + cumulative_offset;
                                z_at_stanceL{yes_pasL} = nanmin(Z_foot_L(idx_stance_L{stL}));
                                x_at_stanceL{yes_pasL} = nanmin(X_foot_L_raw3(idx_stance_L{stL}));
                                Sw_time_rawL(yes_pasL) = time_mocap(idx_swing_L{pasL}(1));
                                St_time_rawL(yes_pasL) = time_mocap(idx_stance_L{stL}(1));
                                Sw_timeL_ephysT{yes_pasL} = ttl_mocap_on_s(trial_sel)+time_mocap(idx_swing_L{pasL}(1));
                                St_timeL_ephysT{yes_pasL} = ttl_mocap_on_s(trial_sel)+time_mocap(idx_stance_L{stL}(1));
                            end
                        end
                    end
    
                 % ================= FIRST STEP AFTER PAUSE (cross-limb, keyed by step) =================
                    % A "step" = swing+stance pair, already paired above by construction.
                    % then flag that step (and its paired stance) as "first after pause".
                    % Both the R step and the L step closest after a pause count as "first step" —
                    
                    % Video is cropped to the config trial window, so video time = mocap time - window start
                    if isempty(TF)
                        cropStart_s = 0;
                    else
                        cropStart_s = mocap_table.Var1(TF_frames(1))/fs_mocap;
                    end
                    isfirststep_R   = false(1, yes_pas);
                    isfirststep_L   = false(1, yes_pasL);
                    isfirststance_R = isfirststep_R;   % alias, stance paired 1:1 with its swing
                    isfirststance_L = isfirststep_L;
                    [fsTrial_R, fsPause_R] = deal(nan(1, yes_pas));
                    [fsTrial_L, fsPause_L] = deal(nan(1, yes_pasL));
                    
                    if ~isempty(detected_pause)
                        nPauses = size(detected_pause, 2);
                    
                        for p = 1:nPauses
                            pause_end = detected_pause(2, p);
                    
                            intR = Sw_time_raw  - pause_end; intR(intR < 0) = Inf;
                            intL = Sw_time_rawL - pause_end; intL(intL < 0) = Inf;
                    
                            if ~isempty(intR)
                                [minR, idxR] = min(intR);
                                if isfinite(minR)
                                    isfirststep_R(idxR)   = true;
                                    isfirststance_R(idxR) = true;
                                    fsTrial_R(idxR) = trial; fsPause_R(idxR) = round(pause_end*fs_mocap);
                                    firstStepLog(end+1,:) = {mouse_str, session_str, trial_str, ladder_ON, sub, 'R', cropStart_s, ...
                                        round(pause_end*fs_mocap), round(Sw_time_raw(idxR)*fs_mocap), round(St_time_raw(idxR)*fs_mocap), ...
                                        Sw_time_raw(idxR)-cropStart_s, round((Sw_time_raw(idxR)-cropStart_s)*videoFrameRate), ''};
                                end
                            end
                    
                            if ~isempty(intL)
                                [minL, idxL] = min(intL);
                                if isfinite(minL)
                                    isfirststep_L(idxL)   = true;
                                    isfirststance_L(idxL) = true;
                                    fsTrial_L(idxL) = trial; fsPause_L(idxL) = round(pause_end*fs_mocap);
                                    firstStepLog(end+1,:) = {mouse_str, session_str, trial_str, ladder_ON, sub, 'L', cropStart_s, ...
                                        round(pause_end*fs_mocap), round(Sw_time_rawL(idxL)*fs_mocap), round(St_time_rawL(idxL)*fs_mocap), ...
                                        Sw_time_rawL(idxL)-cropStart_s, round((Sw_time_rawL(idxL)-cropStart_s)*videoFrameRate), ''};
                                end
                            end
                        end
                    end
        
                    if count >1
                        full_time_mocap = [full_time_mocap; full_time_mocap(end)+time_mocap-time_mocap(1)+1/fs_mocap];%ttl_mocap_on_s(trial_sel)+time_mocap];
                    else
                        full_time_mocap = [full_time_mocap; time_mocap-time_mocap(1)];%ttl_mocap_on_s(trial_sel)+time_mocap];
                    end
    
                    %% Concatenate The Current Segment Into Recording Buffers
                    % Append spike trains, kinematics, step timings, and
                    % derived variables into continuous recording-level arrays.
                   % concatenate trials
                    All_Sw_time2 = [All_Sw_time2, Sw_time2];
                    All_St_time2 = [All_St_time2, St_time2];
                    All_Sw_time2L = [All_Sw_time2L, Sw_time2L];
                    All_St_time2L = [All_St_time2L, St_time2L];
                    All_spiketimes_trial = [All_spiketimes_trial;spiketimes_trial];

                    % keep first-step flags aligned index-for-index with Sw_time2 / Sw_time2L
                    All_isfirststep_R = [All_isfirststep_R, isfirststep_R];
                    All_isfirststep_L = [All_isfirststep_L, isfirststep_L];
                    All_fsTrial_R = [All_fsTrial_R, fsTrial_R]; All_fsPause_R = [All_fsPause_R, fsPause_R];
                    All_fsTrial_L = [All_fsTrial_L, fsTrial_L]; All_fsPause_L = [All_fsPause_L, fsPause_L];


                    All_Z_at_St_R = [All_Z_at_St_R, z_at_stance];
                    All_Z_at_St_L = [All_Z_at_St_L, z_at_stanceL];
                    All_X_at_St_R = [All_X_at_St_R, x_at_stance];
                    All_X_at_St_L = [All_X_at_St_L, x_at_stanceL];
    
                    Z_foot_R_concatenated =  [Z_foot_R_concatenated; Z_foot_R];%-min(Z_foot_R)];
                    Z_ankle_R_concatenated =  [Z_ankle_R_concatenated; Z_ankle_R];%-min(Z_ankle_R)];
                    Z_knee_R_concatenated =  [Z_knee_R_concatenated; Z_knee_R];%-min(Z_knee_R)];
                    Z_hip_R_concatenated =  [Z_hip_R_concatenated; Z_hip_R];%-min(Z_hip_R)];
                        
                    X_foot_R_concatenated =  [X_foot_R_concatenated; X_foot_R];%-min(X_foot_R)];
                    X_ankle_R_concatenated =  [X_ankle_R_concatenated; X_ankle_R];%_R-min(X_ankle_R)];
                    X_knee_R_concatenated =  [X_knee_R_concatenated; X_knee_R];%-min(X_knee_R)];
                    X_hip_R_concatenated =  [X_hip_R_concatenated; X_hip_R];%-min(X_hip_R)];

                    X_foot_RawR_concatenated =  [X_foot_RawR_concatenated; X_foot_R_raw3];%-min(X_foot_R)];
                    X_foot_RawL_concatenated =  [X_foot_RawL_concatenated; X_foot_L_raw3];%-min(X_foot_R)];
                    Z_foot_RawR_concatenated =  [Z_foot_RawR_concatenated; Z_foot_R3];%-min(Z_foot_R)];
                    Z_foot_RawL_concatenated =  [Z_foot_RawL_concatenated; Z_foot_L3];%-min(Z_foot_L)];
                        
                    Y_foot_R_concatenated =  [Y_foot_R_concatenated; Y_foot_R];%-min(Y_foot_R)];
                    Y_ankle_R_concatenated =  [Y_ankle_R_concatenated; Y_ankle_R];%-min(Y_ankle_R)];
                    Y_knee_R_concatenated =  [Y_knee_R_concatenated; Y_knee_R];%-min(Y_knee_R)];
                    Y_hip_R_concatenated =  [Y_hip_R_concatenated; Y_hip_R];%-min(Y_hip_R)];
                        
                    %Left
                    Z_foot_L_concatenated =  [Z_foot_L_concatenated; Z_foot_L];%-min(Z_foot_L)];
                    Z_ankle_L_concatenated =  [Z_ankle_L_concatenated; Z_ankle_L];%-min(Z_ankle_L)];
                    Z_knee_L_concatenated =  [Z_knee_L_concatenated; Z_knee_L];%-min(Z_knee_L)];
                    Z_hip_L_concatenated =  [Z_hip_L_concatenated; Z_hip_L];%-min(Z_hip_L)];
                        
                    X_foot_L_concatenated =  [X_foot_L_concatenated; X_foot_L];%-min(X_foot_L)];
                    X_ankle_L_concatenated =  [X_ankle_L_concatenated; X_ankle_L];%-min(X_ankle_L)];
                    X_knee_L_concatenated =  [X_knee_L_concatenated; X_knee_L];%-min(X_knee_L)];
                    X_hip_L_concatenated =  [X_hip_L_concatenated; X_hip_L];%-min(X_hip_L)];
                        
                    Y_foot_L_concatenated =  [Y_foot_L_concatenated; Y_foot_L];%-min(Y_foot_L)];
                    Y_ankle_L_concatenated =  [Y_ankle_L_concatenated; Y_ankle_L];%-min(Y_ankle_L)];
                    Y_knee_L_concatenated =  [Y_knee_L_concatenated; Y_knee_L];%-min(Y_knee_L)];
                    Y_hip_L_concatenated =  [Y_hip_L_concatenated; Y_hip_L];%-min(Y_hip_L)];
                        
                    fr_concatenated = [fr_concatenated, firing_rateWarped];
                    fr_concatenated_no_warping = [fr_concatenated_no_warping, firing_rate];
                    time_mocap_concatenated = [time_mocap_concatenated; time_mocap+ttl_mocap_on_s(trial_sel)];
                    Instant_3Dspeed_concatenated = [Instant_3Dspeed_concatenated; Instant_3Dspeed];
                    Instant_3Dspeed_body_concatenated = [Instant_3Dspeed_body_concatenated; Instant_3Dspeed_body];
                    All_full_step_time_vec = [All_full_step_time_vec, full_step_time_vec];
                    All_spiketimes_step = [All_spiketimes_step,spiketimes_step];
                    step_per_trial = [step_per_trial, yes_pas];
        
                    All_transition = [All_transition, transition];
                    %All_transitionL = [All_transitionL, transitionL];
                    All_full_step = [All_full_step, full_step];
                    All_full_stepL = [All_full_stepL, full_stepL];
                    All_Sw_time_ephysT =[All_Sw_time_ephysT,Sw_time_ephysT];
                    All_St_time_ephysT =[All_St_time_ephysT,St_time_ephysT];
                    All_Sw_timeL_ephysT =[All_Sw_timeL_ephysT,Sw_timeL_ephysT];
                    All_St_timeL_ephysT =[All_St_timeL_ephysT,St_timeL_ephysT];
                    All_full_step_kinematic = [All_full_step_kinematic, full_step_kinematic];
                    All_St_time_L=[All_St_time_L, St_time_L];All_Sw_time_L=[All_Sw_time_L,Sw_time_L];
                    detected_pause_concatenated = [detected_pause_concatenated, ttl_mocap_on_s(trial_sel)+detected_pause];
        
                    %All_swing_length_L_concatenated = [All_swing_length_L_concatenated, All_swing_length_L];
                    All_swing_length_concatenated = [All_swing_length_concatenated, All_swing_length];
                    All_swing_duration_concatenated = [All_swing_duration_concatenated, All_swing_duration];
                    validTimeSegments = [validTimeSegments; cumulative_offset, cumulative_offset + (window_mocap(2) - window_mocap(1))];
                    cumulative_offset = cumulative_offset + (window_mocap(2) - window_mocap(1));
                    time_trials = [time_trials, cumulative_offset];
                    
                end
            end
            pause_duration_all{rec}{condition} = detected_pause_concatenated(2,:)-detected_pause_concatenated(1,:);
            if condition == 2 
                %% Detect Slips Using Tilt-Corrected Z (consistent with old residual method)

                slip_thresh_mm = -8;
                slip_min_gap   = 15;
                
               % -----------------------------
                % 1. Find stance minima (foot-on-rung contacts)
                % -----------------------------
                [peaks_L, idx_L] = findpeaks(-Z_foot_RawL_concatenated, 'MinPeakProminence', 5);
                [peaks_R, idx_R] = findpeaks(-Z_foot_RawR_concatenated, 'MinPeakProminence', 5);
                
                % peaks are -Z minima, so actual Z ground values are:
                ground_env_L_pts = -peaks_L;  % the Z values at contact points
                ground_env_R_pts = -peaks_R;
                
                % -----------------------------
                % 2. Smooth the envelope
                % -----------------------------
                smooth_win = 5;  % adjust: larger = slower varying ground
                ground_env_L_smooth = smooth(ground_env_L_pts, smooth_win);
                ground_env_R_smooth = smooth(ground_env_R_pts, smooth_win);
                
                % -----------------------------
                % 3. Interpolate envelope to full time axis
                % -----------------------------
                t = (1:length(Z_foot_RawL_concatenated))';
                
                ground_L_full = interp1(idx_L, ground_env_L_smooth, t, 'linear');
                ground_L_full(t < idx_L(1))   = ground_env_L_smooth(1);
                ground_L_full(t > idx_L(end)) = ground_env_L_smooth(end);
                
                ground_R_full = interp1(idx_R, ground_env_R_smooth, t, 'linear');
                ground_R_full(t < idx_R(1))   = ground_env_R_smooth(1);
                ground_R_full(t > idx_R(end)) = ground_env_R_smooth(end);
                
                % -----------------------------
                % 4. Subtract → corrected residual
                % -----------------------------
                Z_corr_L = Z_foot_RawL_concatenated - ground_L_full;
                Z_corr_R = Z_foot_RawR_concatenated - ground_R_full;
                
               
                % Threshold = outlier cutoff among negative residuals
                neg_R = Z_corr_R(Z_corr_R < 0);
                neg_L = Z_corr_L(Z_corr_L < 0);
                
                slip_thresh_R = mean(neg_R) - 4*std(neg_R);  % or 3*std for stricter
                slip_thresh_L = mean(neg_L) - 4*std(neg_L);

                % Now slips = Z_corr < slip_thresh_mm (ground is ~0 by construction)
                is_slip_L = Z_corr_L < slip_thresh_L;
                is_slip_R = Z_corr_R < slip_thresh_R;

                
                slip_idx_R = find(is_slip_R);
                slip_idx_L = find(is_slip_L);
                
                % -----------------------------
                % 5. Temporal cleanup — one point per bout (deepest)
                % -----------------------------
                if ~isempty(slip_idx_R)
                    gap = diff(slip_idx_R);
                    bout_starts = [1; find(gap > slip_min_gap) + 1];
                    bout_ends   = [find(gap > slip_min_gap); length(slip_idx_R)];
                    clean_idx = zeros(length(bout_starts),1);
                    for b = 1:length(bout_starts)
                        seg = slip_idx_R(bout_starts(b):bout_ends(b));
                        [~,m] = min(Z_corr_R(seg));
                        clean_idx(b) = seg(m);
                    end
                    slip_idx_R = clean_idx;
                end
                
                if ~isempty(slip_idx_L)
                    gap = diff(slip_idx_L);
                    bout_starts = [1; find(gap > slip_min_gap) + 1];
                    bout_ends   = [find(gap > slip_min_gap); length(slip_idx_L)];
                    clean_idx = zeros(length(bout_starts),1);
                    for b = 1:length(bout_starts)
                        seg = slip_idx_L(bout_starts(b):bout_ends(b));
                        [~,m] = min(Z_corr_L(seg));
                        clean_idx(b) = seg(m);
                    end
                    slip_idx_L = clean_idx;
                end
                
                % -----------------------------
                % 6. Map outputs
                % -----------------------------
                slip_X_R    = X_foot_RawR_concatenated(slip_idx_R);
                slip_Z_R    = Z_foot_RawR_concatenated(slip_idx_R);
                slip_time_R = full_time_mocap(slip_idx_R);
                
                slip_X_L    = X_foot_RawL_concatenated(slip_idx_L);
                slip_Z_L    = Z_foot_RawL_concatenated(slip_idx_L);
                slip_time_L = full_time_mocap(slip_idx_L);
                
                figure('Color','w');
                
                % Left foot — X space
                subplot(2,2,1); hold on;
                plot(X_foot_RawL_concatenated, Z_foot_RawL_concatenated, 'k.', 'MarkerSize', 2);
                plot(X_foot_RawL_concatenated(idx_L), ground_env_L_smooth, 'r.', 'MarkerSize', 4);
                title(sprintf('Left foot | Mouse %04d | %s', Mouse_name, WGO));
                
                % Right foot — X space
                subplot(2,2,2); hold on;
                plot(X_foot_RawR_concatenated, Z_foot_RawR_concatenated, 'k.', 'MarkerSize', 2);
                plot(X_foot_RawR_concatenated(idx_R), ground_env_R_smooth, 'r.', 'MarkerSize', 4);
                title(sprintf('Right foot | Mouse %04d | %s', Mouse_name, WGO));
                
                % Left foot — residual over time
                subplot(2,2,3); hold on;
                plot(full_time_mocap, Z_corr_L, 'b');
                yline(0, 'k--');
                yline(slip_thresh_L, 'r--');
                if ~isempty(slip_idx_L)
                    scatter(full_time_mocap(slip_idx_L), Z_corr_L(slip_idx_L), 40, 'r', 'filled');
                end
                title('Left foot residual');
                
                % Right foot — residual over time
                subplot(2,2,4); hold on;
                plot(full_time_mocap, Z_corr_R, 'b');
                yline(0, 'k--');
                yline(slip_thresh_R, 'r--');
                if ~isempty(slip_idx_R)
                    scatter(full_time_mocap(slip_idx_R), Z_corr_R(slip_idx_R), 40, 'r', 'filled');
                end
                title('Right foot residual');
                %plot(full_time_mocap,fr_concatenated,'r')
                %xline(cell2mat(All_St_time2),'r')

                slips_time_R{rec} = full_time_mocap(slip_idx_R);
                slips_time_L{rec} = full_time_mocap(slip_idx_L);
            end
            %% Order Steps By Duration
            % All detected steps are retained; the ordered variables are kept
            % because the phase analysis expects this shape.
            step_length = cellfun(@length, All_full_step);
            % order step by length
            [~, step_length_order] = sort(cellfun(@length, All_full_step),'ascend'); 
            All_full_step_ordered = All_full_step(step_length_order);
            All_Sw_time_ephysT_ordered = All_Sw_time_ephysT(step_length_order);
            All_St_time_ephysT_ordered = All_St_time_ephysT(step_length_order);
            All_isfirststep_R_ordered = All_isfirststep_R(step_length_order);
            All_transition_ordered = All_transition(step_length_order);
            All_full_step_kinematicZ_ordered = All_full_step_kinematic(1,step_length_order);
            All_full_step_kinematicY_ordered = All_full_step_kinematic(2,step_length_order);
            All_full_step_kinematicX_ordered = All_full_step_kinematic(3,step_length_order);
            All_full_step_time_vec_ordered = All_full_step_time_vec(step_length_order);
            All_spiketimes_step_ordered = All_spiketimes_step(:,step_length_order);

            step_lengthL = cellfun(@length, All_full_stepL);
            % order step by length
            [~, step_length_orderL] = sort(cellfun(@length, All_full_stepL),'ascend'); 
            All_Sw_time2L_ordered = All_Sw_time2L(step_length_orderL);
            All_St_time2L_ordered = All_St_time2L(step_length_orderL);
            All_Sw_time_ephysLT_ordered = All_Sw_timeL_ephysT(step_length_orderL);
            All_St_time_ephysLT_ordered = All_St_timeL_ephysT(step_length_orderL);
            All_isfirststep_L_ordered = All_isfirststep_L(step_length_orderL);

            %% Plot Z-foot kinematics + spikes ordered by step duration (custom window)

            if plot_spk_kin == 1
                choosen_cluster = 1;
                alignTo   = 'Rstance_on';   % 'Rswing_on' | 'Rstance_on' | 'Lswing_on' | 'Lstance_on'
                winBefore = 0.6;           % seconds before the reference event
                winAfter  = 0.6;           % seconds after the reference event
                
                spikeTimesClu = spk.st(spk.clu == clusters(choosen_cluster));
                
                % --- build the list of reference times, skipping steps with no valid event ---
                nSteps = numel(All_full_step_ordered);
                tRefAll = nan(1, nSteps);
                
                for st = 1:nSteps
                    
                    switch alignTo
                        case 'Rswing_on'
                            tRefAll(st) = All_Sw_time_ephysT_ordered{st};
                            is_FS = All_isfirststep_R_ordered;
                        case 'Rstance_on'
                            tRefAll(st) = All_St_time_ephysT_ordered{st};
                            is_FS = All_isfirststep_R_ordered;
                        case 'Lswing_on'
                            tRefAll(st) = All_Sw_time_ephysLT_ordered{st};
                            is_FS = All_isfirststep_L_ordered;
                        case 'Lstance_on'
                            tRefAll(st) = All_St_time_ephysLT_ordered{st};
                            is_FS = All_isfirststep_L_ordered;
                    end
                end
                
                validSteps = 1:nSteps;   % drop steps with no event (mainly 'left_stance')
                
                % --- PSTH settings ---
                psthBin = 0.01;   % 20 ms bins, adjust as needed
                psthEdges = -winBefore:psthBin:winAfter;
                allSpkRel = [];   % accumulate every spike (relative to tRef) across steps
                
                figTop = figure('Color','w');
                tl = tiledlayout(figTop, 4, 1, 'TileSpacing','compact', 'Padding','compact');
                
                axRaster = nexttile(tl, [3 1]);
                hold(axRaster,'on')
                stepOffset = 5;
                
                for k = 1:numel(validSteps)
                
                    st   = validSteps(k);
                    if is_FS(st) == 1
                        colLine = 'b';
                    else
                        colLine = [0 0 0 0.3];%'k';
                    end
            
                    tRef = tRefAll(st);
                    tStart = tRef - winBefore;
                    tEnd   = tRef + winAfter;
                
                    % --- kinematics ---
                    idxK = time_mocap_concatenated >= tStart & time_mocap_concatenated <= tEnd;
                    t = time_mocap_concatenated(idxK);
                    z = Z_foot_R_concatenated(idxK);
                    tRel = t - tRef;
                
                    zOffset = (k-1) * stepOffset;
                    plot(axRaster, tRel, z + zOffset, 'Color', colLine)
                
                    % --- spikes ---
                    spkWin = spikeTimesClu(spikeTimesClu >= tStart & spikeTimesClu <= tEnd);
                
                    if ~isempty(spkWin)
                        spkRel = spkWin - tRef;
                        % keep every spike in the window for the PSTH, regardless of
                        % whether kinematics were available to plot it on the raster
                        allSpkRel = [allSpkRel; spkRel(:)]; %#ok<AGROW>
                
                        if numel(tRel) >= 2
                            validSpk = spkRel >= tRel(1) & spkRel <= tRel(end);
                            spkRelK  = spkRel(validSpk);
                            if ~isempty(spkRelK)
                                zSpk = interp1(tRel, z, spkRelK, 'linear');
                                plot(axRaster, spkRelK, zSpk + zOffset, 'k.', 'MarkerSize', 12);
                            end
                        end
                    end
                
                end
                
                xline(axRaster, 0, '--b');   % marks the alignment event
                ylabel(axRaster, 'Step duration order')
                title(axRaster, sprintf('Cluster %d | Z-foot + spikes | aligned to %s | %s | Mouse %04d', ...
                    clusters(choosen_cluster), strrep(alignTo,'_',' '), WGO, Mouse_name))
                box(axRaster,'on')
                
                % --- PSTH panel (rate bars + z-scored line overlay) ---
                axPsth = nexttile(tl, [1 1]);
                spkCounts = histcounts(allSpkRel, psthEdges);
                nTrialsPsth = numel(validSteps);   % one "trial" per step in the raster above
                psthRate = spkCounts ./ (nTrialsPsth * psthBin);   % spikes/s
                binCenters = psthEdges(1:end-1) + psthBin/2;

                % --- smoothing ---
                smoothSigma_s = 0.1;               % smoothing sigma, in seconds (adjust as needed)
                smoothWinBins = round(smoothSigma_s / psthBin);
                psthRateSmooth = smoothdata(psthRate, 'gaussian', smoothWinBins);

                psthFR = psthRateSmooth;
                
                yyaxis(axPsth, 'left')
                bar(axPsth, binCenters, psthRate, 1, 'FaceColor', [0.3 0.3 0.3], 'EdgeColor', 'none');
                ylabel(axPsth, 'Firing rate (Hz)')
                
                yyaxis(axPsth, 'right')
                plot(axPsth, binCenters, psthFR, 'r-', 'LineWidth', 1.5)
                ylabel(axPsth, 'FR')
                
                hold(axPsth,'on')
                xline(axPsth, 0, '--b');
                xlabel(axPsth, sprintf('Time from %s (s)', strrep(alignTo,'_',' ')))
                box(axPsth,'on')
                
                linkaxes([axRaster, axPsth], 'x')
                xlim(axRaster, [-winBefore winAfter])
            end
            
            
            
            All_Sw_time2_ordered = All_Sw_time2(step_length_order);
            All_St_time2_ordered = All_St_time2(step_length_order);

            
    
            steps = 1:length(step_length);
            stepsL = 1:length(step_lengthL);
            selectedSteps = steps;
            selectedStepsL = stepsL;
            All_full_step_kinematicZ_sel_step = All_full_step_kinematicZ_ordered(selectedSteps);
            All_full_step_kinematicY_sel_step = All_full_step_kinematicY_ordered(selectedSteps);
            All_full_step_kinematicX_sel_step = All_full_step_kinematicX_ordered(selectedSteps);
            All_full_step_time_vec_sel_step = All_full_step_time_vec_ordered(selectedSteps);
            All_spiketimes_step_sel_step = All_spiketimes_step_ordered(:,selectedSteps);

            %ordered by time
            All_Sw_timeT = All_Sw_time2(selectedSteps);
            All_St_timeT = All_St_time2(selectedSteps);
            All_Sw_timeTL = All_Sw_time2L(selectedStepsL);
            All_St_timeTL = All_St_time2L(selectedStepsL);

            All_isfirststep_R_T = All_isfirststep_R(selectedSteps);
            All_isfirststep_L_T = All_isfirststep_L(selectedStepsL);
            All_fsTrial_R_T = All_fsTrial_R(selectedSteps);   All_fsPause_R_T = All_fsPause_R(selectedSteps);
            All_fsTrial_L_T = All_fsTrial_L(selectedStepsL);  All_fsPause_L_T = All_fsPause_L(selectedStepsL);
            
            All_Sw_time2 = All_Sw_time2_ordered(selectedSteps);
            All_St_time2 = All_St_time2_ordered(selectedSteps);
            All_Sw_time2L = All_Sw_time2L_ordered(selectedStepsL);
            All_St_time2L = All_St_time2L_ordered(selectedStepsL);

            All_Sw_time3 = All_Sw_time2_ordered;
            All_St_time3 = All_St_time2_ordered;
            All_Sw_time3L = All_Sw_time2L_ordered;
            All_St_time3L = All_St_time2L_ordered;
            
            %%

            for clu = 1:length(clusters)
                Line = find(No_SS_Cluster_ID_Table.Cluster_ID == clusters(clu) & No_SS_Cluster_ID_Table.Recording == recording & strcmp(No_SS_Cluster_ID_Table.Behavior, WGO));
                if ~isempty(Line)
                    nSpkAllSteps = sum(cellfun(@numel, All_spiketimes_step_sel_step(clu,:)));
                    No_SS_Cluster_ID_Table.numSPK_allsteps(Line) = nSpkAllSteps;
                    No_SS_Cluster_ID_Table.EventLockValid(Line) = nSpkAllSteps >= SS;
                    No_SS_Cluster_ID_Table.numStep{Line} = [numel(All_full_step), numel(All_full_stepL)];
                end
            end

            %% Compute Phase-Locked Step-Cycle Metrics
            % This block keeps the phase-lock analysis from
            % Analysis_kinematic_vs_ephys_v5_2 alongside the event-lock PSTH
            % analysis below. It uses the same detected steps, then warps
            % them to the task-specific reference step with DTW.
            if peak_analysis == 1 && ~eventLockSnapshotEnabled
                mean_spk_per_swing=[];mean_spk_per_stance=[];
                for clu = 1:length(clusters)
                    line = find(No_SS_Cluster_ID_Table.Recording == recording & strcmp(No_SS_Cluster_ID_Table.Behavior, WGO) & No_SS_Cluster_ID_Table.Cluster_ID==clusters(clu));

                    if plot_raster == 1 && No_SS_Cluster_ID_Table.phase_locked_time(line) ~= 0
                        figure(fig_raster)
                        nexttile
                        hold on
                    end

                    for stpi = 1:length(selectedSteps)
                        st2 = selectedSteps(stpi);
                        spk_swing = spiketimes_all{clu}(find(spiketimes_all{clu} >= All_full_step_ordered{st2}(1) & spiketimes_all{clu} <=  All_transition_ordered(st2)));
                        periodSw = All_transition_ordered(st2)-All_full_step_ordered{st2}(1);
                        edgeSw = All_full_step_ordered{st2}(1):perPhase_swing*periodSw:All_transition_ordered(st2);
                        histswing=histcounts(spk_swing,edgeSw);
                        freq_swing{clu,stpi}=histswing/(perPhase_swing*periodSw);
                        nb_spk_per_swing(clu,stpi) = numel(spk_swing);

                        spk_stance = spiketimes_all{clu}(find(spiketimes_all{clu} <= All_full_step_ordered{st2}(end) & spiketimes_all{clu} >=  All_transition_ordered(st2)));
                        periodSt = All_full_step_ordered{st2}(end)-All_transition_ordered(st2);
                        edgeSt = All_transition_ordered(st2):perPhase_stance*periodSt:All_full_step_ordered{st2}(end);
                        histstance=histcounts(spk_stance,edgeSt);
                        freq_stance{clu,stpi}=histstance/(perPhase_stance*periodSt);
                        nb_spk_per_stance(clu,stpi) = numel(spk_stance);
                    end
                end

                if plot_raster == 1
                    XXR=sprintf('Phase locked neurons in %s, Mouse %04d', WGO, Mouse_name);
                    sgtitle(XXR)
                end

                if ladder_ON == 1
                    task_sel = 2; % 1 catwalk 2 Ladder 3 obs
                else
                    task_sel = 1;
                end
                % Event lag in milliseconds (anticipatory lag before event onset)
                % For the example: neuron bursts 300ms before stance onset
                event_lag_ms = 290;
                
                % ALTERNATIVE: To use the lag identified in the PSTH analysis for each neuron:
                % Extract from table after PSTH analysis (around line 1816 in this script):
                %   lagsig = No_SS_Cluster_ID_Table.PSTH_onset_lag_ms_by_behavior{line}(idx_maxDeltaZ);
                %   event_lag_ms = lagsig;  % Use the identified lag
                [AlignedSteps{rec},Aligned_X_Steps{rec}, alignedFR{rec}, transition_idx(rec),transition_ref(rec),FRmean, ~, eventLagPositions{rec}] = FRalignStepsDTW(All_full_step_kinematicZ_sel_step, All_full_step_time_vec_sel_step, All_full_step_kinematicX_sel_step, All_spiketimes_step_sel_step, clusters, mean_all_step.mean_all_step_per_task{task_sel}', All_full_step_kinematicY_sel_step, analysisConfig.plotPhaseFigures, plot_event_lag, event_lag_ms);
                
                mean_spk_per_step =[];
                for clu = 1:length(clusters)
                    phaseLock_shuff_distrib=[];
                    phaseSeed = local_make_subseed(analysisConfig.randomSeed, 'PhaseLock_DTW', recording, condition, clusters(clu));
                    [phaseLock, phasePval,prefPhase,phaseLock_shuff_distrib] = PhaseLock_DTW(All_full_step_kinematicZ_sel_step, All_full_step_time_vec_sel_step, All_full_step_kinematicX_sel_step, All_spiketimes_step_sel_step(clu,:), clusters(clu), mean_all_step.mean_all_step_per_task{task_sel}', phaseSeed);
                    Line = find(No_SS_Cluster_ID_Table.Cluster_ID == clusters(clu) & No_SS_Cluster_ID_Table.Recording == recording & strcmp(No_SS_Cluster_ID_Table.Behavior, WGO));
                    No_SS_Cluster_ID_Table.Phaselock_metric(Line) = phaseLock;
                    No_SS_Cluster_ID_Table.Phaselock_metricP(Line) = phasePval;
                    No_SS_Cluster_ID_Table.prefPhaseP{Line} = prefPhase;

                    Zscore_phase_lock = (phaseLock - mean(phaseLock_shuff_distrib))/std(phaseLock_shuff_distrib);
                    No_SS_Cluster_ID_Table.Zscore_phase_lock(Line) = Zscore_phase_lock;

                    No_SS_Cluster_ID_Table.numSPK_allsteps(Line) = sum(cellfun(@numel, All_spiketimes_step_sel_step(clu,:)));
                    No_SS_Cluster_ID_Table.EventLockValid(Line) = No_SS_Cluster_ID_Table.numSPK_allsteps(Line) >= SS;

                    spk_per_step_sw=[];spk_per_step_st=[];
                    for ct = 1:length(selectedSteps)
                       spk_per_step_sw(ct) = sum(nb_spk_per_swing(clu,ct));
                       spk_per_step_st(ct) = sum(nb_spk_per_stance(clu,ct));
                    end
                    mean_spk_per_step(clu) =  sum([spk_per_step_st,spk_per_step_sw])/length(selectedSteps);
                end

                zscoreSeed = local_make_subseed(analysisConfig.randomSeed, 'ZscoreScramble', recording, condition);
                [Z,nullDistributions] = ZscoreScramble(alignedFR{rec},clusters,analysisConfig.phaseShuffleCount,zscoreSeed);

                % Set nonModExampleDir before running to export PDFs of neurons that are not stride modulated, phase or event locked
                if exist('nonModExampleDir', 'var') && ~isempty(nonModExampleDir)
                    plot_nonmodulated_neuron_examples(nonModExampleDir, recording, WGO, clusters, FRmean, which('eventlock_psth_table_4eventsPAPER2.mat'), ...
                        All_full_step_kinematicZ_sel_step, All_full_step_time_vec_sel_step, All_full_step_kinematicX_sel_step, All_full_step_kinematicY_sel_step, ...
                        All_spiketimes_step_sel_step, mean_all_step.mean_all_step_per_task{task_sel}');
                end

                [peakZ, peak_indices] = max(Z, [], 2);
                for p = 1:length(peakZ)
                    if peakZ(p)==0
                        peak_indices(p)=0;
                    end
                end
                [~, sorted_order] = sort(peak_indices,'ascend');
                Z_sorted = Z(sorted_order, :);
                opto_idx = tableOpto.optotagged(sorted_order);

                if plot_heatmap_fr == 1
                    figure(fig33)
                    axHeat = subplot(1,2,condition);
                    imagesc(Z_sorted)
                    apply_z_colormap(4, 1.96);
                    hold on

                    nWarpBins = size(Z_sorted, 2);
                    phaseTicks = unique(round([1, transition_idx(rec), nWarpBins]));
                    phaseTickLabels = cell(size(phaseTicks));
                    for tickIndex = 1:numel(phaseTicks)
                        if phaseTicks(tickIndex) == transition_idx(rec)
                            phaseTickLabels{tickIndex} = 'Sw/St';
                        else
                            phaseTickLabels{tickIndex} = sprintf('%.2f', (phaseTicks(tickIndex)-1)/(nWarpBins-1));
                        end
                    end
                    xticks(phaseTicks)
                    xticklabels(phaseTickLabels)
                    xlabel('Warped gait phase')

                    sortedClusterLabels = string(clusters(sorted_order));
                    if numel(sortedClusterLabels) <= 30
                        yticks(1:numel(sortedClusterLabels))
                        yticklabels(sortedClusterLabels)
                    else
                        ytickStep = max(1, round(numel(sortedClusterLabels)/12));
                        ytickValues = 1:ytickStep:numel(sortedClusterLabels);
                        yticks(ytickValues)
                        yticklabels(sortedClusterLabels(ytickValues))
                    end
                    ylabel('Cluster ID, sorted by peak phase')

                    transitionLine = xline(transition_idx(rec),'k','LineWidth',2);
                    transitionLine.Label = 'Swing to stance';
                    transitionLine.LabelVerticalAlignment = 'bottom';
                    transitionLine.LabelHorizontalAlignment = 'left';

                    colorbarHandle = colorbar;
                    colorbarHandle.Label.String = 'Z-scored warped firing rate';
                    colorbarHandle.Label.FontWeight = 'bold';
                    clim([-4 4])
                    box on
                    set(axHeat, 'TickDir', 'out', 'Layer', 'top')

                    hold on
                    for oo = 1:size(Z_sorted,1)
                        if opto_idx(oo)==1
                            plot(1, oo, 'r*', 'MarkerSize', 8, 'LineWidth', 1.5);
                        end
                    end
                    if any(opto_idx == 1)
                        optoLegendHandle = plot(NaN, NaN, 'r*', 'MarkerSize', 8, 'LineWidth', 1.5);
                        legend(optoLegendHandle, {'Optotagged'}, 'Location', 'northeastoutside')
                    end

                    XX=sprintf('%s | Mouse %04d | %d clusters | %d detected steps', WGO, Mouse_name, size(Z_sorted,1), length(selectedSteps));
                    title(XX)
                end

                if ladder_ON == 0
                    Maps_all_rec_FR_catwalk{rec} = FRmean;
                    Maps_all_rec_Z_catwalk{rec} = Z_sorted;
                    Tagged_all_rec_catwalk{rec} = tableOpto.optotagged==1;
                    transition_ref_cat = transition_ref;
                    nullDistributions_cat{rec} = nullDistributions;
                else
                    Maps_all_rec_FR_ladder{rec} = FRmean;
                    Maps_all_rec_Z_ladder{rec} = Z_sorted;
                    Tagged_all_rec_ladder{rec} = tableOpto.optotagged==1;
                    transition_ref_lad = transition_ref;
                    nullDistributions_lad{rec} = nullDistributions;
                end
            end

            %% Build Event Times And Binned Event Regressors
            % events_values stores the selected event times, while eventList
            % stores the same events binned on the concatenated time base.
            timeVec = full_time_mocap(:);
            events_values_all_Time_ordered = {All_Sw_timeT;All_St_timeT;All_Sw_timeTL;All_St_timeTL};
            events_values_all = {All_Sw_time2;All_St_time2;All_Sw_time2L;All_St_time2L};
            events_values = events_values_all(analysisConfig.behaviourIndices);
            events_values_time_ordered = events_values_all_Time_ordered(analysisConfig.behaviourIndices);
            



            % for the PLS model : all events (no step selection)
            edgesGLM = timeVec(1):binSize:timeVec(end);
            swingBinary_binned  = histcounts(cell2mat(All_Sw_time3),  [edgesGLM Inf])';
            stanceBinary_binned = histcounts(cell2mat(All_St_time3),  [edgesGLM Inf])';
            swingBinary_binnedL = histcounts(cell2mat(All_Sw_time3L), [edgesGLM Inf])';
            stanceBinary_binnedL= histcounts(cell2mat(All_St_time3L), [edgesGLM Inf])';
            eventListAll = [swingBinary_binned, stanceBinary_binned, swingBinary_binnedL, stanceBinary_binnedL];
            eventList = eventListAll(:, analysisConfig.behaviourIndices);
            if eventLockSnapshotEnabled
                eventLockSnapshotCase = eventlock_make_case_snapshot(iteration, rec, condition, WGO, recording, ...
                    Mouse_name, session, path_sorted, clusters, selectedSteps, selectedStepsL, step_length, step_lengthL, ...
                    step_length_order, step_length_orderL, timeVec, edgesGLM, eventList, events_values, time_trials, binSize);
            end
            
            
            
            %% Compute Event-Locked PSTHs For Each Cluster
            % For every cluster and every event type, build an aligned spike
            % count matrix and compute event-locking statistics.
            if ~eventLockSnapshotEnabled
                fig_psth = figure('Color','w');
            end
            spikeCounts_cache = cell(1, length(clusters));
            nBehaviours = numel(analysisConfig.behaviourIndices);
            dotplot_lags = NaN(length(clusters), nBehaviours);
            dotplot_sig  = false(length(clusters), nBehaviours);
            eventGroup =[];
            ls =0;lsall=0;
            
            figure(fig_psth)
            for clu = 1:length(clusters)
                line = find(No_SS_Cluster_ID_Table.Recording == recording & strcmp(No_SS_Cluster_ID_Table.Behavior, WGO) & No_SS_Cluster_ID_Table.Cluster_ID == clusters(clu));
                if ~eventLockSnapshotEnabled
                    nexttile
                end
                Coll = linspecer(nBehaviours);
                spikeTimesAll = cell2mat(All_spiketimes_trial(:,clu));
                neuron_spikes{clu,1}=spikeTimesAll;
                win_s = analysisConfig.psthWindowSeconds; % 400 ms on each side of the event
                pre = round(win_s/binSize); post = pre;
                edgesPSTH = (-pre:post)*binSize;
                edges = timeVec(1):binSize:timeVec(end);
                spikeCounts = histcounts(spikeTimesAll, [edges Inf])';
                if analysisConfig.applySpikeKernelSmoothing
                    % Same causal kernel paper_pls_lag_analysis applies to spike predictors.
                    % Makes the per-bin signal entering the PSTH directly comparable to PLS EV.
                    spike_kernel = causal_event_kernel(analysisConfig.kernelTauRise, ...
                        analysisConfig.kernelTauDecay, analysisConfig.kernelLength, 'sum');
                    smoothedFull = conv(spikeCounts * Fs_bin, spike_kernel, 'full');
                    spikeCounts  = smoothedFull(1:numel(spikeCounts)) / Fs_bin;
                end
                spikeCounts_cache{clu} = spikeCounts;
                pval =[];

                max_zscore = NaN(1,nBehaviours);
                max_zscore_idx = NaN(1,nBehaviours);
                zscore_sig = false(1,nBehaviours);
                zscorethresh = NaN(1,nBehaviours);
                zscoretest =[];
                norm_psthShuff = NaN(nBehaviours, numel(edgesPSTH));
                offsets = -pre:post;
                for ij = 1:nBehaviours


                    eventTimes = cell2mat(events_values{ij}); % seconds

                    [aligned, keepIJ] = local_build_aligned_matrix(eventTimes, edges, offsets, ...
                        spikeCounts, validTimeSegments, pre*binSize, post*binSize, numel(edgesPSTH));
                    if eventLockSnapshotEnabled
                        eventLockSnapshotCase = eventlock_capture_aligned_input(eventLockSnapshotCase, clusters(clu), clu, ij, ...
                            Onset_labels{ij}, eventTimes, edgesPSTH, spikeCounts, aligned);
                        continue
                    end
                    % Pack valid rows at the top (pre-91c68b9 layout) so the
                    % shuffle test in EventLockedPSTH consumes the same RNG
                    % draws against the same physical rows as before that
                    % commit's positional layout change, keeping
                    % zscore_and_thresh reproducible. This is local to the
                    % PSTH call only -- the reliability block below rebuilds
                    % its own `aligned` from this same helper and needs rows
                    % kept at their original (positional) index, since it
                    % indexes spikeRatePerEvent/kinValuePerEvent by eventTimes
                    % position rather than through validEventMask everywhere.
                    alignedCompact = NaN(size(aligned));
                    alignedCompact(1:nnz(keepIJ), :) = aligned(keepIJ, :);
                    aligned = alignedCompact;
                    [timeIdx, ~] = find(aligned > 0);
                    % if numel(timeIdx) < 20%20
                    %     pval(ij) = NaN;
                    %     psthShuff = NaN(1,size(aligned,2));
                    % else
                    psthSeed = local_make_subseed(analysisConfig.randomSeed, 'EventLockedPSTH', recording, condition, clusters(clu), ij);
                    [pval(ij), psthShuff,~,zscoretest(ij,:),zscorethresh(ij),full_psth_shuf] = EventLockedPSTH(aligned, edgesPSTH, psthSeed, eventPsthConfig);
                    time_psth = edgesPSTH * 1000;
                    [max_zscore(ij),max_zscore_idx(ij)]=max(abs(zscoretest(ij,:)));
                    max_Zscore_signed(ij) = zscoretest(ij,max_zscore_idx(ij));
                    if max_zscore(ij) > zscorethresh(ij) 
                        zscore_sig(ij)=1;
                    else
                        zscore_sig(ij)=0;
                    end

                    % end
                    norm_psthShuff(ij,:) = psthShuff-median(psthShuff);

                    % Cache values reused by the dot-plot summary so we
                    % avoid rerunning EventLockedPSTH for the same inputs.
                    if numel(timeIdx) >= analysisConfig.minAlignedSpikeCount
                        [~, loc_max_cache] = max(abs(norm_psthShuff(ij,:)));
                        dotplot_lags(clu, ij) = edgesPSTH(loc_max_cache) * 1000;
                        dotplot_sig(clu, ij)  = max(abs(zscoretest(ij,:))) > zscorethresh(ij);
                    end

                    hold on

                    plot(time_psth, norm_psthShuff(ij,:), 'Color', Coll(ij,:), 'LineWidth', 2)
                    % swing / stance onset at t = 0
                    xline(0, 'r', 'LineWidth', 2)

                    xlabel('Time (ms)')
                    ylabel('Firing rate')
                    title(sprintf('Neuron %d | %s', clusters(clu), WGO))

                    [mx_psth(ij), loc_psth_max(ij)] = max(abs(norm_psthShuff(ij,:)));

                end

                % reliability
                
                
                
                % Default (non-significant / not event-locked): kinematic
                % control correlations stay NaN and get written as such.
                rPos = NaN; pPos = NaN; rVel = NaN; pVel = NaN; nValidKin = 0;
                nSpkAllSteps = sum(cellfun(@numel, All_spiketimes_step_sel_step(clu,:)));

                v = No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior{line};
                signs = No_SS_Cluster_ID_Table.PSTH_sign{line};

                if any(v) %any(dotplot_sig(clu,:)==1) & nSpkAllSteps>=20

                    %count_n = count_n +1;
                    ls = ls +1;

                    %  fprintf('clu=%d | cluster=%d | line=%s | v=%s | any=%d | ls BEFORE=%d\n', ...
                    % clu, clusters(clu), mat2str(line), mat2str(v), any(v == 1), ls);

                    % Restrict the "winning" behavior to ones that actually
                    % passed the significance/sample-size gate above
                    % (dotplot_sig). Without this, max(DeltaZ) can pick a
                    % data-starved behavior (few/zero events) whose
                    % zscoretest/zscorethresh happened to be numerically
                    % unstable, even though a DIFFERENT behavior is the one
                    % that's actually reliably event-locked - which then
                    % desyncs spikeCountPerEvent (grown from that behavior's
                    % near-empty eventTimes) from group/reliabilityRatio.
                    
                    zscorethresh = No_SS_Cluster_ID_Table.PSTH_onset_threshold_by_behavior{line};
                    max_zscore = No_SS_Cluster_ID_Table.PSTH_onset_score_by_behavior{line};
                    dotplot_sig2 = No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior{line};
                    
                    DeltaZ = abs(max_zscore)-abs(zscorethresh);
                    DeltaZ(~dotplot_sig2(:)) = -Inf;
                    [~,idx_maxDeltaZ] = max(DeltaZ);
                    eventGroup(ls) = idx_maxDeltaZ;
                    signed_Zscores = max_zscore;

                    Z_Best{condition}{rec}(ls) = max_zscore(idx_maxDeltaZ);

                    eventTimes = cell2mat(events_values_time_ordered{idx_maxDeltaZ}); % seconds

                    %find if first step
                    if idx_maxDeltaZ <=2 % Right
                        All_isfirststep = All_isfirststep_R_T;
                        fsTrialSel = All_fsTrial_R_T; fsPauseSel = All_fsPause_R_T;
                    else
                        All_isfirststep = All_isfirststep_L_T;
                        fsTrialSel = All_fsTrial_L_T; fsPauseSel = All_fsPause_L_T;
                    end

                    firstStepMask = logical(All_isfirststep);
    
                    [aligned, validEventMask] = local_build_aligned_matrix(eventTimes, edges, offsets, ...
                        spikeCounts, validTimeSegments, pre*binSize, post*binSize, numel(edgesPSTH));
                    % validEventMask flags, per event (same row order as
                    % eventTimes), whether its window was fully inside the
                    % recording/segment. Reused below for spike rate,
                    % reliability, and the kinematics control so every
                    % downstream measure agrees on the same valid-event set
                    % instead of each function silently handling NaNs its
                    % own way.

                    lagsig = No_SS_Cluster_ID_Table.PSTH_onset_lag_ms_by_behavior{line}(idx_maxDeltaZ);

                    % Window around the lag
                    window = 50;   % ms
                    
                    % Bin centers in ms
                    binCenters = edgesPSTH * 1000;    % if edgesPSTH contains bin centers in seconds
                    
                    % Columns within ±50 ms of the lag
                    cols = binCenters >= (lagsig-window) & binCenters <= (lagsig+window);

                    windowDuration = 0.1;   % 100 ms
                    spikeRatePerEvent = sum(aligned(:,cols),2)' / windowDuration; % Hz
                    % Spike rate for each event (one value per row).
                    % Neurons have different numel(eventTimes), so this
                    % matrix is ragged across ls. MATLAB's default growth
                    % pads new/unused cells with 0, which downstream code
                    % can't distinguish from a real zero-firing event.
                    % Grow explicitly with NaN padding instead, so "no
                    % data here" stays unambiguous everywhere downstream.
                    existingMat = spikeCountPerEvent{rec,condition};
                    reqRows = max(size(existingMat,1), ls);
                    reqCols = max(size(existingMat,2), numel(eventTimes));
                    if ~isequal(size(existingMat), [reqRows, reqCols])
                        paddedMat = NaN(reqRows, reqCols);
                        paddedMat(1:size(existingMat,1), 1:size(existingMat,2)) = existingMat;
                        spikeCountPerEvent{rec,condition} = paddedMat;
                    end
                    spikeCountPerEvent{rec,condition}(ls,1:numel(eventTimes)) = spikeRatePerEvent;
                    assert(size(spikeCountPerEvent{rec,condition},1) == ls, ...
                        'spikeCountPerEvent row-count drift at rec=%d, condition=%d, clu=%d, ls=%d: got %d rows, expected %d. numel(eventTimes)=%d, idx_maxDeltaZ=%d', ...
                        rec, condition, clu, ls, size(spikeCountPerEvent{rec,condition},1), ls, numel(eventTimes), idx_maxDeltaZ);

                    %% Kinematic Control: Firing Vs. Local Limb Kinematics
                    % Lightweight, per-neuron control for the "is this just
                    % kinematics?" question raised at the event-locking
                    % result. For each event, take the same +/-window (ms)
                    % around lagsig used for spikeRatePerEvent above and
                    % compute the mean limb-marker position and velocity in
                    % that window, then correlate trial-by-trial against
                    % spikeRatePerEvent. Uses foot height (Z) as the default
                    % kinematic readout; swap in ankle/knee/hip concatenated
                    % traces (or a computed joint angle) if preferred.
                    switch idx_maxDeltaZ
                        case {1, 2}   % right swing / right stance -> right limb
                            kinTrace = Z_foot_R_concatenated(:);
                        case {3, 4}   % left swing / left stance -> left limb
                            kinTrace = Z_foot_L_concatenated(:);
                        otherwise
                            kinTrace = [];
                    end
                    kinTime = full_time_mocap(:);

                    kinValuePerEvent = NaN(1, numel(eventTimes));
                    kinVelPerEvent   = NaN(1, numel(eventTimes));
                    if ~isempty(kinTrace)
                        winStartSec = (lagsig - window) / 1000;
                        winEndSec   = (lagsig + window) / 1000;
                        for evIdx = 1:numel(eventTimes)
                            inWin = kinTime >= (eventTimes(evIdx) + winStartSec) & ...
                                    kinTime <  (eventTimes(evIdx) + winEndSec);
                            if nnz(inWin) >= 2
                                kinValuePerEvent(evIdx) = mean(kinTrace(inWin), 'omitnan');
                                kinVelPerEvent(evIdx)   = mean(diff(kinTrace(inWin)) * fs_mocap, 'omitnan');
                            end
                        end
                    end

                    validPairs = validEventMask(:)' & ~isnan(spikeRatePerEvent) & ~isnan(kinValuePerEvent);
                    nValidKin = nnz(validPairs);
                    % if nValidKin >= analysisConfig.minAlignedSpikeCount
                        [rPos, pPos] = corr(spikeRatePerEvent(validPairs)', kinValuePerEvent(validPairs)', 'Type', 'Pearson');
                        [rVel, pVel] = corr(spikeRatePerEvent(validPairs)', kinVelPerEvent(validPairs)', 'Type', 'Pearson');
                    % else
                    %     rPos = NaN; pPos = NaN; rVel = NaN; pVel = NaN;
                    % end

                    kinCorrPos_r{condition}{rec}(ls) = rPos;
                    kinCorrPos_p{condition}{rec}(ls) = pPos;
                    kinCorrVel_r{condition}{rec}(ls) = rVel;
                    kinCorrVel_p{condition}{rec}(ls) = pVel;
                    kinCorrN{condition}{rec}(ls)     = nValidKin;

                    % measure zscore increase within lag window
                    
                    windowSec = [(lagsig - window) (lagsig + window)] / 1000; % lagsig is in ms
                    % Pass only rows with a fully-valid window: avoids
                    % relying on EventLockedWindowReliability's internal
                    % NaN handling (unknown from this file), and keeps it
                    % consistent with spikeRatePerEvent / kinematics above.
                    [~,spikeRate,shuffleMean,shuffleStd,shuffleSpikeRate] = EventLockedWindowReliability(aligned(validEventMask,:),edgesPSTH,windowSec,psthSeed,eventPsthConfig);

                    
                    % Find the first event after each trial start
                    trialBoundaries = nan(size(time_trials));

                    for k = 2:numel(time_trials)   % skip first trial (starts at event 1)
                        idx = find(eventTimes >= time_trials(k), 1, 'first');
                        if ~isempty(idx)
                            trialBoundaries(k) = idx - 0.5;   % between events
                        end
                    end

                    % Window size (ms)
                    
                    
                    % Define windows
                    colsWOI   = binCenters >= (lagsig-window)   & binCenters < (lagsig+window);
                    colsLeft  = binCenters >= (lagsig-3*window) & binCenters < (lagsig-window);
                    colsRight = binCenters >= (lagsig+window)   & binCenters < (lagsig+3*window);

                    % Use only rows with a fully-valid window (same mask as
                    % the EventLockedWindowReliability call above). Using
                    % the unfiltered `aligned` here would let excluded
                    % events (NaN rows) flow into ratioWindow as NaN, and
                    % `NaN > 1` evaluates to FALSE in MATLAB - not NaN -
                    % which would silently count censored events as failed
                    % trials and bias reliabilityRatio downward.
                    alignedValidRows = aligned(validEventMask,:);
                    firstStepMaskValid = firstStepMask(validEventMask);

                    % Spike rates for each trial
                    rateWOI   = sum(alignedValidRows(:,colsWOI),2)   / windowDuration;
                    rateLeft  = sum(alignedValidRows(:,colsLeft),2)  / windowDuration;
                    rateRight = sum(alignedValidRows(:,colsRight),2) / windowDuration;
                    
                    % Mean of adjacent windows
                    rateAdjacent = (rateLeft + rateRight) / 2;
                    
                    % Avoid division by zero
                    rateAdjacent(rateAdjacent < 1e-6) = 1e-6;
                    
                    % Trial-by-trial modulation ratio
                    ratioWindow = (rateWOI ./ rateAdjacent)';
                    %deltaWindow{condition}{rec}{ls} = (rateWOI - rateAdjacent)';
                    deltaWindow = (rateWOI(find(firstStepMaskValid==0)) - rateAdjacent(find(firstStepMaskValid==0)))';
                    deltaWindowFS = (rateWOI(find(firstStepMaskValid==1)) - rateAdjacent(find(firstStepMaskValid==1)))';


                    % Success = response window firing rate greater than adjacent windows
                    if signs(idx_maxDeltaZ) == -1
                        success = ratioWindow < 1 & ratioWindow > 0;
                        deltaWindow = deltaWindow(deltaWindow<0);
                        deltaWindowFS = deltaWindowFS(deltaWindowFS<0);
                    else
                        success = ratioWindow > 1;
                        deltaWindow = deltaWindow(deltaWindow>0);
                        deltaWindowFS = deltaWindowFS(deltaWindowFS>0);
                    end
                    successFS = success(find(firstStepMaskValid==1));
                    successNon_FS = success(find(firstStepMaskValid==0));
                    % one row per first-step event, keyed by bout (mouse/session/trial/pause end frame)
                    fsIdx = find(firstStepMaskValid==1);
                    fsTrialValid = fsTrialSel(validEventMask); fsPauseValid = fsPauseSel(validEventMask);
                    for fsi = 1:numel(fsIdx)
                        firstStepNeuronLog(end+1,:) = {recording, condition, clusters(clu), idx_maxDeltaZ, Mouse_name, session, ...
                            fsTrialValid(fsIdx(fsi)), fsPauseValid(fsIdx(fsi)), logical(success(fsIdx(fsi)))};
                    end
                    NumFirstStep{condition}{rec}(ls) = sum(firstStepMaskValid);
                    % Reliability (% successful trials, over valid trials only)
                    reliabilityRatio{condition}{rec}(ls) = 100 * mean(successNon_FS,'omitnan');
                    group{condition}{rec}(ls) = idx_maxDeltaZ;
                    reliability_for_fig{rec}(clu) = 100 * mean(successNon_FS,'omitnan');
                    reliabilityRatioFS{condition}{rec}(ls) = 100 * mean(successFS,'omitnan');
                    No_SS_Cluster_ID_Table.reliabilityRatioFS_of_best(line)=reliabilityRatioFS{condition}{rec}(ls);
                    No_SS_Cluster_ID_Table.reliabilityRatio_of_best(line)=reliabilityRatio{condition}{rec}(ls);
                    No_SS_Cluster_ID_Table.NumFirstStep(line)=NumFirstStep{condition}{rec}(ls);
                    No_SS_Cluster_ID_Table.deltaWindow_of_best{line}=deltaWindow;
                    No_SS_Cluster_ID_Table.deltaWindowFS_of_best{line}=deltaWindowFS;


                    deltaWindowAllSig1 = zeros(1,4);
                    reliabilityRatioAllSig1 = zeros(1,4);
                    for as = 1:sum(dotplot_sig2(:))
                        idx_sig = find(dotplot_sig2(:)==1);
                        lsall = lsall +1;
                        Z_BestAllSig{condition}{rec}(lsall) = signed_Zscores(idx_sig(as));
                        eventGroupAllSig{condition}{rec}(lsall) = idx_sig(as);
                        %Collect eventimes of sig
                        eventTimes_sig = cell2mat(events_values_time_ordered{idx_sig(as)}); % seconds
                        [aligned, validEventMask] = local_build_aligned_matrix(eventTimes_sig, edges, offsets, ...
                        spikeCounts, validTimeSegments, pre*binSize, post*binSize, numel(edgesPSTH));
                        lagsig = No_SS_Cluster_ID_Table.PSTH_onset_lag_ms_by_behavior{line}(idx_sig(as));
                        cols = binCenters >= (lagsig-window) & binCenters <= (lagsig+window);
                        spikeRatePerEvent = sum(aligned(:,cols),2)' / windowDuration; % Hz

                        existingMat = spikeCountPerAllEventSig{rec,condition};
                        reqRows = max(size(existingMat,1), lsall);
                        reqCols = max(size(existingMat,2), numel(eventTimes_sig));
                        if ~isequal(size(existingMat), [reqRows, reqCols])
                            paddedMat = NaN(reqRows, reqCols);
                            paddedMat(1:size(existingMat,1), 1:size(existingMat,2)) = existingMat;
                            spikeCountPerAllEventSig{rec,condition} = paddedMat;
                        end
                        spikeCountPerAllEventSig{rec,condition}(lsall,1:numel(eventTimes_sig)) = spikeRatePerEvent;

                        assert(size(spikeCountPerAllEventSig{rec,condition},1) == lsall, ...
                        'spikeCountPerEvent row-count drift at rec=%d, condition=%d, clu=%d, ls=%d: got %d rows, expected %d. numel(eventTimes)=%d, idx_maxDeltaZ=%d', ...
                        rec, condition, clu, lsall, size(spikeCountPerAllEventSig{rec,condition},1), lsall, numel(eventTimes_sig), idx_sig(as));

                        windowSec = [(lagsig - window) (lagsig + window)] / 1000; % lagsig is in ms    
                        [~,spikeRate,shuffleMean,shuffleStd,shuffleSpikeRate] = EventLockedWindowReliability(aligned(validEventMask,:),edgesPSTH,windowSec,psthSeed,eventPsthConfig);
                        % Define windows
                        colsWOI   = binCenters >= (lagsig-window)   & binCenters < (lagsig+window);
                        colsLeft  = binCenters >= (lagsig-3*window) & binCenters < (lagsig-window);
                        colsRight = binCenters >= (lagsig+window)   & binCenters < (lagsig+3*window);
                        alignedValidRows = aligned(validEventMask,:);
                        % Spike rates for each trial
                        rateWOI   = sum(alignedValidRows(:,colsWOI),2)   / windowDuration;
                        rateLeft  = sum(alignedValidRows(:,colsLeft),2)  / windowDuration;
                        rateRight = sum(alignedValidRows(:,colsRight),2) / windowDuration;
                        % Mean of adjacent windows
                        rateAdjacent = (rateLeft + rateRight) / 2;
                        % Avoid division by zero
                        rateAdjacent(rateAdjacent < 1e-6) = 1e-6;       
                        % Trial-by-trial modulation ratio
                        ratioWindow = (rateWOI ./ rateAdjacent)';
                        deltaWindowAllSig = rateWOI - rateAdjacent;
                        % Success = response window firing rate greater than adjacent windows
                        if signs(idx_sig(as)) == -1
                            success = ratioWindow < 1 & ratioWindow > 0;
                            deltaWindowAllSig = deltaWindowAllSig(deltaWindowAllSig<0);
                        else
                            success = ratioWindow > 1;
                            deltaWindowAllSig = deltaWindowAllSig(deltaWindowAllSig>0);
                        end
                        % Reliability (% successful trials, over valid trials only)
                        
                        meandeltaWindowAllSig1(idx_sig(as)) = mean(deltaWindowAllSig);
                        reliabilityRatioAllSig1(idx_sig(as)) = 100 * mean(success,'omitnan');
                        reliabilityRatioAllSig{condition}{rec}(lsall) = 100 * mean(success,'omitnan');
                    end
                    No_SS_Cluster_ID_Table.reliabilityRatioAllSig{line}=reliabilityRatioAllSig1;
                    No_SS_Cluster_ID_Table.Mean_deltaWindowAllSig{line}=meandeltaWindowAllSig1;
                    

                end
                figure(fig_psth)
                if eventLockSnapshotEnabled
                    continue
                end
                [Best_z,bestz_idx] = max(abs(max_zscore));
                isEventLockValid = ~isempty(line) && ismember('EventLockValid', No_SS_Cluster_ID_Table.Properties.VariableNames) && No_SS_Cluster_ID_Table.EventLockValid(line(1));

                if isEventLockValid && any(zscore_sig)
                    ax = gca;
                    text(ax, 0.98, 0.95, sprintf('max |Z| = %.2f', Best_z), ...
                    'Units', 'normalized', ...
                    'HorizontalAlignment', 'right', ...
                    'VerticalAlignment', 'top', ...
                    'FontSize', 12,...
                    'Color', Coll(bestz_idx,:));
                    No_SS_Cluster_ID_Table.TL_type{line} = Onset_labels{bestz_idx};
                    %No_SS_Cluster_ID_Table.TL_time_psth(line) = %time_psth(max_zscore_idx(bestz_idx));
                    No_SS_Cluster_ID_Table.TL_sign_psth(line) = sign(norm_psthShuff(bestz_idx,max_zscore_idx(bestz_idx)));
                    %No_SS_Cluster_ID_Table.TL_pval(line) = pval(bestz_idx);
                    No_SS_Cluster_ID_Table.ZscorePSTH(line) = Best_z;

                
                else
                    %No_SS_Cluster_ID_Table.TL_metric_PLS(line) = NaN;%min(pval);
                    No_SS_Cluster_ID_Table.TL_type{line} = 'none';
                    %No_SS_Cluster_ID_Table.TL_time_psth(line) = NaN;
                    No_SS_Cluster_ID_Table.TL_sign_psth(line) = NaN;
                    %No_SS_Cluster_ID_Table.TL_pval(line) = pval(bestz_idx);
                    No_SS_Cluster_ID_Table.ZscorePSTH(line) = Best_z;
                    %No_SS_Cluster_ID_Table.ZscoreSig(line) = false;
                end
                % No_SS_Cluster_ID_Table.zscore_and_thresh{line} = [abs(max_zscore);zscorethresh];
                % No_SS_Cluster_ID_Table.ZscoreSig{line} = dotplot_sig(clu,:);%zscore_sig;%zscore_sig(bestz_idx);
                % No_SS_Cluster_ID_Table.TL_time_psth{line} = dotplot_lags(clu,:);

                % Kinematic control (see "Kinematic Control" block above):
                % correlation between per-event pre-onset firing rate and
                % per-event local limb kinematics (position, velocity),
                % NaN for neurons that were not event-locked this pass.
                No_SS_Cluster_ID_Table.KinCorrPos_r(line) = rPos;
                No_SS_Cluster_ID_Table.KinCorrPos_p(line) = pPos;
                No_SS_Cluster_ID_Table.KinCorrVel_r(line) = rVel;
                No_SS_Cluster_ID_Table.KinCorrVel_p(line) = pVel;
                No_SS_Cluster_ID_Table.KinCorr_nValidEvents(line) = nValidKin;
                
                
            end
            
            figure
            nexttile
            hold on
            
            for g = 1:4
                matrix_event =[];
                idx = eventGroup == g;
                if isempty(spikeCountPerEvent{rec,condition}(idx,:))
                    continue
                end
                matrix_event = (spikeCountPerEvent{rec,condition}(idx,:));

                matrix_event(:, all(isnan(matrix_event),1)) = [];
                stdshade(matrix_event(:,:), ...
                         0.3, Coll(g,:));
            end

            for k = 2:numel(trialBoundaries)
                if ~isnan(trialBoundaries(k))
                    xline(trialBoundaries(k), '--', 'Color', [0.6 0.6 0.6]);
                end
            end
            legend({'Swing R','Stance R','Swing L','Stance L'});

            %% Plot Peak-Lag Summary Across Clusters
            % This optional summary figure shows the lag of the largest PSTH
            % modulation for each event type and cluster.
            % Dot plot: Peak lag per cluster and event
            if ~eventLockSnapshotEnabled
                figure('Color','w');
                hold on;
                
                Coll = linspecer(4);
                Onset_labels_plot = analysisConfig.observationLabels;
                
                % Collect cluster ID labels
                clusterLabels = cell(length(clusters), 1);
                for clu = 1:length(clusters)
                    line_idx = find(No_SS_Cluster_ID_Table.Recording == recording & ...
                                    strcmp(No_SS_Cluster_ID_Table.Behavior, WGO) & ...
                                    No_SS_Cluster_ID_Table.Cluster_ID == clusters(clu));
                    clusterLabels{clu} = num2str(No_SS_Cluster_ID_Table.Cluster_ID(line_idx));
                end
                
                % For each cluster, draw horizontal connector and dots.
                % Lags and significance flags were cached during the main
                % PSTH loop above to avoid rerunning EventLockedPSTH.
                for clu = 1:length(clusters)
                    line_idx = find(No_SS_Cluster_ID_Table.Recording == recording & ...
                                    strcmp(No_SS_Cluster_ID_Table.Behavior, WGO) & ...
                                    No_SS_Cluster_ID_Table.Cluster_ID == clusters(clu));
                    isEventLockValid = ~isempty(line_idx) && ismember('EventLockValid', No_SS_Cluster_ID_Table.Properties.VariableNames) && No_SS_Cluster_ID_Table.EventLockValid(line_idx(1));
                    lags     = dotplot_lags(clu, :);
                    eventSig = dotplot_sig(clu, :) & isEventLockValid;

                    % Draw horizontal line spanning valid lags
                    valid_lags = lags(~isnan(lags));
                    if ~isempty(valid_lags)
                        plot([min(valid_lags), max(valid_lags)], [clu, clu], ...
                             '-', 'Color', [0.6 0.6 0.6], 'LineWidth', 1);
                    end
                
                    % Draw dots
                    for ij = 1:nBehaviours
                        if ~isnan(lags(ij))
                            if eventSig(ij)
                                faceCol = Coll(ij,:); % filled for significant
                            else
                                faceCol = 'w';        % empty for non-significant
                            end
                            plot(lags(ij), clu, 'o', ...
                                 'MarkerEdgeColor', Coll(ij,:), ...
                                 'MarkerFaceColor', faceCol, ...
                                 'MarkerSize', 8, ...
                                 'LineWidth', 1.5);
                        end
                    end
                end
                
                % Formatting
                xline(0, '--', 'Color', [0.4 0.4 0.4], 'LineWidth', 1.2);
                yticks(1:length(clusters));
                yticklabels(clusterLabels);
                ylabel('Cluster ID');
                xlabel('Peak lag (ms)');
                title('Peak lag per cluster');
                xlim([-400 400]);
                ylim([0.5, length(clusters)+0.5]);
                
                % Legend
                legendHandles = gobjects(nBehaviours,1);
                for ij = 1:nBehaviours
                    legendHandles(ij) = plot(NaN, NaN, 'o', ...
                        'MarkerEdgeColor', Coll(ij,:), ...
                        'MarkerFaceColor', 'w', ...
                        'MarkerSize', 8, ...
                        'LineWidth', 1.5);
                end
                legend(legendHandles, Onset_labels_plot, 'Location', 'southeast');
                hold off;
            end

            %% PSTH of slips
                if condition == 2 
                    figure
                    for clu = 1:length(clusters)
                        line = find(No_SS_Cluster_ID_Table.Recording == recording & strcmp(No_SS_Cluster_ID_Table.Behavior, WGO) & No_SS_Cluster_ID_Table.Cluster_ID == clusters(clu));
    
                        if No_SS_Cluster_ID_Table.ZscoreSig{line}(2) == 1 % is it Stance R
    
                            lag = No_SS_Cluster_ID_Table.TL_time_psth{line}(2)/1000;
                            nexttile
                    
                            slips_time = slips_time_R;
                            stanceR    = cell2mat(events_values{2});
                            eventTimes = slips_time{rec}; % seconds
                    
                            spikeTimesAll = cell2mat(All_spiketimes_trial(:,clu));
                    
                            win_s = 1;
                            pre   = round(win_s / binSize);
                            post  = pre;
                            edgesPSTH = (-pre:post) * binSize;
                            nBins     = numel(edgesPSTH) - 1;
                            nTrials   = numel(eventTimes);
                    
                            % --- Build aligned spike matrix (trials x bins) ---
                            aligned_to_slip = zeros(nTrials, nBins);
                            for tr = 1:nTrials
                                t0       = eventTimes(tr);
                                binEdges = t0 + edgesPSTH;          % absolute bin edges for this trial
                                aligned_to_slip(tr, :) = histcounts(spikeTimesAll, binEdges);
                            end
                    
                            % --- Plot raster ---
                            hold on
                            for tr = 1:nTrials
                                t0          = eventTimes(tr);
                                spikes_rel  = spikeTimesAll - t0;
                                spikes_win  = spikes_rel(spikes_rel >= -win_s & spikes_rel <= win_s);
                                plot(spikes_win, tr * ones(size(spikes_win)), 'k.', 'MarkerSize', 4)
                            end
                            xline(0, 'k', 'LineWidth', 2)
                            
                    
                           % --- stanceR lines + lag markers per trial ---
                            for tr = 1:nTrials
                                stanceR_rel = stanceR - eventTimes(tr);
                                stanceR_win = stanceR_rel(stanceR_rel >= -win_s & stanceR_rel <= win_s);
                                for s = 1:numel(stanceR_win)
                                    % red tick for stance
                                    plot([stanceR_win(s) stanceR_win(s)], [tr-0.4 tr+0.4], 'r-', 'LineWidth', 1.2)
                                    % blue dot: lag before stance
                                    plot(stanceR_win(s) + lag, tr, '.', 'Color', [0 0.4 1], 'MarkerSize', 12)
                                end
                                % % light blue dot: lag after slip (t=0)
                                % plot(lag, tr, '.', 'Color', [0.4 0.7 1], 'MarkerSize', 12)
                            end
                             % --- stanceR lines + lag markers per trial ---
                            h = rectangle('Position', [lag-0.05, 0, 0.1,  nTrials+1], ...
                            'FaceColor', [0.4 0.7 1], ...
                            'FaceAlpha',0.2, ...
                            'EdgeColor','none');
                            xline(0, 'k', 'LineWidth', 2)
                            
                            xlim([-win_s win_s])
                            ylim([0 nTrials + 1])
                            xlabel('Time from slip (s)')
                            ylabel('Trial')
                            title(sprintf('Neuron %d | %s', clusters(clu), WGO))
                            hold off
    
                        end
                    end
                    sgtitle(sprintf('Right foot | Mouse %04d | %s', Mouse_name, WGO));
                end

                %% PSTH of specifique neuron

                clu_number = clusters; % or 'NaN'
                if ~isnan(clu_number)
                    figure
                    for clu2 = clu_number
                        clu = find(clusters == clu2);
                        line = find(No_SS_Cluster_ID_Table.Recording == recording & strcmp(No_SS_Cluster_ID_Table.Behavior, WGO) & No_SS_Cluster_ID_Table.Cluster_ID == clusters(clu));
                        if No_SS_Cluster_ID_Table.ZscoreSig{line}(2) == 1 & No_SS_Cluster_ID_Table.numSPK_allsteps(line) >=20 % is it Stance R
                            %Rel = reliability_for_fig{rec}(clu);
                            lag = No_SS_Cluster_ID_Table.TL_time_psth{line}(2)/1000;
                            nexttile
                    
                            stanceR    = cell2mat(events_values{2});
                            eventTimes = stanceR; % seconds
                    
                            spikeTimesAll = cell2mat(All_spiketimes_trial(:,clu));
                    
                            win_s = 1;
                            nTrials   = numel(eventTimes);
                            % --- Plot raster ---
                            hold on
                            for tr = 1:nTrials
                                t0          = eventTimes(tr);
                                spikes_rel  = spikeTimesAll - t0;
                                spikes_win  = spikes_rel(spikes_rel >= -win_s & spikes_rel <= win_s);
                                plot(spikes_win, tr * ones(size(spikes_win)), 'k.', 'MarkerSize', 3)
                            end
                            xline(0, 'k', 'LineWidth', 2)
                            
                    
                           % --- stanceR lines + lag markers per trial ---
                            h = rectangle('Position', [lag-0.05, 0, 0.1,  nTrials], ...
                            'FaceColor', [0 0.4 1], ...
                            'FaceAlpha',0.2, ...
                            'EdgeColor','none');
    
                            xline(0, 'k', 'LineWidth', 2)
                            
                            xlim([-win_s win_s])
                            ylim([0 nTrials + 1])
                            xlabel('Time from stance (s)')
                            ylabel('Trial')
                            %title(sprintf('Neuron %d | %s | Rel = %.1f', clusters(clu), WGO,Rel))
                            title(sprintf('Neuron %d | %s', clusters(clu), WGO))
                            hold off
                        end

                    
                    end
                    sgtitle(sprintf('Right foot | Mouse %04d | %s', Mouse_name, WGO));
                end

            %% Store Per-Condition Outputs
            % Save condition-specific spike trains and event regressors for
            % downstream analyses.
            if condition == 1
                spiketimes_all_catwalk{rec} = neuron_spikes;
                eventList_all_catwalk{rec} = eventList;
                cluster_ids_all_catwalk{rec} = clusters(:);
                validTimeSegments_all_catwalk{rec} = validTimeSegments;
                recording_id_all_catwalk{rec} = recording;
                mouse_id_all_catwalk{rec} = Mouse_name;
                session_id_all_catwalk{rec} = session;
                All_full_step_kinematic_catwalk{rec} = All_full_step_kinematic;
                All_swing_length_L_catwalk{rec} = All_swing_length_L_concatenated;
                All_swing_length_catwalk{rec} = All_swing_length_concatenated;
                All_swing_duration_catwalk{rec} = All_swing_duration_concatenated;
                All_full_step_catwalk{rec}= All_full_step;
            else
                spiketimes_all_ladder{rec} = neuron_spikes;
                eventList_all_ladder{rec} = eventList;
                cluster_ids_all_ladder{rec} = clusters(:);
                validTimeSegments_all_ladder{rec} = validTimeSegments;
                recording_id_all_ladder{rec} = recording;
                mouse_id_all_ladder{rec} = Mouse_name;
                session_id_all_ladder{rec} = session;
                All_full_step_kinematic_ladder{rec} = All_full_step_kinematic;
                All_swing_length_L_ladder{rec} = All_swing_length_L_concatenated;
                All_swing_length_ladder{rec} = All_swing_length_concatenated;
                All_swing_duration_ladder{rec} = All_swing_duration_concatenated;
                All_full_step_ladder{rec}= All_full_step;
            end

            %% Append Validation Snapshot Case
            % In validation mode, only deterministic pre-shuffle inputs are
            % accumulated for later comparison across code versions.
            if eventLockSnapshotEnabled
                if isempty(spikeCounts_cache)
                    eventLockSnapshotCase.spikeCountsMatrix = [];
                else
                    eventLockSnapshotCase.spikeCountsMatrix = cell2mat(reshape(cellfun(@(x) x(:), spikeCounts_cache, 'UniformOutput', false), 1, []));
                end
                eventLockSnapshotCase.spikeCountsMatrixSize = size(eventLockSnapshotCase.spikeCountsMatrix);
                eventLockSnapshot = eventlock_add_case_snapshot(eventLockSnapshot, eventLockSnapshotCase);
            end

            All_time_trials{rec, condition} = time_trials/binSize; 
        end


        
    end

    Maps_all_rec_catwalk_iter{iteration} = Maps_all_rec_FR_catwalk;
    Maps_all_rec_ladder_iter{iteration} = Maps_all_rec_FR_ladder;
    nullDistributions_cat_iter{iteration} = nullDistributions_cat;
    nullDistributions_lad_iter{iteration} = nullDistributions_lad;

    % Mocap frames/times are in the full trial; Video* columns are relative to the cropped video start (trial window)
    if ~isempty(firstStepLog)
        firstStepTable = cell2table(firstStepLog, 'VariableNames', {'Mouse','Session','Trial','Task', ...
            'SubInterval','Limb','CropStart_s','PauseEndFrame','SwingOnsetFrame','StanceOnsetFrame', ...
            'SwingVideoTime_s','SwingVideoFrame','Comment'});
        firstStepTable.Task = categorical(firstStepTable.Task, [0 1], {'catwalk','ladder'});
        firstStepTable.VideoTrialID = strcat(firstStepTable.Mouse, '_', firstStepTable.Session, '_', firstStepTable.Trial, '*.avi');
        firstStepTable = movevars(firstStepTable, 'VideoTrialID', 'After', 'Trial');
        firstStepXlsx = fullfile(fileparts(mfilename('fullpath')), 'first_steps_video_check.xlsx');
        if exist(firstStepXlsx, 'file') % never overwrite the manually annotated sheet
            firstStepXlsx = fullfile(fileparts(mfilename('fullpath')), 'first_steps_video_check_rerun.xlsx');
        end
        writetable(firstStepTable, firstStepXlsx);
        fprintf('Saved first-step list (%d steps) to %s\n', height(firstStepTable), firstStepXlsx);
    end
    if ~isempty(firstStepNeuronLog)
        firstStepNeuronTable = cell2table(firstStepNeuronLog, 'VariableNames', {'Recording','Condition','Cluster_ID', ...
            'BestEvent','Mouse','Session','Trial','PauseEndFrame','Success'});
        save(fullfile(fileparts(mfilename('fullpath')), 'first_step_neuron_events.mat'), 'firstStepNeuronTable');
    end
end

%% Export PLS Source Dataset When Requested
% The PLS encoding project consumes this file directly instead of older
% Var_catwalk/Var_ladder or locomotor_dataset exports, so its raw inputs
% match the current event/PSTH preprocessing and segment boundaries.
if analysisConfig.exportPlsSource == 1 && ~eventLockSnapshotEnabled
    plsSource = build_eventlock_pls_source(params, analysisConfig, binSize, Onset_labels, ...
        eventList_all_catwalk, eventList_all_ladder, spiketimes_all_catwalk, spiketimes_all_ladder, ...
        cluster_ids_all_catwalk, cluster_ids_all_ladder, validTimeSegments_all_catwalk, validTimeSegments_all_ladder, ...
        recording_id_all_catwalk, recording_id_all_ladder, mouse_id_all_catwalk, mouse_id_all_ladder, ...
        session_id_all_catwalk, session_id_all_ladder);
    save(plsSourceOutputPath, '-struct', 'plsSource', '-v7.3');
    fprintf('Saved PLS source dataset to %s\n', plsSourceOutputPath);
end

% %% Persist The Populated Cluster Table
% % compare_ev_vs_psth reads the disk copy of the shared reference table, so
% % PSTH updates must always be flushed when we are not in snapshot mode.
% if ~eventLockSnapshotEnabled
%     save(psthTablePath, 'No_SS_Cluster_ID_Table', '-v7.3');
%     fprintf('Saved PSTH cluster table to %s\n', psthTablePath);
% end

%% Export Validation Snapshot When Requested
% Expose the captured deterministic snapshot to the caller so the
% reference-generation helper can save or compare it.
if exist('eventLockSnapshotEnabled', 'var') && eventLockSnapshotEnabled
    EVENTLOCK_VALIDATION_SNAPSHOT = eventLockSnapshot;
end

function angle_deg = local_joint_angle_3d(P1, P2, P3)
% local_joint_angle_3d  Angle (deg) at vertex P2 between segments P2->P1 and P2->P3.
%   P1, P2, P3 : Nx3 matrices of [X Y Z] marker coordinates (one row per frame).
%   angle_deg  : Nx1 vector of joint angles in degrees (180 = fully extended,
%                smaller values = more flexed).
    V1 = P1 - P2;
    V2 = P3 - P2;
    dotProd = sum(V1 .* V2, 2);
    normV1  = sqrt(sum(V1.^2, 2));
    normV2  = sqrt(sum(V2.^2, 2));
    cosAngle = dotProd ./ (normV1 .* normV2);
    cosAngle = max(min(cosAngle, 1), -1); % clip small numerical overshoot
    angle_deg = acosd(cosAngle);
end

function idx_stance_out = local_remove_pause_frames_from_stances(idx_stance, pauseIntervalsFrames, minRetainedFrames)
idx_stance_out = {};
for stanceIdx = 1:numel(idx_stance)
    stanceFrames = idx_stance{stanceIdx};
    keepMask = true(size(stanceFrames));
    for pauseIdx = 1:size(pauseIntervalsFrames,1)
        keepMask = keepMask & ~(stanceFrames >= pauseIntervalsFrames(pauseIdx,1) & stanceFrames <= pauseIntervalsFrames(pauseIdx,2));
    end

    if ~any(keepMask)
        continue
    end

    runStarts = find(diff([false, keepMask]) == 1);
    runEnds = find(diff([keepMask, false]) == -1);
    for runIdx = 1:numel(runStarts)
        retainedFrames = stanceFrames(runStarts(runIdx):runEnds(runIdx));
        if numel(retainedFrames) >= minRetainedFrames
            idx_stance_out{end+1} = retainedFrames; %#ok<AGROW>
        end
    end
end
end

function inside = local_windows_inside_segments(eventTimes, preWindow, postWindow, validTimeSegments)
% Vectorized check: returns a logical column flagging every event whose
% [event-preWindow, event+postWindow] window fits entirely inside one of
% the validTimeSegments rows.
eventTimes = eventTimes(:);
if isempty(validTimeSegments) || isempty(eventTimes)
    inside = false(numel(eventTimes), 1);
    return
end

segStarts = validTimeSegments(:,1)';
segEnds   = validTimeSegments(:,2)';
inside    = any((eventTimes - preWindow) >= segStarts & (eventTimes + postWindow) <= segEnds, 2);
end

function [aligned, keep] = local_build_aligned_matrix(eventTimes, edges, offsets, spikeCounts, validTimeSegments, preWindow, postWindow, nBins)
% Build the [nEvents x nBins] aligned spike-count matrix in one shot.
% Rows for out-of-range or out-of-segment events stay NaN (same shape as
% the previous loop-based version, so EventLockedPSTH sees identical input).
% keep (nEvents x 1 logical) flags which events were actually usable, in
% their ORIGINAL row order, so callers can consistently subset eventTimes,
% spikeRatePerEvent, kinematics, etc. without re-deriving this themselves.
nEv = numel(eventTimes);
aligned = NaN(nEv, nBins);
keep = false(nEv, 1);
if nEv == 0
    return
end

binIdx        = discretize(eventTimes(:), [edges(:); Inf]);
windowMatrix  = binIdx + offsets;
inRange       = all(windowMatrix >= 1 & windowMatrix <= numel(spikeCounts), 2);
inSegments    = local_windows_inside_segments(eventTimes, preWindow, postWindow, validTimeSegments);
keep          = inRange & inSegments;
if any(keep)
    aligned(keep, :) = spikeCounts(windowMatrix(keep, :));
end
end

function seed = local_make_subseed(baseSeed, varargin)
hashValue = uint32(baseSeed);

for valueIndex = 1:numel(varargin)
    token = local_seed_token(varargin{valueIndex});
    tokenBytes = uint8(token);
    for byteIndex = 1:numel(tokenBytes)
        hashValue = bitxor(hashValue, uint32(tokenBytes(byteIndex)));
        hashValue = uint32(mod(uint64(hashValue) * 16777619, 2^32));
    end
end

seed = double(mod(uint64(hashValue), 2^32 - 1));
if seed == 0
    seed = 1;
end
end

function token = local_seed_token(value)
if isnumeric(value) || islogical(value)
    token = mat2str(value);
elseif isstring(value)
    token = char(join(value, '|'));
elseif ischar(value)
    token = value;
else
    error('Unsupported seed token type: %s', class(value));
end
end

function params = local_apply_eventlock_psth_override(params, override)
if isfield(override, 'recordingIndices') && ~isempty(override.recordingIndices)
    params.shared.selection.recording_indices = override.recordingIndices;
    params.runtime.psth.recordingIndices = override.recordingIndices;
    params.runtime.pls.animal_idx = override.recordingIndices(1);
end
if isfield(override, 'conditionIndices') && ~isempty(override.conditionIndices)
    params.shared.selection.condition_indices = override.conditionIndices;
    params.runtime.psth.conditionIndices = override.conditionIndices;
    params.runtime.pls.condition = lower(params.shared.selection.condition_labels{override.conditionIndices(1)});
end
if isfield(override, 'behaviourIndices') && ~isempty(override.behaviourIndices)
    params.shared.selection.behaviour_indices = override.behaviourIndices;
    params.runtime.psth.behaviourIndices = override.behaviourIndices;
    params.runtime.psth.onsetLabels = params.shared.selection.event_labels(override.behaviourIndices);
    params.runtime.psth.observationLabels = params.shared.selection.observation_labels(override.behaviourIndices);
    params.runtime.pls.selected_observation_indices = override.behaviourIndices;
    params.runtime.pls.observation_labels = params.shared.selection.observation_labels(override.behaviourIndices);
    params.runtime.pls.observation_colors = params.pls.figure_style.beh_colors(override.behaviourIndices, :);
    params.runtime.pls.event_labels = params.runtime.pls.observation_labels;
end
if isfield(override, 'exportPlsSource') && ~isempty(override.exportPlsSource)
    params.psth.export.enabled = override.exportPlsSource;
    params.runtime.psth.exportPlsSource = override.exportPlsSource;
end
display_field_map = {
    'saveFig', 'save_fig';
    'saveFig3', 'save_fig3';
    'saveFig6', 'save_fig6';
    'plotRaster', 'plot_raster';
    'plotSpeed', 'plot_speed';
    'correlFR', 'correl_fr';
    'plotSteps', 'plot_steps';
    'strideMeasure', 'stride_measure';
    'plotHeatmapFR', 'plot_heatmap_fr';
    'plotPhaseFigures', 'plot_phase_figures';
    'binary', 'binary';
};
for field_idx = 1:size(display_field_map, 1)
    override_name = display_field_map{field_idx, 1};
    params_name = display_field_map{field_idx, 2};
    if isfield(override, override_name) && ~isempty(override.(override_name))
        params.psth.display.(params_name) = override.(override_name);
        params.runtime.psth.(override_name) = override.(override_name);
    end
end
end


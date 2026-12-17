%% CSP_SEGMENT_BEHAVIOUR Kinematics, pauses and step indices for one interval.
%
%   S = csp_segment_behaviour(mocapTable, timeValues, params, stepPeak)
%
% INPUTS
%   mocapTable  one trial's Analysis_*.xlsx table
%   timeValues  frame indices of one NaN-free sub-interval
%   params      csp_params_dataset() struct
%   stepPeak    struct with .prominence and .min_distance for THIS trial,
%               already resolved from the registry by the caller
%
% This is a faithful port of the old functions/segment_behaviour.m -- the
% numerics are unchanged -- with one structural fix: the old version decided
% whether to apply special peak-detection thresholds by testing
%
%   Mouse_name == cfg.specialStepPeakMouse && condition_idx == ... && trial == ...
%
% inside the detection loop. That coupled a leaf computation to global recording
% metadata and to condition INDEX numbering. The threshold is now resolved by
% the caller from the registry and passed in, so this function is pure.
%
% OUTPUT (field names kept from the original so downstream ports stay readable)
%   .time_mocap
%   .X_/Y_/Z_ traces per joint, .Instant_3Dspeed, .Instant_3Dspeed_body
%   .detected_pause_frames
%   .idx_swing .idx_stance .idx_swing_L .idx_stance_L .has_L .Px2_R
%
% Author: Charlotte Bichara

function S = csp_segment_behaviour(mocapTable, timeValues, params, stepPeak)
    arguments
        mocapTable table
        timeValues (1,:) double
        params struct
        stepPeak struct
    end

    smoothWindow = params.kinematic_smoothing_window;
    fsMocap = params.fs_mocap;
    tv = timeValues(1):timeValues(end);

    S = struct();
    S.time_mocap = mocapTable.Var1(tv) ./ 200;

    %% smoothed kinematics (X tail-referenced and sign-flipped; Z min-zeroed; Y raw)
    col = @(name) mocapTable.(name)(tv);
    back_x = col('back1_x');

    S.X_foot_R_raw = smooth(-(col('right_foot_x') - min(col('right_foot_x'))), smoothWindow);
    S.X_body_raw   = smooth(-(back_x - min(back_x)), smoothWindow);

    S.Z_foot_L  = smooth(col('left_foot_z')   - min(col('left_foot_z')),   smoothWindow);
    S.Z_foot_R  = smooth(col('right_foot_z')  - min(col('right_foot_z')),  smoothWindow);
    S.Z_ankle_R = smooth(col('right_ankle_z') - min(col('right_ankle_z')), smoothWindow);
    S.Z_knee_R  = smooth(col('right_knee_z')  - min(col('right_knee_z')),  smoothWindow);
    S.Z_hip_R   = smooth(col('right_hip_z')   - min(col('right_hip_z')),   smoothWindow);
    S.Z_ankle_L = smooth(col('left_ankle_z')  - min(col('left_ankle_z')),  smoothWindow);
    S.Z_knee_L  = smooth(col('left_knee_z')   - min(col('left_knee_z')),   smoothWindow);
    S.Z_hip_L   = smooth(col('left_hip_z')    - min(col('left_hip_z')),    smoothWindow);
    S.Z_body    = smooth(col('back1_z')       - min(col('back1_z')),       smoothWindow);

    S.X_foot_L  = smooth(-(col('left_foot_x')   - back_x), smoothWindow);
    S.X_foot_R  = smooth(-(col('right_foot_x')  - back_x), smoothWindow);
    S.X_ankle_R = smooth(-(col('right_ankle_x') - back_x), smoothWindow);
    S.X_knee_R  = smooth(-(col('right_knee_x')  - back_x), smoothWindow);
    S.X_hip_R   = smooth(-(col('right_hip_x')   - back_x), smoothWindow);
    S.X_ankle_L = smooth(-(col('left_ankle_x')  - back_x), smoothWindow);
    S.X_knee_L  = smooth(-(col('left_knee_x')   - back_x), smoothWindow);
    S.X_hip_L   = smooth(-(col('left_hip_x')    - back_x), smoothWindow);

    S.Y_foot_L  = smooth(col('left_foot_y'),   smoothWindow);
    S.Y_foot_R  = smooth(col('right_foot_y'),  smoothWindow);
    S.Y_ankle_R = smooth(col('right_ankle_y'), smoothWindow);
    S.Y_knee_R  = smooth(col('right_knee_y'),  smoothWindow);
    S.Y_hip_R   = smooth(col('right_hip_y'),   smoothWindow);
    S.Y_ankle_L = smooth(col('left_ankle_y'),  smoothWindow);
    S.Y_knee_L  = smooth(col('left_knee_y'),   smoothWindow);
    S.Y_hip_L   = smooth(col('left_hip_y'),    smoothWindow);
    S.Y_body    = smooth(col('back1_y'),       smoothWindow);

    %% instantaneous speeds (foot uses X_foot_R_raw; body uses X_body_raw)
    dt = diff(S.time_mocap);
    Vx = diff(S.X_foot_R_raw) ./ dt; Vy = diff(S.Y_foot_R) ./ dt; Vz = diff(S.Z_foot_R) ./ dt;
    S.Instant_3Dspeed = [0; sqrt(Vx.^2 + Vy.^2 + Vz.^2)];
    Vx = diff(S.X_body_raw) ./ dt; Vy = diff(S.Y_body) ./ dt; Vz = diff(S.Z_body) ./ dt;
    S.Instant_3Dspeed_body = [0; sqrt(Vx.^2 + Vy.^2 + Vz.^2)];

    %% pause detection from body speed
    below = S.Instant_3Dspeed_body' < params.pause_speed_threshold;
    minDuration = params.pause_min_duration_seconds * fsMocap;
    startIdx = strfind([0 below], [0 1]);
    endIdx   = strfind([below 0], [1 0]);
    validIntervals = find((endIdx - startIdx + 1) >= minDuration);
    S.detected_pause_frames = [startIdx(validIntervals)', endIdx(validIntervals)'];

    %% step detection per limb (L then R; R survives in idx_swing/idx_stance)
    S.idx_swing = {}; S.idx_stance = {};
    S.idx_swing_L = {}; S.idx_stance_L = {}; S.has_L = false; S.Px2_R = [];
    for side = ["L", "R"]
        if side == "R"
            X_foot = S.X_foot_R;
        else
            X_foot = S.X_foot_L;
        end

        % Px = stance-onset peaks (foot forward extreme); Px2 = swing-onset
        % troughs (foot backward extreme).
        [~, Px]  = findpeaks(X_foot, 'MinPeakProminence', stepPeak.prominence);
        [~, Px2] = findpeaks(-X_foot, 'MinPeakProminence', stepPeak.prominence, ...
            'MinPeakDistance', stepPeak.min_distance);

        Px = sort(Px); Px2 = sort(Px2);
        idx_swing = {}; idx_stance = {};
        ii = 1; j = 1; sw1 = 0; st1 = 0;
        if isempty(Px) || isempty(Px2); continue; end

        % Walk the two extremum sequences in lockstep, alternating stance and
        % swing intervals depending on which sequence starts first.
        if Px(1) < Px2(1)
            while ii <= length(Px) && j <= length(Px2)
                st1 = st1 + 1; idx_stance{st1} = Px(ii):Px2(j);
                if j < length(Px2) && ii < length(Px)
                    sw1 = sw1 + 1; idx_swing{sw1} = Px2(j):Px(ii+1);
                end
                ii = ii + 1; j = j + 1;
            end
        else
            while ii <= length(Px) && j <= length(Px2)
                sw1 = sw1 + 1; idx_swing{sw1} = Px2(j):Px(ii);
                if ii < length(Px) && j < length(Px2)
                    st1 = st1 + 1; idx_stance{st1} = Px(ii):Px2(j+1);
                end
                ii = ii + 1; j = j + 1;
            end
        end

        % --- Close the final swing/stance at the end of the crossing -----------
        % The loop above needs the NEXT extremum to close a swing or a stance, so
        % the last trough and the last peak are dropped. Those are real strides;
        % see include_edge_steps in csp_params_dataset.
        isEdgeSwing = false(1, numel(idx_swing));
        if params.include_edge_steps
            nSamples = numel(X_foot);
            lastSwingStart = local_last_start(idx_swing);
            if ~isempty(Px2) && Px2(end) > lastSwingStart && Px2(end) < nSamples
                idx_swing{end+1} = Px2(end):nSamples;
                isEdgeSwing(end+1) = true;
            end
            lastStanceStart = local_last_start(idx_stance);
            if ~isempty(Px) && Px(end) > lastStanceStart && Px(end) < nSamples
                idx_stance{end+1} = Px(end):nSamples;
            end
        end

        if params.pause_exclusion_enabled == 1 && ~isempty(S.detected_pause_frames)
            minRetained = max(1, round(params.pause_min_retained_stance_seconds * fsMocap));
            idx_stance = local_remove_pause_frames(idx_stance, S.detected_pause_frames, minRetained);
        end

        % An edge swing runs to the end of the recorded crossing rather than to a
        % detected peak, so its length is an artefact of where the data stops and
        % must not be judged against the outlier rule.
        swingLength = cellfun(@length, idx_swing);
        medSwing = median(swingLength(~isEdgeSwing));
        isOutlier = swingLength > medSwing + params.swing_outlier_multiplier * medSwing;
        idx_swing(isOutlier & ~isEdgeSwing) = [];

        if side == "L"
            S.idx_swing_L = idx_swing; S.idx_stance_L = idx_stance; S.has_L = true;
        else
            S.idx_swing = idx_swing; S.idx_stance = idx_stance; S.Px2_R = Px2;
        end
    end
end

%% LOCAL_LAST_START First sample of the last interval, or -Inf if there are none.
function firstIndex = local_last_start(intervals)
    if isempty(intervals)
        firstIndex = -Inf;
    else
        firstIndex = intervals{end}(1);
    end
end

%% LOCAL_REMOVE_PAUSE_FRAMES Cut detected pause frames out of each stance interval.
function idxStanceOut = local_remove_pause_frames(idxStance, pauseFrames, minRetainedFrames)
    idxStanceOut = {};
    for stanceIdx = 1:numel(idxStance)
        stanceFrames = idxStance{stanceIdx};
        keepMask = true(size(stanceFrames));
        for pauseIdx = 1:size(pauseFrames, 1)
            keepMask = keepMask & ~(stanceFrames >= pauseFrames(pauseIdx, 1) ...
                                  & stanceFrames <= pauseFrames(pauseIdx, 2));
        end
        if ~any(keepMask); continue; end
        % A stance interval with a pause cut out of its middle becomes two (or
        % more) separate runs; each surviving run above the minimum length is
        % kept as its own stance interval.
        runStarts = find(diff([false, keepMask]) == 1);
        runEnds   = find(diff([keepMask, false]) == -1);
        for runIdx = 1:numel(runStarts)
            retained = stanceFrames(runStarts(runIdx):runEnds(runIdx));
            if numel(retained) >= minRetainedFrames
                idxStanceOut{end+1} = retained; %#ok<AGROW>
            end
        end
    end
end

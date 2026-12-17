%% CSP_SEGMENT_EVENT_ONSETS Extract paired step onsets from one segment only.
%
%   onsets = csp_segment_event_onsets(segment)
%   [onsets, stepFrames] = csp_segment_event_onsets(segment)
%   [onsets, stepFrames, firstStep] = csp_segment_event_onsets(segment)
%   [onsets, stepFrames, firstStep, stepRanges] = csp_segment_event_onsets(segment)
%
% INPUT
%   segment  output of csp_segment_behaviour for one NaN-free interval
%
% OUTPUT
%   onsets      1 x 4 cell array in Dataset event order:
%               {R swing, R stance, L swing, L stance}
%   stepFrames  matching full-step lengths in mocap frames. Swing and stance
%               share the paired step length; cleanup_v2 used it to order
%               event-aligned trials before generating its finite null.
%   firstStep   matching logical flags marking the first step of that limb
%               after each detected pause in this segment. Swing and stance
%               share one flag per step, exactly as cleanup_v2's
%               isfirststep_R / isfirststance_R aliased to each other.
%   stepRanges  right-limb steps only: [first swing frame, last stance frame] of
%               each paired step, one row per step in the same order as
%               onsets{1}. These are the frames of the whole step on this
%               segment's mocap clock, which is what a per-step trace is cut from.
%
% Left events are empty when segment.has_L is false. This pure function keeps
% no state, so indices from an earlier trial or sub-interval cannot create
% events in the current segment.
%
% Author: Charlotte Bichara

function [onsets, stepFrames, firstStep, stepRanges] = csp_segment_event_onsets(segment)
    arguments
        segment (1,1) struct
    end

    %% require the fields csp_segment_behaviour produces
    required = {'time_mocap', 'idx_swing', 'idx_stance', ...
        'idx_swing_L', 'idx_stance_L', 'has_L', 'detected_pause_frames'};
    missing = required(~isfield(segment, required));
    if ~isempty(missing)
        error('csp_segment_event_onsets:missingField', ...
            'Segment is missing required field(s): %s.', strjoin(missing, ', '));
    end

    %% right-side events, then left-side events if present
    onsets = cell(1, 4);
    stepFrames = cell(1, 4);
    firstStep = cell(1, 4);
    pauseEnds = local_pause_end_times(segment);

    [onsets{1}, onsets{2}, rightFrames, rightStarts, rightStops] = local_paired_onsets( ...
        segment.time_mocap, segment.idx_swing, segment.idx_stance);
    stepRanges = [rightStarts(:), rightStops(:)];
    stepFrames{1} = rightFrames;
    stepFrames{2} = rightFrames;
    rightFirst = local_first_step_flags(segment.time_mocap, rightStarts, pauseEnds);
    firstStep{1} = rightFirst;
    firstStep{2} = rightFirst;

    if segment.has_L
        [onsets{3}, onsets{4}, leftFrames, leftStarts] = local_paired_onsets( ...
            segment.time_mocap, segment.idx_swing_L, segment.idx_stance_L);
        stepFrames{3} = leftFrames;
        stepFrames{4} = leftFrames;
        leftFirst = local_first_step_flags(segment.time_mocap, leftStarts, pauseEnds);
        firstStep{3} = leftFirst;
        firstStep{4} = leftFirst;
    else
        onsets{3} = zeros(0, 1);
        onsets{4} = zeros(0, 1);
        stepFrames{3} = zeros(0, 1);
        stepFrames{4} = zeros(0, 1);
        firstStep{3} = false(0, 1);
        firstStep{4} = false(0, 1);
    end
end

%% LOCAL_PAUSE_END_TIMES Pause end frames as times on this segment's mocap clock.
%
% cleanup_v2 compared swing onsets against detected_pause(2, :), which is
% time_mocap at the pause's last frame -- NOT the offset-subtracted onset time
% the events themselves carry. local_first_step_flags therefore compares on the
% raw time_mocap clock too, so both sides of the subtraction agree.
function pauseEnds = local_pause_end_times(segment)
    frames = segment.detected_pause_frames;
    if isempty(frames)
        pauseEnds = zeros(0, 1);
        return
    end
    pauseEnds = segment.time_mocap(frames(:, 2));
end

%% LOCAL_FIRST_STEP_FLAGS Flag the one step of this limb that starts soonest after each pause.
%
% One flag per pause, awarded to the nearest step starting at or after the pause
% end; a pause with no step after it awards nothing, and two pauses can award
% the same step (it is flagged once). Steps before the first pause are never
% first steps, and a segment with no detected pause has none at all.
function flags = local_first_step_flags(timeMocap, startFrames, pauseEnds)
    flags = false(numel(startFrames), 1);
    if isempty(startFrames) || isempty(pauseEnds)
        return
    end
    startTimes = timeMocap(startFrames(:));
    for p = 1:numel(pauseEnds)
        gap = startTimes - pauseEnds(p);
        gap(gap < 0) = Inf;
        [minGap, idx] = min(gap);
        if isfinite(minGap)
            flags(idx) = true;
        end
    end
end

%% LOCAL_PAIRED_ONSETS Onsets of interval pairs sharing a transition frame.
function [startValues, partnerValues, stepFrames, startFrames, stopFrames] = ...
        local_paired_onsets(timeMocap, starts, partners)
    startValues = zeros(numel(starts), 1);
    partnerValues = zeros(numel(starts), 1);
    stepFrames = zeros(numel(starts), 1);
    startFrames = zeros(numel(starts), 1);
    stopFrames = zeros(numel(starts), 1);
    nPairs = 0;
    for i = 1:numel(starts)
        for j = 1:numel(partners)
            if ismember(starts{i}(end), partners{j})
                nPairs = nPairs + 1;
                startValues(nPairs) = timeMocap(starts{i}(1)) - timeMocap(1);
                partnerValues(nPairs) = timeMocap(partners{j}(1)) - timeMocap(1);
                stepFrames(nPairs) = partners{j}(end) - starts{i}(1) + 1;
                startFrames(nPairs) = starts{i}(1);
                stopFrames(nPairs) = partners{j}(end);
                break
            end
        end
    end
    startValues = startValues(1:nPairs);
    partnerValues = partnerValues(1:nPairs);
    stepFrames = stepFrames(1:nPairs);
    startFrames = startFrames(1:nPairs);
    stopFrames = stopFrames(1:nPairs);
end

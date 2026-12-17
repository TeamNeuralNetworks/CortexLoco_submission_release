%% CSP_EVENT_WINDOW_MASK Events whose complete window stays in one segment.
%
%   keep = csp_event_window_mask(eventRows, segmentId, preSamples, postSamples)
%
% EVENTROWS are integer row indices. PRE/POSTSAMPLES are nonnegative window
% extents. An event is retained only when both endpoints and the event itself
% belong to the same positive segment.
%
% Author: Charlotte Bichara

function keep = csp_event_window_mask(eventRows, segmentId, preSamples, postSamples)
    arguments
        eventRows (:,1) double {mustBeInteger}
        segmentId (:,1) double
        preSamples (1,1) double {mustBeInteger, mustBeNonnegative}
        postSamples (1,1) double {mustBeInteger, mustBeNonnegative}
    end

    %% keep only events whose window endpoints stay inside the array bounds
    nRows = numel(segmentId);
    left = eventRows - preSamples;
    right = eventRows + postSamples;
    keep = eventRows >= 1 & eventRows <= nRows & left >= 1 & right <= nRows;

    candidate = find(keep);
    if isempty(candidate)
        return
    end

    %% among those, keep only events whose window stays inside one segment
    centreSegment = segmentId(eventRows(candidate));
    same = centreSegment > 0 & ...
        segmentId(left(candidate)) == centreSegment & ...
        segmentId(right(candidate)) == centreSegment;
    keep(candidate) = same;
end

%% CSP_SEGMENT_INTERIOR_MASK Rows at least MARGINSAMPLES from each segment edge.
%
%   keep = csp_segment_interior_mask(segmentId, marginSamples)
%
% Positive segment ids define contiguous observed segments. A retained row stays
% inside the same positive segment when shifted MARGINSAMPLES earlier or later.
%
% Author: Charlotte Bichara

function keep = csp_segment_interior_mask(segmentId, marginSamples)
    arguments
        segmentId (:,1) double
        marginSamples (1,1) double {mustBeInteger, mustBeNonnegative}
    end

    %% only rows inside a positive segment can qualify
    keep = false(size(segmentId));
    rows = find(segmentId > 0);
    if isempty(rows)
        return
    end

    %% keep only those whose margin on both sides stays in the same segment
    keep(rows) = csp_event_window_mask(rows, segmentId, marginSamples, marginSamples);
end

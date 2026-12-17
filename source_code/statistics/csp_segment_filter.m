%% CSP_SEGMENT_FILTER Apply a causal filter independently inside each segment.
%
%   out = csp_segment_filter(data, kernel, segmentId)
%
% DATA and SEGMENTID share their row count. Positive SEGMENTID values identify
% valid source segments; zero marks rows outside every segment. The filter state
% is reset at each segment, so the end of one crossing cannot contribute to the
% beginning of another. Rows outside segments are returned as NaN.
%
% KERNEL is a causal FIR vector, such as csp_causal_kernel(...).
%
% Author: Charlotte Bichara

function out = csp_segment_filter(data, kernel, segmentId)
    arguments
        data double
        kernel double
        segmentId (:,1) double
    end

    if size(data, 1) ~= numel(segmentId)
        error('csp_segment_filter:sizeMismatch', ...
            'DATA has %d rows but SEGMENTID has %d.', size(data, 1), numel(segmentId));
    end
    if isempty(kernel)
        error('csp_segment_filter:emptyKernel', 'KERNEL must not be empty.');
    end

    %% filter each segment independently, resetting the filter state at its start
    out = nan(size(data));
    segments = unique(segmentId(segmentId > 0), 'stable');
    for s = segments(:)'
        rows = find(segmentId == s);
        local_assert_contiguous(rows, s);
        filtered = conv2(data(rows, :), kernel(:), 'full');
        out(rows, :) = filtered(1:numel(rows), :);
    end
end

%% LOCAL_ASSERT_CONTIGUOUS A segment's rows must form one unbroken range.
function local_assert_contiguous(rows, segment)
    if isempty(rows) || any(diff(rows) ~= 1)
        error('csp_segment_filter:noncontiguousSegment', ...
            'Segment %g does not occupy one contiguous row range.', segment);
    end
end

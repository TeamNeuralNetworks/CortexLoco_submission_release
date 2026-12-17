%% CSP_SEGMENT_SUPPORT_MASK Rows with complete kernel-plus-lag support.
%
%   keep = csp_segment_support_mask(segmentId, lags, kernelLength)
%
% A retained target row has:
%   * the full causal target-filter history inside its segment, and
%   * for every requested lag, both the shifted predictor row and that
%     predictor's full causal filter history inside the same segment.
%
% This produces one common row set for zero-, optimal- and all-lag models.
%
% Author: Charlotte Bichara

function keep = csp_segment_support_mask(segmentId, lags, kernelLength)
    arguments
        segmentId (:,1) double
        lags (1,:) double {mustBeInteger}
        kernelLength (1,1) double {mustBeInteger, mustBePositive}
    end

    %% the retained row range per segment: enough room for history and every lag
    keep = false(size(segmentId));
    history = kernelLength - 1;
    minLag = min([0, lags]);
    maxLag = max([0, lags]);

    segments = unique(segmentId(segmentId > 0), 'stable');
    for s = segments(:)'
        rows = find(segmentId == s);
        if isempty(rows) || any(diff(rows) ~= 1)
            error('csp_segment_support_mask:noncontiguousSegment', ...
                'Segment %g does not occupy one contiguous row range.', s);
        end

        first = rows(1) + history - minLag;
        last = rows(end) - maxLag;
        if first <= last
            keep(first:last) = true;
        end
    end
end

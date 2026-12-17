%% CSP_GROUP_CIRCULAR_SHIFT Rotate complete multichannel groups independently.
%
%   shifted = csp_group_circular_shift(data, groupId, stream, minShift)
%   [shifted, offsets] = ...
%
% DATA is T x C and GROUPID is T x 1. Every positive group is circularly
% shifted by one independently drawn offset, applied identically to all C
% columns. Rows with non-positive group ids are unchanged. Consequently the
% surrogate preserves each group's samples, autocorrelation, event intervals,
% and between-channel timing while never transferring data between groups.
%
% MINSHIFT is the requested minimum circular distance from the unshifted data,
% in samples. For a short group it is capped at floor(groupLength/2), the
% largest possible circular distance. Groups need at least two rows.
%
% Author: Charlotte Bichara

function [shifted, offsets] = csp_group_circular_shift(data, groupId, stream, minShift)
    arguments
        data
        groupId (:,1) double
        stream (1,1) RandStream
        minShift (1,1) double {mustBeInteger, mustBeNonnegative}
    end

    if size(data, 1) ~= numel(groupId)
        error('csp_group_circular_shift:sizeMismatch', ...
            'DATA has %d rows but GROUPID has %d.', size(data, 1), numel(groupId));
    end

    %% shift each group independently by a randomly drawn, minimum-distance offset
    shifted = data;
    groups = unique(groupId(groupId > 0), 'stable');
    offsets = zeros(numel(groups), 2);
    for k = 1:numel(groups)
        rows = find(groupId == groups(k));
        n = numel(rows);
        if n < 2
            error('csp_group_circular_shift:groupTooShort', ...
                'Group %g has %d row; circular surrogates need at least two.', ...
                groups(k), n);
        end

        effectiveMin = min(max(1, minShift), floor(n / 2));
        candidates = find(min((1:n-1), n - (1:n-1)) >= effectiveMin);
        offset = candidates(randi(stream, numel(candidates)));
        shifted(rows, :) = circshift(data(rows, :), offset, 1);
        offsets(k, :) = [groups(k), offset];
    end
end

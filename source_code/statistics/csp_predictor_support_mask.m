%% CSP_PREDICTOR_SUPPORT_MASK Behaviour rows with complete neural support.
%
%   keep = csp_predictor_support_mask( ...
%       ds.segment_id, ds.ephys_segment_id, lags, kernelLength)
%
% TARGETSEGMENTID is positive only where behaviour was observed.
% EPHYSSEGMENTID extends across the neural-only context stored around each
% behaviour segment. A target row is retained when every requested lag and the
% complete causal-filter history of its neural source stay inside the matching
% ephys segment.
%
% Behaviour history is deliberately not tested here. Behaviour filtering is
% reset at the observed segment boundary; neural support and behaviour
% ownership are separate contracts.
%
% Author: Antoine Valera

function keep = csp_predictor_support_mask( ...
        targetSegmentId, ephysSegmentId, lags, kernelLength)
    arguments
        targetSegmentId (:,1) double
        ephysSegmentId (:,1) double
        lags (1,:) double {mustBeInteger}
        kernelLength (1,1) double {mustBeInteger, mustBePositive}
    end

    if numel(targetSegmentId) ~= numel(ephysSegmentId)
        error('csp_predictor_support_mask:sizeMismatch', ...
            'Target and ephys segment vectors must have equal length.');
    end

    %% start from rows with an observed target inside its own ephys segment
    nRows = numel(targetSegmentId);
    history = kernelLength - 1;
    keep = targetSegmentId > 0 & ephysSegmentId == targetSegmentId;
    candidate = find(keep);

    %% for each lag, drop any candidate whose shifted source (or its filter
    %% history) leaves the same ephys segment
    for lag = lags
        source = candidate + lag;
        firstHistory = source - history;
        valid = source >= 1 & source <= nRows & firstHistory >= 1;
        checked = find(valid);
        valid(checked) = ...
            ephysSegmentId(source(checked)) == targetSegmentId(candidate(checked)) & ...
            ephysSegmentId(firstHistory(checked)) == targetSegmentId(candidate(checked));
        keep(candidate(~valid)) = false;
        candidate = candidate(valid);
        if isempty(candidate)
            break
        end
    end
end

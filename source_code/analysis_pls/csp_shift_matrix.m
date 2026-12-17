%% CSP_SHIFT_MATRIX Shift columns in time, respecting Dataset segments.
%
%   out = csp_shift_matrix(X, -20, segmentId)
%
% A NEGATIVE lag makes out(t) draw on EARLIER rows of X, so a model using the
% result to predict a behaviour at time t is asking whether the neuron LEADS
% the movement. A positive lag means it follows.
%
% A value is returned only when target and shifted source rows belong to the
% same positive segment; every unavailable row is NaN. The old zero-filled,
% segment-blind behaviour is not supported because it silently changes the
% model design at recording boundaries.
%
% Author: Antoine Valera

function out = csp_shift_matrix(X, lag, segmentId)
    arguments
        X double
        lag (1,1) double {mustBeInteger}
        segmentId (:,1) double
    end

    T = size(X, 1);
    if numel(segmentId) ~= T
        error('csp_shift_matrix:sizeMismatch', ...
            'X has %d rows but SEGMENTID has %d.', T, numel(segmentId));
    end

    %% shift rows by lag, leaving the vacated rows NaN
    out = nan(size(X));

    if lag == 0
        out = X;
    elseif lag > 0
        if lag < T
            out(1:T-lag, :) = X(lag+1:T, :);
        end
    else
        if -lag < T
            out(1-lag:T, :) = X(1:T+lag, :);
        end
    end

    %% null out any row whose source fell outside the same segment
    target = (1:T)';
    source = target + lag;
    valid = source >= 1 & source <= T & segmentId > 0;
    candidate = find(valid);
    valid(candidate) = segmentId(candidate) == segmentId(source(candidate));
    out(~valid, :) = NaN;
end

%% CSP_EVENT_KERNEL_PREDICTORS Replicate each event channel at every kernel tap.
%
%   Z = csp_event_kernel_predictors(events, taps, segmentId)
%
% EVENTS is T x B onset impulse trains, TAPS a 1 x L grid of sample offsets.
% The result is T x (B*L) in channel-major order: channel b owns the columns
% (b-1)*L + (1:L).
%
% The model being built is rate(t) = sum_tau k(tau) * event(t - tau), so the
% column for tap tau must hold event(t - tau). csp_shift_matrix(X, lag) returns
% X(t + lag), which is why the shift applied here is NEGATIVE tau. Getting this
% backwards silently mirrors every kernel, so it lives in one function that both
% the observed fit and the surrogates call.
%
% Rows whose source sample falls outside the same behaviour segment are NaN;
% callers restrict themselves to the segment interior, where none are.
%
% Author: Antoine Valera

function Z = csp_event_kernel_predictors(events, taps, segmentId)
    arguments
        events double
        taps (1,:) double {mustBeInteger}
        segmentId (:,1) double
    end

    [T, B] = size(events);
    L = numel(taps);
    Z = nan(T, B * L);

    %% one shift per tap fills that tap's column in every channel at once
    for li = 1:L
        Z(:, (0:B-1) * L + li) = csp_shift_matrix(events, -taps(li), segmentId);
    end
end

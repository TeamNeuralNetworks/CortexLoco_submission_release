%% CSP_CORRELOGRAM Auto- or cross-correlogram of two spike trains, in counts per 1 ms bin.
%
%   [counts, lags] = csp_correlogram(spikesA)                   % autocorrelogram
%   [counts, lags] = csp_correlogram(spikesA, spikesB)          % cross-correlogram
%   [counts, lags] = csp_correlogram(spikesA, spikesB, 'bin_s', 0.001, 'max_lag_s', 0.05)
%
% COUNTS(k) is the number of (A, B) spike pairs whose lag B - A falls in
% [LAGS(k), LAGS(k) + bin_s). LAGS are bin LEFT edges from -max_lag_s to
% +max_lag_s, as in the manuscript's Auto_Cross_correlogram.m, so the count at
% LAGS == 0 is the bin just after coincidence.
%
% Normalisation, as the script did it:
%   autocorrelogram   counts / numel(A), with the zero-lag bin (the spike
%                     paired with itself) set to 0 first
%   cross-correlogram counts / (numel(A) * numel(B))
% Pass 'normalise', false for the raw pair counts.
%
% The script built each correlogram with a loop over every spike of A against all
% of B. This returns identical counts but only looks at the spikes of B inside
% the lag window of each spike of A, which matters for units with 10^5 spikes.
%
% Author: Charlotte Bichara

function [counts, lags] = csp_correlogram(spikesA, spikesB, opts)
    arguments
        spikesA (:,1) double
        spikesB (:,1) double = []
        opts.bin_s (1,1) double {mustBePositive} = 0.001
        opts.max_lag_s (1,1) double {mustBePositive} = 0.05
        opts.normalise (1,1) logical = true
    end

    %% decide auto vs cross
    isAuto = nargin < 2 || isempty(spikesB);
    if isAuto
        spikesB = spikesA;
    end
    spikesA = sort(spikesA);
    spikesB = sort(spikesB);

    %% bin edges: lags are the left edges, one extra edge closes the last bin
    lags = -opts.max_lag_s:opts.bin_s:opts.max_lag_s;
    edges = [lags, lags(end) + opts.bin_s];

    %% histogram the lags of the spikes of B near each spike of A
    counts = zeros(1, numel(lags));
    reach = opts.max_lag_s + 2 * opts.bin_s;      % generous margin, histcounts does the exact cut
    first = zeros(numel(spikesA), 1);
    last = zeros(numel(spikesA), 1);
    for i = 1:numel(spikesA)
        % binary search for the spikes of B within the window of this spike of A
        first(i) = local_lower_bound(spikesB, spikesA(i) - reach);
        last(i) = local_lower_bound(spikesB, spikesA(i) + reach) - 1;
    end
    for i = 1:numel(spikesA)
        if last(i) >= first(i)
            differences = spikesB(first(i):last(i)) - spikesA(i);
            counts = counts + histcounts(differences, edges);
        end
    end

    %% normalise as the manuscript script did
    if opts.normalise
        if isAuto
            % remove the spike paired with itself, then divide by the spike count
            zeroBin = ceil(numel(lags) / 2);
            counts(zeroBin) = 0;
            counts = counts / numel(spikesA);
        else
            counts = counts / (numel(spikesA) * numel(spikesB));
        end
    end
end

%% LOCAL_LOWER_BOUND Index of the first element of sorted v that is >= x (numel(v)+1 if none).
function k = local_lower_bound(v, x)
    low = 1;
    high = numel(v) + 1;
    while low < high
        mid = floor((low + high) / 2);
        if v(mid) < x
            low = mid + 1;
        else
            high = mid;
        end
    end
    k = low;
end

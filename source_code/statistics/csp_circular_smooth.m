%% CSP_CIRCULAR_SMOOTH Moving average of each row of a phase profile, wrapped around the cycle.
%
%   S = csp_circular_smooth(M, span)
%
% A step cycle has no edges: bin 1 follows the last bin. Each row of M is
% averaged over SPAN bins with the ends joined, so a peak near the start or the end
% of the cycle is not flattened. An even SPAN is reduced by one, the way MATLAB's
% smooth does, so csp_circular_smooth(M, 10) averages over 9 bins, as the
% manuscript's heatmaps do. NaN bins are ignored in the average.
%
% Author: Charlotte Bichara

function S = csp_circular_smooth(M, span)
    arguments
        M double
        span (1,1) double {mustBePositive, mustBeInteger}
    end

    %% make the span odd, so the window is centred on the bin
    if mod(span, 2) == 0
        span = span - 1;
    end

    %% join the ends: copy half a window from the other side of the cycle
    half = floor(span / 2);
    nBins = size(M, 2);
    padded = [M(:, mod((1:half) - half - 1, nBins) + 1), M, M(:, mod((1:half) - 1, nBins) + 1)];

    %% average along the padded cycle, then drop the padding
    S = movmean(padded, span, 2, 'omitnan');
    S = S(:, half + 1:half + nBins);
end

%% CSP_PSTH_HALF_MAX_WIDTH Width, in ms, between the interpolated half-max crossings either side of one peak.
%
%   widthMs = csp_psth_half_max_width(absZ, peakIdx, timeMs)
%
% ABSZ is a 1 x nBins |z| trace, PEAKIDX the bin of the peak to measure,
% TIMEMS the matching time axis (used only for its bin spacing). Width is
% measured by linearly interpolating the two half-max crossing points, not by
% counting whole bins above half-max (counting whole bins rounds too
% coarsely to usefully separate a narrow peak from a broader one). Returns
% NaN if PEAKIDX is not a positive peak.
%
% Shared by csp_psth_peak_width_gate.m (the post-hoc filter on an existing
% significance decision) and csp_psth_widest_qualifying_peak.m (the
% threshold-free search used to fold the same width criterion into the null
% itself), so both measure width identically.
%
% Author: Charlotte Bichara

function widthMs = csp_psth_half_max_width(absZ, peakIdx, timeMs)
    arguments
        absZ (1,:) double
        peakIdx (1,1) double
        timeMs (1,:) double
    end

    peakVal = absZ(peakIdx);
    if ~isfinite(peakVal) || peakVal <= 0
        widthMs = NaN;
        return
    end
    halfMax = peakVal / 2;
    binMs = mean(diff(timeMs));
    nBins = numel(absZ);

    %% walk outward from the peak to the two half-max crossings, interpolating each
    left = peakIdx;
    while left > 1 && absZ(left - 1) >= halfMax
        left = left - 1;
    end
    if left > 1
        leftEdgeBin = (left - 1) + (halfMax - absZ(left - 1)) / (absZ(left) - absZ(left - 1));
    else
        leftEdgeBin = left; % ran off the window edge; no crossing to interpolate
    end

    right = peakIdx;
    while right < nBins && absZ(right + 1) >= halfMax
        right = right + 1;
    end
    if right < nBins
        rightEdgeBin = right + (halfMax - absZ(right)) / (absZ(right + 1) - absZ(right));
    else
        rightEdgeBin = right;
    end

    widthMs = (rightEdgeBin - leftEdgeBin) * binMs;
end

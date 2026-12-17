%% CSP_PSTH_WIDEST_QUALIFYING_PEAK Tallest local |z| max whose own half-max width clears a floor, no threshold involved.
%
%   [peakZ, peakLagIdx] = csp_psth_widest_qualifying_peak(z, timeMs, minWidthMs)
%
% Threshold-free counterpart to csp_psth_peak_width_gate.m's candidate search:
% that function only ever considers local maxima that ALREADY clear a
% pre-computed significance threshold, because it is filtering an existing
% decision. This function has no threshold to filter against -- it exists to
% compute the SAME width-gated statistic on a shuffle, where no threshold
% exists yet (the whole point is to derive one FROM this statistic's null
% distribution). So every local maximum of |z| is a candidate regardless of
% height; candidates are tried tallest-first, and the first one whose own
% half-max width (csp_psth_half_max_width.m) clears MINWIDTHMS is returned.
%
% Used by csp_run_psth_cleanup_v2_compat.m's optional
% params.null_width_gate_bins path to build a genuinely joint amplitude+width
% null: applying this SAME search to every shuffle (not just the observed
% trace) means the threshold that comes out of that null distribution already
% has the width criterion baked in, rather than the width criterion being a
% separate, uncalibrated filter bolted on afterward.
%
% Returns NaN/NaN if Z has no local maximum, or none of them clear
% MINWIDTHMS.
%
% Author: Charlotte Bichara

function [peakZ, peakLagIdx] = csp_psth_widest_qualifying_peak(z, timeMs, minWidthMs)
    arguments
        z (1,:) double
        timeMs (1,:) double
        minWidthMs (1,1) double {mustBeNonnegative}
    end

    %% every local maximum is a candidate -- no threshold pre-filter, unlike the post-hoc gate
    absZ = abs(z);
    candidates = find(islocalmax(absZ));
    if isempty(candidates)
        peakZ = NaN;
        peakLagIdx = NaN;
        return
    end
    [~, order] = sort(absZ(candidates), 'descend');
    candidates = candidates(order);

    %% tallest-first: accept the first candidate whose own half-max width clears the floor
    for k = 1:numel(candidates)
        idx = candidates(k);
        if csp_psth_half_max_width(absZ, idx, timeMs) >= minWidthMs
            peakZ = absZ(idx);
            peakLagIdx = idx;
            return
        end
    end
    peakZ = NaN;
    peakLagIdx = NaN;
end

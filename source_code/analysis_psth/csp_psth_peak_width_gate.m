%% CSP_PSTH_PEAK_WIDTH_GATE Post-hoc half-max width filter on top of an existing PSTH significance decision.
%
%   gated = csp_psth_peak_width_gate(psthResults, minWidthMs)
%
% A pure filter, not a rerun: csp_run_psth's significance test only ever asks
% "how tall is the tallest bin", so a one-bin spike-timing artifact and a
% broad, sustained modulation of the same height are equally significant. This
% adds a second, independent criterion on top of that decision -- the
% significant peak's half-max width, in ms.
%
% Width is measured by linearly interpolating the two half-max crossing
% points, not by counting whole bins above half-max (counting whole bins
% rounds too coarsely to usefully separate a narrow peak from a broader one)
% -- see csp_psth_half_max_width.m, shared with csp_psth_widest_qualifying_peak.m.
%
% FALLBACK TO THE NEXT-BEST PEAK: a trace can carry more than one real bump
% -- e.g. a tall narrow artifact plus a shorter, wider, genuinely sustained
% one that PLS also agrees with. Gating on the single global |z| max alone
% would exclude that pair outright just because the TALLEST bin happens to
% be narrow, discarding the wider peak's evidence along with it. Instead,
% every local maximum of |z| that itself clears the same threshold that made
% the pair significant in the first place (psthResults.null.threshold_z) is
% a legitimate candidate; candidates are tried tallest-first, and the pair
% stays significant as soon as one of them is wide enough. The ACCEPTED
% peak -- not necessarily the tallest bin -- is what peak_width_ms,
% accepted_peak_lag_ms and accepted_peak_z now describe, so a downstream
% figure can mark the peak that is actually driving the decision.
%
% Every field other than .significant/.peak_width_ms/.accepted_peak_lag_ms/
% .accepted_peak_z/.min_peak_width_ms is passed through unchanged, so the
% output is a drop-in replacement anywhere a csp.results.psth struct is
% consumed.
%
% Author: Charlotte Bichara

function gated = csp_psth_peak_width_gate(psthResults, minWidthMs)
    arguments
        psthResults struct
        minWidthMs (1,1) double {mustBeNonnegative}
    end

    %% for every currently-significant pair, accept the tallest local peak that is also wide enough
    [nNeurons, nEventTypes, ~] = size(psthResults.psth_null_z);
    peakWidthMs = nan(nNeurons, nEventTypes);
    acceptedLagMs = nan(nNeurons, nEventTypes);
    acceptedZ = nan(nNeurons, nEventTypes);
    stillSignificant = false(nNeurons, nEventTypes);
    for n = 1:nNeurons
        for e = 1:nEventTypes
            if ~psthResults.significant(n, e)
                continue
            end
            trace = reshape(psthResults.psth_null_z(n, e, :), 1, []);
            threshold = psthResults.null.threshold_z(n, e);
            [accepted, width, lagMs, signedZ] = local_best_qualifying_peak( ...
                trace, psthResults.time_ms, threshold, minWidthMs);
            peakWidthMs(n, e) = width;
            if accepted
                stillSignificant(n, e) = true;
                acceptedLagMs(n, e) = lagMs;
                acceptedZ(n, e) = signedZ;
            end
        end
    end

    gated = psthResults;
    gated.significant = stillSignificant;
    gated.peak_width_ms = peakWidthMs;
    gated.accepted_peak_lag_ms = acceptedLagMs;
    gated.accepted_peak_z = acceptedZ;
    gated.min_peak_width_ms = minWidthMs;
end

%% LOCAL_BEST_QUALIFYING_PEAK Tallest-first search over every local |z| max that clears THRESHOLD, for one wide enough.
function [accepted, width, lagMs, signedZ] = local_best_qualifying_peak(z, timeMs, threshold, minWidthMs)
    absZ = abs(z);
    [globalPeakVal, globalPeakIdx] = max(absZ, [], 'omitnan');
    if ~isfinite(globalPeakVal) || globalPeakVal <= 0
        accepted = false; width = NaN; lagMs = NaN; signedZ = NaN;
        return
    end

    %% candidate peaks: every local max plus the global max, deduplicated, above threshold
    isLocalMax = islocalmax(absZ);
    candidates = unique([find(isLocalMax), globalPeakIdx]);
    candidates = candidates(absZ(candidates) >= threshold);
    [~, order] = sort(absZ(candidates), 'descend');
    candidates = candidates(order);

    %% tallest-first: accept the first candidate whose own half-max width clears the gate
    width = csp_psth_half_max_width(absZ, globalPeakIdx, timeMs); % reported even when nothing is accepted
    accepted = false; lagMs = NaN; signedZ = NaN;
    for k = 1:numel(candidates)
        idx = candidates(k);
        candidateWidth = csp_psth_half_max_width(absZ, idx, timeMs);
        if candidateWidth >= minWidthMs
            accepted = true;
            width = candidateWidth;
            lagMs = timeMs(idx);
            signedZ = z(idx);
            return
        end
    end
end

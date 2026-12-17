%% CSP_PSTH_EVENT_LOCKED_NULL One cleanup_v2-compatible observed/null PSTH, plus an optional joint amplitude+width null.
%
%   [observed, z, threshold, pVariance, pPeak, jointThreshold, jointPeakZ, jointSig, jointLagMs, jointP] = ...
%       csp_psth_event_locked_null(aligned, params, stream, timeMs)
%
% ALIGNED is one neuron x event's aligned spike-count rows (occurrences x
% time bins). Builds the observed PSTH and its circular-shift null exactly as
% cleanup_v2's own EventLockedPSTH does: independent per-row circular shift
% every shuffle (see the inline comment below for why the random draw order
% must be preserved even for all-NaN rows), the same Gaussian smoothing
% applied to both sides, population-SD z-scoring, and a max-|z|-over-time
% threshold at params.z_threshold_percentile.
%
% Extracted out of csp_run_psth_cleanup_v2_compat.m as its own top-level
% function (unchanged otherwise) so it is directly unit-testable against a
% synthetic ALIGNED matrix -- see tests/csp_test_psth_joint_null.m -- without
% needing a full legacy-registry Dataset.
%
% JOINT AMPLITUDE+WIDTH NULL (params.null_width_gate_bins > 0, default off).
% csp_psth_peak_width_gate.m applies the half-max-width criterion AFTER the
% amplitude-only significance decision above, as a post-hoc filter. This is
% the alternative: fold the SAME width criterion into the null itself, by
% applying csp_psth_widest_qualifying_peak's tallest-first, width-qualifying
% search to every shuffle (reusing the shuffled z-traces already built for
% the amplitude-only null, no extra shuffling) as well as to the observed
% trace, then deriving jointThreshold from THAT statistic's own null
% distribution. The result is a genuinely joint calibration -- "how tall does
% a width-qualifying peak get by chance" -- rather than an amplitude
% threshold with width filtered on afterward. Purely additive: does not
% affect threshold/z/pPeak above, which are unchanged either way. jointP is
% that statistic's own permutation p-value, (1 + #shuffles whose
% width-qualifying peak is at least as tall) / (n_shuffle + 1), and 1 when the
% observed trace has no width-qualifying peak at all.
%
% Author: Charlotte Bichara

function [observed, z, threshold, pVariance, pPeak, jointThreshold, jointPeakZ, jointSig, jointLagMs, jointP] = ...
        csp_psth_event_locked_null(aligned, params, stream, timeMs)
    jointThreshold = NaN; jointPeakZ = NaN; jointSig = false; jointLagMs = NaN; jointP = NaN;
    observed = smoothdata(mean(aligned, 1, 'omitnan'), 2, 'gaussian', params.smooth_bins);
    if params.n_shuffle < 1
        z = nan(size(observed));
        threshold = NaN;
        pVariance = NaN;
        pPeak = NaN;
        return
    end

    nRows = size(aligned, 1);
    nBins = size(aligned, 2);
    shuffled = nan(params.n_shuffle, nBins);
    for s = 1:params.n_shuffle
        shifted = aligned;
        for r = 1:nRows
            % cleanup_v2 draws one randi() per row every shuffle, even when the
            % row is all-NaN, so the draw must happen before the NaN check or
            % every later row's random shift desyncs from the legacy sequence.
            offset = randi(stream, nBins);
            row = aligned(r, :);
            if ~any(isfinite(row)); continue; end
            shifted(r, :) = circshift(row, [0, offset]);
        end
        shuffled(s, :) = smoothdata(mean(shifted, 1, 'omitnan'), 2, 'gaussian', params.smooth_bins);
    end

    % cleanup_v2 standardizes with the population SD (std(...,1)), and only
    % floors the SD used for the null threshold distribution -- the observed
    % z-score itself is left undivided-by-zero on the rare zero-variance bin.
    nullMean = mean(shuffled, 1, 'omitnan');
    nullSd = std(shuffled, 1, 1, 'omitnan');
    z = (observed - nullMean) ./ nullSd;
    safeNullSd = max(nullSd, 1e-6);
    shuffledZ = (shuffled - nullMean) ./ safeNullSd;
    peakNull = max(abs(shuffledZ), [], 2, 'omitnan');
    threshold = prctile(peakNull, params.z_threshold_percentile);

    observedVar = var(observed, 'omitnan');
    shuffledVar = var(shuffled, 0, 2, 'omitnan');
    pVariance = (1 + nnz(shuffledVar >= observedVar)) / (params.n_shuffle + 1);
    observedPeak = max(abs(z), [], 2, 'omitnan');
    pPeak = (1 + nnz(peakNull >= observedPeak)) / (numel(peakNull) + 1);

    % Experimental joint amplitude+width null (see the header and
    % csp_psth_widest_qualifying_peak.m): apply the SAME tallest-first,
    % width-qualifying peak search to every shuffle -- reusing shuffledZ
    % already built above, no extra shuffling -- so the resulting threshold
    % is calibrated against "how tall does a width-qualifying peak get by
    % chance", not amplitude alone with width filtered on afterward.
    if params.null_width_gate_bins > 0
        minWidthMs = params.null_width_gate_bins * params.bin_ms;
        jointPeakNull = nan(params.n_shuffle, 1);
        for s = 1:params.n_shuffle
            jointPeakNull(s) = csp_psth_widest_qualifying_peak( ...
                shuffledZ(s, :), timeMs, minWidthMs);
        end
        jointThreshold = prctile(jointPeakNull, params.z_threshold_percentile);
        [jointPeakZ, jointPeakIdx] = csp_psth_widest_qualifying_peak(z, timeMs, minWidthMs);
        jointSig = isfinite(jointPeakZ) && isfinite(jointThreshold) && jointPeakZ > jointThreshold;
        % the joint statistic's own p-value; no qualifying observed peak means nothing to test
        if isfinite(jointPeakZ)
            jointP = (1 + nnz(jointPeakNull >= jointPeakZ)) / (params.n_shuffle + 1);
        else
            jointP = 1;
        end
        if jointSig
            jointLagMs = timeMs(jointPeakIdx);
        end
    end
end

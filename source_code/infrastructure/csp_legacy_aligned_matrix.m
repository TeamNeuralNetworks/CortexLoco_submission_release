%% CSP_LEGACY_ALIGNED_MATRIX Legacy aligned-count matrix, one row per event at its ORIGINAL row index.
%
%   [aligned, keep] = csp_legacy_aligned_matrix(eventTimes, edges, offsets, ...
%       spikeCounts, validSegments)
%
% aligned is [nEvents x numel(offsets)]. Events whose window leaves the
% recording or straddles a segment boundary stay NaN at their own row rather
% than being compacted out, and keep flags which rows are usable -- the same
% contract as cleanup_v2's local_build_aligned_matrix, whose second output
% exists so callers can subset event-indexed vectors (spike rates, first-step
% flags, kinematics) consistently.
%
% ROW LAYOUT MATTERS. cleanup_v2's shuffle draws one randi() per row every
% iteration regardless of whether the row is all-NaN, so which random shift
% lands on which event depends on the event's physical row index. Its PSTH call
% site therefore packs the valid rows to the top immediately before shuffling
% while its reliability call sites keep them positional; callers here have to
% make the same choice deliberately rather than inherit one from this function.
%
% Author: Charlotte Bichara

function [aligned, keep] = csp_legacy_aligned_matrix(eventTimes, edges, offsets, ...
        spikeCounts, validSegments)
    nEvents = numel(eventTimes);
    nBins = numel(offsets);
    aligned = nan(nEvents, nBins);
    binIdx = discretize(eventTimes(:), [edges(:); Inf]);
    inside = csp_legacy_windows_inside_segments(eventTimes, ...
        abs(offsets(1)) * (edges(2) - edges(1)), ...
        offsets(end) * (edges(2) - edges(1)), validSegments);
    keep = isfinite(binIdx) & inside(:) & binIdx + offsets(1) >= 1 & ...
        binIdx + offsets(end) <= numel(spikeCounts);
    if any(keep)
        aligned(keep, :) = spikeCounts(binIdx(keep) + offsets);
    end
end

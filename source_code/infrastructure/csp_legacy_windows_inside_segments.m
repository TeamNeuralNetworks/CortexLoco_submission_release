%% CSP_LEGACY_WINDOWS_INSIDE_SEGMENTS Keep only windows fully contained in one legacy segment.
%
%   inside = csp_legacy_windows_inside_segments(eventTimes, pre, post, segments)
%
% eventTimes are on the cleanup_v2 concatenated time axis, pre/post are the
% window half-widths in seconds, and segments is the nSegments x 2 [start stop]
% matrix from ds.cleanup_v2_legacy.valid_time_segments. An event whose window
% straddles a segment boundary is excluded outright rather than zero-padded,
% because cleanup_v2's local_windows_inside_segments does the same.
%
% Author: Charlotte Bichara

function inside = csp_legacy_windows_inside_segments(eventTimes, pre, post, segments)
    inside = false(size(eventTimes));
    for i = 1:numel(eventTimes)
        t0 = eventTimes(i) - pre;
        t1 = eventTimes(i) + post;
        inside(i) = any(t0 >= segments(:, 1) & t1 <= segments(:, 2));
    end
end

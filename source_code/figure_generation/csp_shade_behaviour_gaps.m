%% CSP_SHADE_BEHAVIOUR_GAPS Mark neural-only context in time-domain figures.
%
%   csp_shade_behaviour_gaps(ax, ds.time, ds.segment_id, ...
%       ds.ephys_segment_id, ds.bin_size, ylim(ax))
%
% Grey patches identify rows where electrophysiology is available but behaviour
% is not observed. Drawing this same encoding in every multi-segment figure
% prevents concatenated source trials from looking like one continuous walk.
%
% Call before plotting the foreground data so traces, events and spikes remain
% visible over the patches.
%
% Author: Charlotte Bichara

function handles = csp_shade_behaviour_gaps( ...
        ax, time, segmentId, ephysSegmentId, binSize, yRange)
    arguments
        ax (1,1) matlab.graphics.axis.Axes
        time (:,1) double
        segmentId (:,1) double
        ephysSegmentId (:,1) double
        binSize (1,1) double {mustBePositive}
        yRange (1,2) double
    end

    if numel(time) ~= numel(segmentId) || numel(time) ~= numel(ephysSegmentId)
        error('csp_shade_behaviour_gaps:sizeMismatch', ...
            'TIME and both ownership vectors must have equal length.');
    end

    %% find the neural-only gap spans and the internal ephys-segment boundaries
    gap = segmentId == 0 & ephysSegmentId > 0;
    edges = diff([false; gap; false]);
    spans = [find(edges == 1), find(edges == -1) - 1];
    boundaries = find(diff(ephysSegmentId) ~= 0 & ...
        ephysSegmentId(1:end-1) > 0 & ephysSegmentId(2:end) > 0) + 1;
    handles = gobjects(size(spans, 1) + numel(boundaries), 1);

    %% shade each gap span
    for i = 1:size(spans, 1)
        x0 = time(spans(i, 1));
        x1 = time(spans(i, 2)) + binSize;
        handles(i) = patch(ax, [x0 x1 x1 x0], yRange([1 1 2 2]), ...
            [0.65 0.65 0.65], 'FaceAlpha', 0.28, 'EdgeColor', 'none', ...
            'HandleVisibility', 'off');
    end

    %% draw a white divider line at each internal segment boundary
    for i = 1:numel(boundaries)
        x = time(boundaries(i));
        handles(size(spans, 1) + i) = plot(ax, [x x], yRange, '-', ...
            'Color', [1 1 1], 'LineWidth', 1.4, 'HandleVisibility', 'off');
    end
end

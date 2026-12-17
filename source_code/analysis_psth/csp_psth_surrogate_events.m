%% CSP_PSTH_SURROGATE_EVENTS Shift complete event trains within each segment.
%
%   eventTimes = csp_psth_surrogate_events(ds, columns, edges, stream, minShift)
%
% One circular offset per segment is shared by every selected event channel.
% This preserves event counts, circular inter-event intervals, and the relative
% timing among gait channels, while retaining source-trial ownership. Every
% returned centre is checked for complete neural support over EDGES.
%
% Author: Charlotte Bichara

function [eventTimes, offsets] = csp_psth_surrogate_events( ...
        ds, eventColumns, edges, stream, minShiftSamples, cropSamples)
    arguments
        ds struct
        eventColumns (1,:) double {mustBeInteger, mustBePositive}
        edges (1,:) double
        stream (1,1) RandStream
        minShiftSamples (1,1) double {mustBeInteger, mustBeNonnegative}
        cropSamples (1,1) double {mustBeInteger, mustBeNonnegative} = 0
    end

    %% rotate the selected event columns, one shared offset per segment
    interior = csp_segment_interior_mask(ds.segment_id, cropSamples);
    eventData = ds.event_matrix(:, eventColumns);
    eventData(~interior, :) = 0;
    shiftGroups = ds.segment_id;
    shiftGroups(~interior) = 0;
    [shiftedEvents, offsets] = csp_group_circular_shift( ...
        eventData, shiftGroups, stream, minShiftSamples);
    preSamples = ceil(abs(min(0, edges(1))) * ds.sr);
    postSamples = ceil(max(0, edges(end)) * ds.sr);
    eventTimes = cell(1, numel(eventColumns));

    %% require every shifted event centre to keep its complete neural window
    for e = 1:numel(eventColumns)
        eventRows = find(shiftedEvents(:, e) > 0);
        complete = csp_event_window_mask( ...
            eventRows, ds.ephys_segment_id, preSamples, postSamples);
        if any(~complete)
            error('csp_psth_surrogate_events:outsideSupport', ...
                'A shifted event lacks its complete neural window.');
        end
        eventTimes{e} = ds.time(eventRows);
    end
end

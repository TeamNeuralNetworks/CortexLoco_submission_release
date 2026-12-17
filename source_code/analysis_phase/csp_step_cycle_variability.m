%% CSP_STEP_CYCLE_VARIABILITY Step-timing variability of one recording.
%
%   [cv, durations] = csp_step_cycle_variability(ds)
%   [cv, durations] = csp_step_cycle_variability(ds, csp_params_phase_dtw())
%
% A cycle runs from one reference-event onset (R swing) to the next within one
% crossing; a pair of onsets spanning two crossings is concatenation, not
% locomotion, and is skipped. Cycles far from the median duration (outside
% params.min_cycle_ratio to params.max_cycle_ratio times the median) are usually
% a missed or doubled step and are dropped. CV is the standard deviation over the
% mean of the remaining durations, NaN when fewer than params.min_cycles remain.
%
% This is the quantity the manuscript calls step variability, and the only part of
% the former linear-phase analysis the manuscript still relies on.
%
% Author: Charlotte Bichara

function [cv, durations] = csp_step_cycle_variability(ds, params)
    arguments
        ds struct
        params struct = csp_params_phase_dtw()
    end

    %% reference-event onsets
    idx = find(strcmp(ds.event_names, params.cycle_reference_event), 1);
    if isempty(idx)
        error('csp_step_cycle_variability:unknownEvent', ...
            'Unknown reference event %s. Available: %s', ...
            params.cycle_reference_event, strjoin(ds.event_names, ', '));
    end
    onsets = ds.time(ds.event_matrix(:, idx) > 0);
    segStart = [ds.segment_map.offset];
    segEnd = segStart + [ds.segment_map.duration];

    %% keep consecutive onsets that fall in the same crossing
    durations = [];
    for k = 1:numel(onsets) - 1
        sa = find(segStart <= onsets(k) & segEnd >= onsets(k), 1);
        sb = find(segStart <= onsets(k + 1) & segEnd >= onsets(k + 1), 1);
        if isempty(sa) || isempty(sb) || sa ~= sb
            continue
        end
        durations(end+1) = onsets(k + 1) - onsets(k); %#ok<AGROW>
    end

    %% drop missed or doubled steps
    if ~isempty(durations)
        med = median(durations);
        durations = durations(durations <= params.max_cycle_ratio * med & ...
            durations >= params.min_cycle_ratio * med);
    end

    %% coefficient of variation
    cv = NaN;
    if numel(durations) >= params.min_cycles
        cv = std(durations) / mean(durations);
    end
end

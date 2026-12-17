%% CSP_EVENT_KERNEL_POSITIONS Where each neuron's event-kernel window should sit, from its onset PLS or PSTH peaks.
%
%   positions = csp_event_kernel_positions(clusterIds, peakSource, params)
%   positions = csp_event_kernel_positions(clusterIds, peakSource, params, cyclePeriodMs)
%
% For each neuron, takes the peak lags of its two highest-ranked channels
% (peakSource.best_ev and best_lag_ms -- csp_run_event_kernel normalises
% either the onset PLS lag scan or the onset PSTH to this same shape, see its
% params.window_source) and returns the centre of a window of the span that
% params.kernel_range_ms defines, placed so that both peaks lie at least
% params.positioned_margin_ms inside its edges. Centres snap to
% params.positioned_grid_ms, so neurons sharing a centre share one fit.
%
% WHY THE TWO LEADING PEAKS, NOT JUST THE PREFERRED ONE
% The kernel arbitrates between channels. A window built around the preferred
% lag alone contains the preferred channel's response and may truncate its
% closest competitor, pre-judging the arbitration it exists to perform.
% Containing the top two lets them compete on equal terms. The channels ranked
% third and fourth may still fall outside; they are the least likely owners.
%
% WHEN THE TWO PEAKS ARE A CYCLE APART
% The PLS lag grid spans more than one step cycle, so a peak at lag tau and one
% at tau +/- one cycle are equally valid readings of the same periodic response.
% When a neuron's two peaks are too far apart to share a window, and
% params.positioned_alias_fold is true and the recording's cycle period is
% given, the runner-up's peak is replaced by whichever of its one-cycle aliases
% (up to two cycles either way) lies nearest the leading peak, and placement is
% retried. Only neurons that could not be placed otherwise are shifted, so every
% neuron that already fits keeps exactly the window it would have had without
% this rule. top2_raw_lag_ms keeps the peak as the PLS reported it, and
% top2_shift_cycles says how many cycles it was moved.
%
% WHEN NO WINDOW FITS
% The span may not exceed one step cycle (see csp_params_event_kernel.m), so two
% peaks more than span - 2 x margin apart cannot share a window. Such a neuron
% still gets the grid centre nearest its peaks' midpoint, but contains_top2 is
% false and reason says why; its channel attribution should not be read, and
% csp_event_kernel_results_to_records leaves it out. A neuron absent from the PLS
% results, or with fewer than two finite peaks, keeps the centre of
% params.kernel_range_ms and is flagged the same way.
%
% The peaks come from the same recording the kernel then fits, so latencies read
% off a positioned window are partly determined by its placement and are not
% independent estimates.
%
% OUTPUT
%   table, one row per clusterIds entry: cluster_id, top1_behaviour,
%   top2_behaviour, top1_lag_ms, top2_lag_ms (after any shift), top2_raw_lag_ms,
%   top2_shift_cycles, centre_ms, contains_top2, reason ('' when contains_top2
%   is true)
%
% Author: Antoine Valera

function positions = csp_event_kernel_positions(clusterIds, peakSource, params, cyclePeriodMs)
    arguments
        clusterIds double
        peakSource struct
        params struct
        % The recording's measured step period; NaN disables the one-cycle shift.
        cyclePeriodMs (1,1) double = NaN
    end

    %% window geometry from the parameters
    span = diff(params.kernel_range_ms);
    half = span / 2;
    margin = params.positioned_margin_ms;
    step = params.positioned_grid_ms;
    defaultCentre = mean(params.kernel_range_ms);
    if 2 * margin >= span
        error('csp_event_kernel_positions:marginTooLarge', ...
            'A %g ms margin on each side leaves no room inside a %g ms window.', margin, span);
    end
    % A peak counts as inside when it is no further than this from the centre.
    % The tolerance only absorbs floating-point noise on ms values.
    reachFromCentre = half - margin + 1e-9;
    allowShift = isfield(params, 'positioned_alias_fold') && params.positioned_alias_fold && ...
        isfinite(cyclePeriodMs) && cyclePeriodMs > 0;

    %% one row per requested neuron, flagged until a window is found
    n = numel(clusterIds);
    top1 = repmat({''}, n, 1);
    top2 = repmat({''}, n, 1);
    lag1 = nan(n, 1);
    lag2 = nan(n, 1);
    lag2Raw = nan(n, 1);
    shiftCycles = zeros(n, 1);
    centre = repmat(defaultCentre, n, 1);
    contains = false(n, 1);
    reason = repmat({''}, n, 1);

    for i = 1:n
        row = find(peakSource.cluster_ids(:) == clusterIds(i), 1);
        if isempty(row)
            reason{i} = 'not_in_pls';
            continue
        end

        %% rank this neuron's channels by the EV at their own peak lag
        ev = peakSource.best_ev(row, :);
        lag = peakSource.best_lag_ms(row, :);
        usable = find(isfinite(ev) & isfinite(lag));
        if numel(usable) < 2
            reason{i} = 'fewer_than_two_peaks';
            continue
        end
        [~, order] = sort(ev(usable), 'descend');
        best = usable(order(1:2));
        top1{i} = peakSource.behaviours{best(1)};
        top2{i} = peakSource.behaviours{best(2)};
        lag1(i) = lag(best(1));
        lag2(i) = lag(best(2));
        lag2Raw(i) = lag2(i);

        %% place the window on the two peaks as reported
        [centre(i), contains(i)] = local_place(lag1(i), lag2(i), span, step, reachFromCentre);

        %% if they cannot share a window, try the runner-up one cycle nearer
        if ~contains(i) && allowShift
            shifts = -2:2;
            aliases = lag2Raw(i) + shifts * cyclePeriodMs;
            [~, nearest] = min(abs(aliases - lag1(i)));
            [shiftedCentre, shiftedFits] = local_place(lag1(i), aliases(nearest), span, step, reachFromCentre);
            if shiftedFits
                lag2(i) = aliases(nearest);
                shiftCycles(i) = shifts(nearest);
                centre(i) = shiftedCentre;
                contains(i) = true;
            end
        end
        if ~contains(i)
            reason{i} = 'peaks_too_far_apart';
        end
    end

    %% assemble the table
    positions = table(clusterIds(:), top1, top2, lag1, lag2, lag2Raw, shiftCycles, centre, contains, reason, ...
        'VariableNames', {'cluster_id', 'top1_behaviour', 'top2_behaviour', ...
            'top1_lag_ms', 'top2_lag_ms', 'top2_raw_lag_ms', 'top2_shift_cycles', ...
            'centre_ms', 'contains_top2', 'reason'});
end

%% LOCAL_PLACE Nearest grid centre to two peaks' midpoint that keeps both inside by the margin.
%
% Returns the grid point nearest the midpoint and fits = false when no centre
% works, so a flagged neuron still gets a sensible (if truncating) window.
function [centre, fits] = local_place(lagA, lagB, span, step, reachFromCentre)
    midpoint = (lagA + lagB) / 2;
    nearest = step * round(midpoint / step);
    % Search far enough either side that every feasible centre is considered.
    candidates = nearest + step * (-(ceil(span / step) + 1):(ceil(span / step) + 1));
    ok = abs(lagA - candidates) <= reachFromCentre & abs(lagB - candidates) <= reachFromCentre;
    fits = any(ok);
    centre = nearest;
    if fits
        feasible = candidates(ok);
        % Ties go to the first, i.e. the earlier (more negative) centre.
        [~, pick] = min(abs(feasible - midpoint));
        centre = feasible(pick);
    end
end

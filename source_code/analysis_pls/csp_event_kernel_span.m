%% CSP_EVENT_KERNEL_SPAN The widest alias-free kernel span for one recording's own step cycle.
%
%   spanMs = csp_event_kernel_span(requestedSpanMs, cyclePeriodMs, stepMs)
%
% A channel's events recur every cycle, so k(tau) and k(tau + one cycle) align to
% exactly the same onsets. A window as wide as the cycle therefore cannot be
% distinguished from its own alias -- its two end taps coincide -- and a wider one
% rings at the cycle period instead of measuring a response. The span must stay
% STRICTLY below the measured period; equality is not sufficient.
%
% Returns the largest multiple of 2 * stepMs that is at most requestedSpanMs and
% strictly less than cyclePeriodMs. The grid is 2 * stepMs rather than stepMs so
% that the half-span is a whole number of taps and the window stays symmetric
% about its centre.
%
% WHY THIS CAPS BUT NEVER WIDENS
% Recordings with long cycles could carry wider windows, and a wider window would
% place more neurons without needing the one-cycle rule. It is deliberately not
% done. Cycle duration differs systematically between the two tasks, so a span
% that followed the period would be reliably wider on the ladder than on the
% catwalk, and every between-task comparison of channel attribution would then
% confound window width with task -- which is the comparison the analysis exists
% to make. Every recording keeps the same requested span except where its own
% cycle forbids it, and only those recordings differ.
%
% Author: Antoine Valera

function spanMs = csp_event_kernel_span(requestedSpanMs, cyclePeriodMs, stepMs)
    arguments
        requestedSpanMs (1,1) double {mustBePositive}
        cyclePeriodMs (1,1) double
        stepMs (1,1) double {mustBePositive}
    end

    %% a period that could not be measured constrains nothing
    % csp_event_kernel_design returns NaN when a recording has no usable
    % interval between successive onsets of the same channel.
    if ~isfinite(cyclePeriodMs) || cyclePeriodMs <= 0
        spanMs = requestedSpanMs;
        return
    end

    %% the widest span this cycle admits, on a whole-tap symmetric grid
    grid = 2 * stepMs;
    % Largest multiple of grid strictly below the period: subtracting one whole
    % grid step before rounding up is what makes it strict when the period is
    % itself a multiple of the grid.
    admissible = grid * ceil(cyclePeriodMs / grid - 1);
    spanMs = min(requestedSpanMs, admissible);

    if spanMs < grid
        error('csp_event_kernel_span:cycleTooShort', ...
            ['A %g ms step cycle admits no alias-free kernel wider than %g ms at a ' ...
             '%g ms tap step, which is narrower than a single symmetric window.'], ...
            cyclePeriodMs, admissible, stepMs);
    end
end

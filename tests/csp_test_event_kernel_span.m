%% CSP_TEST_EVENT_KERNEL_SPAN Regression checks for capping the kernel span to one step cycle.
%
%   report = csp_test_event_kernel_span()
%
% csp_event_kernel_span returns the widest span a recording's own cycle admits
% without aliasing. These checks pin down the rules that matter: the span stays
% strictly below the period (equality aliases the two end taps onto each other),
% it lands on a grid that keeps the half-span a whole number of taps, a long
% cycle leaves the requested span untouched, and an unmeasurable period
% constrains nothing.
%
% The three recordings in this dataset that the cap actually binds on are
% included by name, so a change in the rule shows up as a failure here rather
% than as a silently different run.
%
% Author: Antoine Valera

function report = csp_test_event_kernel_span()
    checks = {};

    checks{end+1} = local_check('a long cycle leaves the requested span untouched', ...
        csp_event_kernel_span(300, 625, 10) == 300);
    checks{end+1} = local_check('a cycle just above the request leaves it untouched', ...
        csp_event_kernel_span(300, 310, 10) == 300);
    checks{end+1} = local_check('a cycle equal to the request is capped below it', ...
        csp_event_kernel_span(300, 300, 10) == 280);
    checks{end+1} = local_check('m0040 runway: 250 ms cycle caps 300 ms to 240 ms', ...
        csp_event_kernel_span(300, 250, 10) == 240);
    checks{end+1} = local_check('m0031 runway: 260 ms cycle caps 300 ms to 240 ms', ...
        csp_event_kernel_span(300, 260, 10) == 240);
    checks{end+1} = local_check('the cap is always strictly below the cycle', ...
        local_always_strict());
    checks{end+1} = local_check('the half-span is always a whole number of taps', ...
        local_half_span_whole());
    checks{end+1} = local_check('an unmeasurable cycle leaves the span untouched', ...
        csp_event_kernel_span(300, NaN, 10) == 300);
    checks{end+1} = local_check('an impossibly short cycle errors rather than returning junk', ...
        local_errors_when_too_short());

    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_event_kernel_span ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_event_kernel_span:failed', ...
            '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_ALWAYS_STRICT Over a sweep of periods, the span never reaches the cycle.
function passed = local_always_strict()
    passed = true;
    for cycle = 120:5:1300
        span = csp_event_kernel_span(300, cycle, 10);
        if span >= cycle
            passed = false;
            return
        end
    end
end

%% LOCAL_HALF_SPAN_WHOLE The returned span is even in taps, so +/- half lands on the grid.
function passed = local_half_span_whole()
    passed = true;
    for cycle = 120:5:1300
        span = csp_event_kernel_span(300, cycle, 10);
        if mod(span / 2, 10) ~= 0
            passed = false;
            return
        end
    end
end

%% LOCAL_ERRORS_WHEN_TOO_SHORT A cycle below one grid step has no admissible window.
function passed = local_errors_when_too_short()
    try
        csp_event_kernel_span(300, 15, 10);
        passed = false;
    catch err
        passed = strcmp(err.identifier, 'csp_event_kernel_span:cycleTooShort');
    end
end

%% LOCAL_CHECK One named pass/fail row of the report.
function row = local_check(name, passed)
    row = struct('check', {name}, 'passed', logical(passed));
end

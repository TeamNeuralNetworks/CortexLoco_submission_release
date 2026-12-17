%% CSP_TEST_EVENT_KERNEL_POSITIONS Regression checks for placing each neuron's event-kernel window.
%
%   report = csp_test_event_kernel_positions()
%
% csp_event_kernel_positions places a window of fixed span so that the peaks of
% a neuron's two highest-EV onset PLS channels both lie a margin inside it.
% These checks pin its rules down on synthetic PLS results whose answers are
% known: channels are ranked by EV rather than by lag; the centre is the grid
% point nearest the two peaks' midpoint that satisfies the margin; a peak
% exactly at the margin counts as inside; peaks too far apart are flagged
% rather than forced; and a neuron missing from the PLS keeps the default
% centre and is flagged.
%
% Author: Antoine Valera

function report = csp_test_event_kernel_positions()
    checks = {};

    checks{end+1} = local_check('two peaks 100 ms apart: centred between them, inside', ...
        local_centred_between());
    checks{end+1} = local_check('channels are ranked by EV, not by lag', ...
        local_ranked_by_ev());
    checks{end+1} = local_check('a peak exactly at the margin counts as inside', ...
        local_margin_inclusive());
    checks{end+1} = local_check('peaks more than span - 2 x margin apart are flagged', ...
        local_too_far_apart());
    checks{end+1} = local_check('a neuron missing from the PLS keeps the default centre, flagged', ...
        local_missing_neuron());
    checks{end+1} = local_check('peaks a cycle apart fit once the runner-up moves one cycle nearer', ...
        local_shift_rescues());
    checks{end+1} = local_check('a neuron that already fits is never shifted', ...
        local_no_shift_when_fits());
    checks{end+1} = local_check('with the shift disabled, the same neuron stays flagged', ...
        local_shift_disabled());

    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_event_kernel_positions ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_event_kernel_positions:failed', ...
            '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_CENTRED_BETWEEN R stance at -260, R swing at -160: midpoint -210, grid point -200.
function passed = local_centred_between()
    P = csp_event_kernel_positions(1, local_pls(1, [0.3 0.4 0.1 0.1], [-160 -260 -50 0]), local_params());
    % -200 +/- 150 with a 50 ms margin admits -300..-100: both peaks inside.
    passed = P.contains_top2 && P.centre_ms == -200 && strcmp(P.top1_behaviour{1}, 'R stance') && ...
        strcmp(P.top2_behaviour{1}, 'R swing') && isempty(P.reason{1});
end

%% LOCAL_RANKED_BY_EV The two latest peaks have the lowest EV, so they must not be chosen.
function passed = local_ranked_by_ev()
    P = csp_event_kernel_positions(1, local_pls(1, [0.05 0.05 0.5 0.4], [0 10 -300 -280]), local_params());
    passed = strcmp(P.top1_behaviour{1}, 'L swing') && strcmp(P.top2_behaviour{1}, 'L stance') && ...
        P.top1_lag_ms == -300 && P.top2_lag_ms == -280 && P.contains_top2;
end

%% LOCAL_MARGIN_INCLUSIVE Peaks at -300 and -110 around a -200 centre: -300 sits exactly on the margin.
function passed = local_margin_inclusive()
    P = csp_event_kernel_positions(1, local_pls(1, [0.4 0.3 0 0], [-300 -110 0 0]), local_params());
    passed = P.contains_top2 && P.centre_ms == -200;
end

%% LOCAL_TOO_FAR_APART Peaks 400 ms apart cannot share a 300 ms window with 50 ms margins.
function passed = local_too_far_apart()
    P = csp_event_kernel_positions(1, local_pls(1, [0.4 0.3 0 0], [-350 50 0 0]), local_params());
    passed = ~P.contains_top2 && strcmp(P.reason{1}, 'peaks_too_far_apart') && P.centre_ms == -150;
end

%% LOCAL_MISSING_NEURON Cluster 9 is not in the PLS results at all.
function passed = local_missing_neuron()
    P = csp_event_kernel_positions(9, local_pls(1, [0.4 0.3 0 0], [-200 -150 0 0]), local_params());
    passed = ~P.contains_top2 && strcmp(P.reason{1}, 'not_in_pls') && P.centre_ms == 0;
end

%% LOCAL_PLS A minimal onset PLS result: one row per cluster, four channels.
function pls = local_pls(clusterIds, bestEv, bestLagMs)
    pls = struct('cluster_ids', clusterIds(:), ...
        'behaviours', {{'R swing', 'R stance', 'L swing', 'L stance'}}, ...
        'best_ev', bestEv, 'best_lag_ms', bestLagMs);
end

%% LOCAL_PARAMS The default window geometry: 300 ms span, 50 ms margin, 50 ms grid.
function params = local_params()
    params = csp_params_event_kernel('window_mode', 'positioned');
end

%% LOCAL_CHECK One named pass/fail row of the report.
function row = local_check(name, passed)
    row = struct('check', {name}, 'passed', logical(passed));
end

%% LOCAL_SHIFT_RESCUES Leading -350, runner-up +50, cycle 310: the alias at -260 fits beside -350.
function passed = local_shift_rescues()
    P = csp_event_kernel_positions(1, local_pls(1, [0.4 0.3 0 0], [-350 50 0 0]), local_params(), 310);
    % Centre -300 +/- 150 with a 50 ms margin admits -400..-200: both -350 and -260 inside.
    passed = P.contains_top2 && P.top2_shift_cycles == -1 && P.top2_lag_ms == -260 && ...
        P.top2_raw_lag_ms == 50 && P.centre_ms == -300;
end

%% LOCAL_NO_SHIFT_WHEN_FITS Peaks 100 ms apart fit as reported; the cycle must not move them.
function passed = local_no_shift_when_fits()
    P = csp_event_kernel_positions(1, local_pls(1, [0.3 0.4 0.1 0.1], [-160 -260 -50 0]), local_params(), 310);
    passed = P.contains_top2 && P.top2_shift_cycles == 0 && P.centre_ms == -200;
end

%% LOCAL_SHIFT_DISABLED positioned_alias_fold = false: the far-apart pair stays flagged.
function passed = local_shift_disabled()
    params = csp_params_event_kernel('window_mode', 'positioned', 'positioned_alias_fold', false);
    P = csp_event_kernel_positions(1, local_pls(1, [0.4 0.3 0 0], [-350 50 0 0]), params, 310);
    passed = ~P.contains_top2 && strcmp(P.reason{1}, 'peaks_too_far_apart');
end

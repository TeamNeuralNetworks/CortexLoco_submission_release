%% CSP_TEST_PSTH_PEAK_WIDTH_GATE Regression checks for csp_psth_peak_width_gate's next-best-peak fallback.
%
%   report = csp_test_psth_peak_width_gate()
%
% csp_run_psth_cleanup_v2_compat's peak_width_gate_bins option asks whether
% the ACCEPTED peak (tallest-first, falling back to the next-best local
% maximum that still clears the significance threshold) is wide enough at
% half-max, not just whether the single tallest bin is. These checks pin down
% both edges of that contract: a trace with a tall narrow spike plus a
% shorter, wider, genuinely qualifying bump must stay significant via the
% wide bump; a trace with only the narrow spike must still be excluded.
%
% Author: Charlotte Bichara

function report = csp_test_psth_peak_width_gate()
    checks = {};

    checks{end+1} = local_check('falls back to a wider, shorter qualifying peak instead of excluding the pair', ...
        local_falls_back_to_wide_peak());
    checks{end+1} = local_check('a lone narrow spike with no wider qualifying peak is still excluded', ...
        local_excludes_lone_narrow_spike());
    checks{end+1} = local_check('a pair already non-significant is left untouched', ...
        local_leaves_nonsignificant_alone());

    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_psth_peak_width_gate ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_psth_peak_width_gate:failed', ...
            '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_FALLS_BACK_TO_WIDE_PEAK A tall 1-bin spike plus a shorter, 5-bin-wide bump: the gate should keep the pair via the bump.
function passed = local_falls_back_to_wide_peak()
    [psth, timeMs] = local_synthetic_psth();
    z = zeros(1, numel(timeMs));
    z(6:10) = [1.5 2.2 2.6 2.3 1.6]; % wide bump, peak z=2.6 near t=-30ms
    z(15) = 6.0;                     % tall single-bin spike, z=6 at t=40ms
    psth.psth_null_z = reshape(z, 1, 1, []);
    psth.time_ms = timeMs;
    psth.significant = true;
    psth.null.threshold_z = 2.0; % both the spike and the bump clear this

    gated = csp_psth_peak_width_gate(psth, 20);
    passed = gated.significant && isfinite(gated.accepted_peak_lag_ms) && ...
        abs(gated.accepted_peak_lag_ms - timeMs(8)) <= 10;
end

%% LOCAL_EXCLUDES_LONE_NARROW_SPIKE No wider peak to fall back on: the pair must still be excluded.
function passed = local_excludes_lone_narrow_spike()
    [psth, timeMs] = local_synthetic_psth();
    z = zeros(1, numel(timeMs));
    z(15) = 6.0;
    psth.psth_null_z = reshape(z, 1, 1, []);
    psth.time_ms = timeMs;
    psth.significant = true;
    psth.null.threshold_z = 2.0;

    gated = csp_psth_peak_width_gate(psth, 20);
    passed = ~gated.significant && ~isfinite(gated.accepted_peak_lag_ms);
end

%% LOCAL_LEAVES_NONSIGNIFICANT_ALONE A pair the original decision never called significant stays untouched (no width measured, no error).
function passed = local_leaves_nonsignificant_alone()
    [psth, timeMs] = local_synthetic_psth();
    z = zeros(1, numel(timeMs));
    z(15) = 6.0;
    psth.psth_null_z = reshape(z, 1, 1, []);
    psth.time_ms = timeMs;
    psth.significant = false;
    psth.null.threshold_z = 2.0;

    gated = csp_psth_peak_width_gate(psth, 20);
    passed = ~gated.significant && isnan(gated.peak_width_ms);
end

%% LOCAL_SYNTHETIC_PSTH A minimal 21-bin time axis shared by every check.
function [psth, timeMs] = local_synthetic_psth()
    timeMs = -100:10:100;
    psth = struct();
end

%% LOCAL_CHECK One row of the check report: name and boolean pass/fail.
function check = local_check(name, passed)
    check = struct('check', string(name), 'passed', logical(passed));
end

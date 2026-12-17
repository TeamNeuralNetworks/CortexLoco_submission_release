%% CSP_PARAMS_PSTH_CLEANUP_V2_COMPAT Exact legacy EventLockedPSTH choices.
%
%   p = csp_params_psth_cleanup_v2_compat()
%   p = csp_params_psth_cleanup_v2_compat('n_shuffle', 50)
%
% Temporary compatibility configuration. This remains separate from
% csp_params_psth so the modern PSTH cannot silently change meaning.
%
% Author: Charlotte Bichara

function p = csp_params_psth_cleanup_v2_compat(varargin)
    p = struct();
    p.event_spec = {'R swing', 'R stance', 'L swing', 'L stance'};
    p.window_ms = [-400, 400];
    p.bin_ms = 10;
    p.smooth_bins = 3;
    % Post-hoc half-max-width gate on top of the significance decision (see
    % csp_psth_peak_width_gate.m): a one-bin noise spike and a genuinely
    % sustained modulation of the same height are otherwise equally
    % "significant". Value is in BINS (so it scales with bin_ms), tried
    % tallest-peak-first with a fallback to the next-best qualifying local
    % peak rather than excluding a pair outright just because its single
    % tallest bin happens to be narrow. 0 disables the gate.
    p.peak_width_gate_bins = 2;
    % Folds the SAME width criterion into the null itself (see
    % csp_run_psth_cleanup_v2_compat.m's header and
    % csp_psth_widest_qualifying_peak.m) instead of filtering an
    % amplitude-only decision afterward -- a genuinely joint amplitude+width
    % calibration. Validated against a synthetic null
    % (tests/csp_test_psth_joint_null.m: ~5% false-positive rate, correctly
    % rejects a narrow single-bin artifact, correctly detects a wide bump).
    % When > 0 this IS what decides results.significant (peak_width_gate_bins'
    % own post-hoc-only decision is still recorded separately under
    % results.peak_width_gate_significant, for comparison). 0 falls back to
    % peak_width_gate_bins alone deciding results.significant.
    p.null_width_gate_bins = 2;
    p.n_shuffle = 200;
    p.z_threshold_percentile = 95;
    p.rng_seed = 12345;
    p.seed_method = 'cleanup_v2_fnv1a';
    % cleanup_v2's own cluster_spike_threshold: numSPK_allsteps >= 20, looked up
    % from the frozen reference table rather than re-derived (see
    % csp_legacy_neuron_spike_counts.m for why).
    p.min_spikes = 20;
    p.min_aligned_spike_count = 20;
    p.lag_method = 'median_centered_psth_peak';
    p.null_method = 'independent_aligned_row_circular_shift';
    p.correction = 'max_abs_over_time_per_neuron_event';
    p.compatibility_target = ...
        'cleanup_v2/analysis/kinematic_ephys/Analysis_kinematic_vs_ephys_v5_eventLockPSTH2.m';
    p.psth_mode = 'legacy_cleanup_v2';
    p.legacy_psth = true;

    if mod(numel(varargin), 2) ~= 0
        error('csp_params_psth_cleanup_v2_compat:badOverrides', ...
            'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_psth_cleanup_v2_compat:unknownParam', ...
                'Unknown parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end
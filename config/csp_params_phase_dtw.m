%% CSP_PARAMS_PHASE_DTW Parameters for the DTW-warped step-cycle phase locking.
%
%   p = csp_params_phase_dtw()
%   p = csp_params_phase_dtw('n_shuffle', 200)
%
% Defaults reproduce the manuscript analysis (legacy_code PhaseLock_DTW and
% the cleanup_v2 settings it ran under). The neuron population follows the
% legacy_cleanup_v2 run of the pipeline: the same 20-spike rule, read from the
% frozen reference table, as the PSTH and PLS runs.
%
% Author: Charlotte Bichara

function p = csp_params_phase_dtw(varargin)
    p = struct();

    %% shuffle null
    p.n_shuffle = 2000;         % time-preserving circular shifts of each step's spikes
    p.rng_seed = 12345;         % base seed; one sub-seed per recording x condition x neuron
    p.min_phase_spikes = 10;    % a neuron needs at least this many spikes inside steps

    %% neuron inclusion (same rule as the cleanup_v2 PSTH/PLS runs)
    p.min_spikes = 20;
    p.min_spikes_source = 'legacy_ref_table';   % 'legacy_ref_table' | 'core'

    %% step-timing variability (cycle_duration_cv)
    % A cycle runs from one reference onset to the next within one crossing. Cycles
    % far from the median duration are usually a missed or doubled step rather than
    % a real stride, so they are dropped before the coefficient of variation is taken.
    p.cycle_reference_event = 'R swing';
    p.max_cycle_ratio = 2.0;    % drop cycles longer than this x the median
    p.min_cycle_ratio = 0.5;    % ... or shorter than this x the median
    p.min_cycles = 5;           % fewer usable cycles gives a NaN variability

    %% clock of the step traces relative to the spikes
    % The manuscript compared spikes (time from the trial's TTL) with the mocap
    % time column Var1/200, which is 0-based: frame k sits at (k-1)/200. The
    % Dataset's analysis grid starts a trial's window at k/200 instead, so on the
    % legacy axis the step traces sit one frame later than the manuscript had
    % them relative to the spikes. Shifting the spikes by this many mocap frames
    % restores the manuscript's pairing (checked on the frozen table: spike counts
    % per neuron then agree for every neuron). 0 gives the grid-consistent pairing.
    % The PSTH does NOT use this shift: its manuscript code already used the
    % grid clock for both events and spikes.
    p.spike_shift_frames = 1;

    %% warping reference
    % Mean right-foot X trace of a step, one per task (1 runway, 2 ladder),
    % built by the manuscript pipeline and kept as a frozen input. A path
    % relative to the results root, or absolute.
    %
    % KNOWN DIFFERENCE (accepted for the submission, to revisit if a review asks):
    % this reference was averaged from the original earlier step selection, before
    % the pause and recording-edge steps were re-selected. The locking analysis
    % itself runs on the current step set (the Dataset's step_traces). The two
    % sets are not identical, so the reference is not rebuilt from the current
    % Datasets here. Cause stated by the authors; the reference build inputs
    % (All_step_kinematic_*.mat) have not been located to verify it.
    p.reference_file = 'mean_all_step_per_task_warped.mat';
    p.reference_variable = 'mean_all_step_per_task';
    p.reference_downsample = 2;     % the reference is resampled 1:2 before warping

    %% apply caller overrides on top of the defaults
    p = local_apply_overrides(p, varargin{:});
end

%% LOCAL_APPLY_OVERRIDES Validate and apply name/value overrides in place.
function p = local_apply_overrides(p, varargin)
    if mod(numel(varargin), 2) ~= 0
        error('csp_params_phase_dtw:badOverrides', 'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_phase_dtw:unknownParam', ...
                'Unknown phase_dtw parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end

%% CSP_PARAMS_DATASET Parameters that determine Dataset construction.
%
%   p = csp_params_dataset()
%   p = csp_params_dataset('spike_count_bin_size', 0.02)
%
% ONLY the parameters that change the contents of a Dataset artifact belong
% here. Anything that only affects an analysis belongs in that analysis's
% parameter file, so that changing a PLS setting does not invalidate every
% cached Dataset.
%
% This struct is still hashed into a params_id for provenance, but only the
% canonical default Dataset contract is persisted. Non-default Dataset params
% are for ad-hoc save=false builds only, so the extracted Dataset layer stays
% one file per dataset_id.
%
% Author: Charlotte Bichara

function p = csp_params_dataset(varargin)
    p = struct();

    %% sampling / binning
    p.fs_mocap             = 200;    % mocap sampling rate (Hz)
    p.fs_ephys             = 20000;  % ephys sampling rate (Hz)
    p.spike_count_bin_size = 0.01;   % analysis bin (s) -> sr = 100 Hz

    % Dataset boundary contract. Increment this when the mapping between source
    % segments and analysis rows changes, so an older cached Dataset cannot be
    % mistaken for one obeying the new contract.
    p.segment_boundary_contract = 4;  % left-step events are strictly segment-local

    % Neural-only context retained on each side of every valid behaviour segment.
    % Behaviour channels are NaN in these rows, so figures display a real gap and
    % analyses cannot mistake neural support for observed mocap. One second covers
    % the current PLS filter+lag requirement (640 ms before, 400 ms after) and the
    % PSTH window (500 ms each side), with explicit room for modest parameter
    % changes. Analyses error when a requested window exceeds this support.
    p.ephys_context_pre_s  = 1.0;
    p.ephys_context_post_s = 1.0;

    %% valid-interval segmentation
    p.min_nan_frames       = 10;     % shortest NaN run treated as a gap
    p.min_interval_frames  = 200;    % shortest usable mocap interval

    %% kinematics
    p.kinematic_smoothing_window = 10;   % samples

    %% pause detection
    p.pause_speed_threshold             = 50;
    p.pause_min_duration_seconds        = 0.4;   % matches cleanup_v2's params.psth.pause.min_duration_seconds
    p.pause_exclusion_enabled           = 1;
    p.pause_min_retained_stance_seconds = 0.05;

    %% step detection (defaults; per-trial overrides live in the registry)
    p.step_peak_prominence      = 15;
    p.step_peak_min_distance    = 5;
    p.swing_outlier_multiplier  = 3;

    % Keep the step that starts near the end of a crossing.
    %
    % Swings and stances are built by walking alternating peaks and troughs, and
    % each one needs the NEXT extremum to close it. The final trough (or peak) of a
    % crossing has no successor, so the last stride is detected as an oscillation
    % and then discarded. Measured on m0023_s01_runway, that lost ~22% of visible
    % step cycles, 1-2 per crossing, all at the tail -- i.e. systematically the
    % decelerating strides, not a random sample.
    %
    % true  (default) closes that final swing/stance at the end of the crossing so
    %       its onset is emitted. The canonical saved Dataset always uses this
    %       modern setting.
    % false reproduces the original behaviour exactly. Use it only for an ad-hoc
    %       save=false build; cleanup_v2-compatible analyses instead read the
    %       embedded ds.cleanup_v2_legacy timing payload from the canonical Dataset.
    p.include_edge_steps        = true;

    %% apply caller overrides on top of the defaults
    p = local_apply_overrides(p, varargin{:});
end

%% LOCAL_APPLY_OVERRIDES Validate and apply name/value overrides in place.
function p = local_apply_overrides(p, varargin)
    if mod(numel(varargin), 2) ~= 0
        error('csp_params_dataset:badOverrides', ...
            'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_dataset:unknownParam', ...
                'Unknown dataset parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end

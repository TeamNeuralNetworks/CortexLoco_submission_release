%% CSP_PARAMS_PSTH Parameters for the event-locked PSTH analysis.
%
%   p = csp_params_psth()
%   p = csp_params_psth('window_ms', [-400 600], 'n_shuffle', 200)
%
% Hashed into the results params_id.
%
% Author: Charlotte Bichara

function p = csp_params_psth(varargin)
    p = struct();

    %% which events to lock to
    % Any csp_resolve_behaviour_spec event term. Default: all four step onsets.
    p.event_spec = {'R swing', 'R stance', 'L swing', 'L stance'};

    %% window
    p.window_ms  = [-400, 400];
    p.bin_ms     = 10;
    % 'zero_centered' reproduces the original convention: one bin is centred on
    % zero and the nominal window values are bin centres. 'split_around_zero'
    % treats window_ms as the outer edges, so zero lies between two bins.
    p.bin_alignment = 'zero_centered';

    %% mode
    % Modern PSTH is the scientific default. The temporary legacy mode routes
    % through the cleanup_v2-compatible runner so all non-standard behaviour
    % stays behind one dispatch point.
    p.psth_mode = 'modern';
    p.legacy_psth = false;

    % Optional crop inside each observed behaviour segment before selecting event
    % centres. 0 keeps the current behaviour. Set to 400 to exclude events whose
    % onset falls within 400 ms of a segment edge, matching the cleanup-era crop.
    p.segment_edge_crop_ms = 0;

    % the original published estimator: three-bin Gaussian smoothdata window.
    p.smooth_bins = 3;

    %% null
    % Null construction is explicit because both hypotheses are scientifically
    % valid. Segment shifting preserves gait timing across channels; aligned-trial
    % shifting independently rotates each event-aligned trial.
    p.n_shuffle         = 200;
    p.null_method       = 'segment_circular_shift';
    p.null_alpha        = 0.05;
    p.multiple_comparison = 'max_stat_fwer';
    p.null_min_shift_ms = 500;
    p.rng_seed          = 1;

    %% neuron inclusion
    p.min_spikes = 20;
    % See csp_params_pls.m's min_spikes_source for what 'core' vs
    % 'legacy_ref_table' means. PSTH uses the chosen source for both neuron
    % inclusion and the reported spike_count field in downstream tables/figures.
    p.min_spikes_source = 'core';
    % A neuron/event needs this many occupied trial x time bins inside the aligned
    % PSTH matrix before a latency or significance decision is reported.
    p.min_aligned_spike_count = 20;

    % Report either the maximum absolute null z-score or the original peak of the
    % median-centred smoothed firing-rate profile. Both are stored in the result.
    p.lag_method = 'z_peak';

    %% apply caller overrides on top of the defaults
    p = local_apply_overrides(p, varargin{:});
    p = local_normalize_mode(p);
end

%% LOCAL_APPLY_OVERRIDES Validate and apply name/value overrides in place.
function p = local_apply_overrides(p, varargin)
    if mod(numel(varargin), 2) ~= 0
        error('csp_params_psth:badOverrides', 'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_psth:unknownParam', 'Unknown PSTH parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end

%% LOCAL_NORMALIZE_MODE Keep the boolean legacy flag and the mode token consistent.
function p = local_normalize_mode(p)
    mode = validatestring(p.psth_mode, {'modern', 'legacy_cleanup_v2'});
    if isfield(p, 'legacy_psth') && ~isscalar(p.legacy_psth)
        error('csp_params_psth:badLegacyFlag', ...
            'legacy_psth must be a scalar logical or numeric flag.');
    end
    legacyFlag = logical(p.legacy_psth);
    if legacyFlag && ~strcmp(mode, 'legacy_cleanup_v2')
        if strcmp(p.psth_mode, 'modern')
            mode = 'legacy_cleanup_v2';
        else
            error('csp_params_psth:conflictingLegacyMode', ...
                'legacy_psth=true conflicts with psth_mode=''%s''.', p.psth_mode);
        end
    end
    p.psth_mode = mode;
    p.legacy_psth = strcmp(mode, 'legacy_cleanup_v2');
end

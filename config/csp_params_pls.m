%% CSP_PARAMS_PLS Parameters for the PLS lag analysis.
%
%   p = csp_params_pls()
%   p = csp_params_pls('n_shuffle', 200)               % publication-grade null
%   p = csp_params_pls('behaviour_spec', {'left_foot_x_norm','right_foot_x_norm'})
%
% Hashed into the results params_id, so any change here writes to a new
% results directory rather than silently reusing a stale one.
%
% Author: Antoine Valera

function p = csp_params_pls(varargin)
    p = struct();

    %% what to predict
    % Default: the four step events. Any csp_resolve_behaviour_spec term works,
    % e.g. {'left_foot_x_norm','right_foot_x_norm'} for continuous kinematics.
    p.behaviour_spec = {'R swing', 'R stance', 'L swing', 'L stance'};

    %% smoothing
    % The SAME causal kernel is applied to spikes and to behaviour, so neither side
    % is filtered more than the other and no directional bias enters the lag
    % estimates. Taus are in samples of the analysis time base (100 Hz -> 10 ms).
    p.tau_rise      = 1;
    p.tau_decay     = 5;
    p.kernel_length = 25;
    p.smooth_behaviour = true;

    %% lag grid
    % Negative lag = neural activity LEADS the behaviour (preparatory/motor).
    % Positive lag = neural activity FOLLOWS it (sensory/reafferent).
    p.lag_range_ms = [-400, 400];
    p.lag_step_ms  = 20;

    % Optional crop inside each observed behaviour segment, in ms.
    % 0 keeps the full segment (current default). Set to 400 to reproduce the
    % cleanup-era interior crop before fitting.
    p.segment_edge_crop_ms = 0;

    %% cross-validation
    % Default fixed blocks are exactly one median detected step long. 'step'
    % instead keeps each complete detected step as a variable-duration unit.
    p.n_folds = 5;
    p.cv_unit = 'median_step';
    p.cv_block_size = 200;

    % POSITIVE tunes 0..n; zero is the intercept-only model.
    % NEGATIVE fixes it at abs(n) with no tuning.
    %
    % It has to be adaptive because the three population designs differ in width by
    % two orders of magnitude: zero-lag is one column per neuron, all-lag is
    % n_neurons x n_lags. A single fixed count leaves the wide design unstable
    % across folds, so all-lag could score below optimal-lag even though its
    % predictor space contains optimal-lag's -- a statement about the fit, not the
    % data.
    %
    % Tuning is cheap: PLS components are nested, so one fit per inner split yields
    % every smaller model. Raising this costs almost nothing.
    p.n_components = 12;

    % 'argmax' takes the best mean inner-CV score. 'one_se' takes the smallest count
    % within one standard error of it; with only a handful of grouped folds
    % the standard error is large and one_se can collapse to zero components
    % regardless of the data, so it is not the default.
    p.component_rule = 'argmax';

    % Choose each neuron's lag for the optimal-lag model inside the training rows of
    % each fold, rather than once from the whole recording.
    %
    % true (default) is the honest version. It also restores the nesting a reader
    % expects: the all-lag design contains every optimal-lag design, so optimal-lag
    % should never beat all-lag except through overfitting. If it does, the lags
    % were selected on the test data.
    %
    % false reproduces the leaky behaviour, which is useful only for showing how
    % large the bias is.
    p.select_lag_within_fold = true;

    %% null
    % 0 disables the surrogate null entirely, which is the fast path: the lag
    % scan and population fits still run, but no p-values are produced. Raise to
    % 200-1000 for anything published; the p-value resolution is 1/(n_shuffle+1).
    p.n_shuffle          = 200;
    p.null_method        = 'segment_circular_shift';
    p.null_alpha         = 0.05;
    p.multiple_comparison = 'max_stat_fwer';
    % Requested minimum circular displacement. Short segments use their largest
    % possible displacement instead of borrowing samples from another segment.
    p.null_min_shift_ms  = 650;
    p.rng_seed           = 1;

    %% neuron inclusion
    p.min_spikes = 20;
    % 'core' counts spikes over the whole observed-behaviour window (ds.spike_counts).
    % 'legacy_ref_table' instead looks up numSPK_allsteps from the frozen cleanup_v2
    % reference table (bridge/data/Ref_table_260909.mat) -- spikes within step
    % windows only, matching cleanup_v2's own neuron-inclusion rule. Not derived
    % programmatically here: the modern step-boundary detector reproduces cleanup_v2's
    % step COUNT exactly but not every step's exact frame boundaries, so a from-scratch
    % reproduction gets ~70% of neurons exactly right rather than all of them. See
    % csp_legacy_neuron_spike_counts.m.
    p.min_spikes_source = 'core';

    %% apply caller overrides on top of the defaults
    p = local_apply_overrides(p, varargin{:});
end

%% LOCAL_APPLY_OVERRIDES Validate and apply name/value overrides in place.
function p = local_apply_overrides(p, varargin)
    if mod(numel(varargin), 2) ~= 0
        error('csp_params_pls:badOverrides', 'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_pls:unknownParam', 'Unknown PLS parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end

%% CSP_PARAMS_EVENT_KERNEL Parameters for the event-kernel encoding model.
%
%   p = csp_params_event_kernel()
%   p = csp_params_event_kernel('n_shuffle', 0)          % fast descriptive run
%   p = csp_params_event_kernel('kernel_step_ms', 10)    % finer kernels
%
% The model this parameterises is the reverse of the PLS: instead of asking a
% neuron to predict a behaviour channel, it asks the four step channels
% TOGETHER to predict the neuron, giving each channel its own finite-impulse
% response kernel over kernel_range_ms (+/-150 ms by default -- see below, this
% is deliberately narrower than the PLS's +/-400 ms lag grid; it must not
% exceed one gait cycle). Because all four compete inside one fit, the shared
% gait rhythm is accounted for once and does not have to be removed from the
% regressor beforehand.
%
% Hashed into the results params_id, so any change here writes to a new results
% directory rather than silently reusing a stale one.
%
% Author: Antoine Valera

function p = csp_params_event_kernel(varargin)
    p = struct();

    %% what predicts the neuron
    % The four step onsets, as raw impulse trains. Unlike the PLS this side is
    % NOT smoothed: the fitted kernel is what the smoothing kernel would
    % otherwise impose, so pre-filtering it would only blur the estimate.
    p.behaviour_spec = {'R swing', 'R stance', 'L swing', 'L stance'};

    %% neural response smoothing
    % Same causal kernel as the PLS uses on its predictors, so held-out R2 here
    % and held-out EV there are computed on comparably filtered neural data.
    % The consequence to remember when reading a kernel: its peak carries the
    % smoothing kernel's own ~12 ms delay on top of the neuron's true latency.
    p.tau_rise      = 1;
    p.tau_decay     = 5;
    p.kernel_length = 25;

    %% kernel support
    % One tap every kernel_step_ms across kernel_range_ms. NEGATIVE tap = the
    % neuron fires BEFORE the event (preparatory / motor); POSITIVE = after it
    % (sensory / reafferent). Same sign convention as the PLS lag grid.
    %
    % THE RANGE MUST NOT EXCEED ONE STEP CYCLE, and that is a hard identifiability
    % constraint rather than a tuning preference. A channel's events recur every
    % cycle, so k_b(tau) and k_b(tau + one cycle) align to the same onsets and the
    % data cannot tell them apart. Fit a window wider than a cycle and the kernel
    % comes back ringing at the cycle period, with a "peak latency" that is one
    % arbitrary member of an alias family. The runway cycle runs about 300 ms, so
    % +/-150 ms is one cycle wide; csp_event_kernel_design measures the real period
    % and warns when this range overruns it.
    %
    % What the choice DOES compromise. Aliasing confuses a channel with ITSELF one
    % cycle away, never one channel with another -- but only while the window
    % contains every competing channel's response. Responses here sit well before
    % the events (the onset PLS puts preferred lags near -200 ms), so a window
    % centred on the event can exclude the peak of the channel that should explain
    % a neuron, and the fit then hands that firing to whichever other channel has
    % an event at an in-window lag. The partition then depends on the window, not
    % just the latency reading -- which is what window_mode = 'positioned' fixes.
    %
    % THIS IS A REQUEST, NOT THE SPAN THAT GETS FITTED. csp_run_event_kernel
    % measures each recording's own step period and caps the span strictly below
    % it via csp_event_kernel_span, so a recording whose cycle is shorter than
    % this range is fitted at a narrower window rather than an aliased one. The
    % cap only ever narrows: see csp_event_kernel_span.m for why a long cycle is
    % NOT allowed to widen it. results.kernel_span_ms records what was actually
    % used, which may differ between recordings.
    p.kernel_range_ms = [-150, 150];
    p.kernel_step_ms  = 10;

    %% window placement
    % 'fixed' uses kernel_range_ms as given for every neuron. 'positioned' keeps
    % its SPAN -- the quantity aliasing constrains -- but places each neuron's
    % window from that neuron's own onset PLS lag scan, so that the peaks of its
    % two highest-EV channels both lie at least positioned_margin_ms inside the
    % window's edges (csp_event_kernel_positions). Centres snap to
    % positioned_grid_ms so neurons sharing a centre share one fit; a finer grid
    % places windows more exactly at the cost of more fits.
    p.window_mode          = 'fixed';
    p.positioned_margin_ms = 50;
    p.positioned_grid_ms   = 50;
    % When a neuron's two leading peaks are too far apart to share a window, let
    % the runner-up's peak move by whole step cycles toward the leading one: a lag
    % and the same lag one cycle away are equally valid readings of a periodic
    % response. Neurons that already fit are never moved (csp_event_kernel_positions).
    p.positioned_alias_fold = true;

    % Which analysis's channel peaks place a positioned window. 'pls' (default)
    % uses the onset PLS lag scan (best_ev/best_lag_ms per channel) -- how
    % 'positioned' has always worked. 'psth' instead uses the onset PSTH's own
    % peak-z lag per event (peak_abs_z/peak_lag_ms): a genuinely independent
    % estimate of where the response sits, useful when it is trusted over the
    % PLS lag scan for a given recording. Only read when window_mode is
    % 'positioned'; csp_run_event_kernel then expects 'positioning_pls' or
    % 'positioning_psth' passed in, matching this choice.
    p.window_source = 'pls';

    %% regularization
    % The penalty is a second-difference (smoothness) term plus a ridge, each
    % normalised to unit mean diagonal before they are mixed. Smoothness alone has
    % a null space -- a constant and a linear ramp per channel are unpenalised, and
    % constants across the four channels are mutually collinear -- so the ridge is
    % what makes the fit identifiable, not a stylistic addition. It also damps the
    % near-degenerate directions that collinear channels leave behind, which is why
    % it is worth half the curvature term rather than a token few percent.
    p.smoothness_penalty = 1;
    p.ridge_ratio        = 0.5;

    % One lambda is chosen per neuron inside each outer training fold and then
    % reused for that neuron's drop-one refits. Reusing it is deliberate: a
    % drop-one model allowed to retune could score higher purely by finding a
    % better regularisation, which would show up as negative unique variance.
    p.lambda_grid = logspace(-3, 3, 13);

    %% cross-validation
    % Outer folds are grouped by source trial, exactly as in the PLS, so no
    % trial contributes to both training and test data. Inner folds regroup the
    % training trials to choose lambda.
    p.n_folds       = 5;
    p.n_inner_folds = 4;

    %% null
    % Each surrogate rotates all four event channels together inside every
    % behaviour segment, preserving the gait's own structure and destroying only
    % its alignment to the neurons. 0 disables the null entirely.
    p.n_shuffle         = 200;
    p.null_method       = 'segment_circular_shift';
    p.null_alpha        = 0.05;
    p.multiple_comparison = 'max_stat_fwer';
    p.null_min_shift_ms = 650;
    p.rng_seed          = 1;

    %% neuron inclusion
    p.min_spikes = 20;
    % See csp_params_pls.m's min_spikes_source for what 'core' vs
    % 'legacy_ref_table' mean and why the latter is a table lookup rather than
    % a from-scratch reproduction of cleanup_v2's step windows.
    p.min_spikes_source = 'core';

    %% apply caller overrides on top of the defaults
    p = local_apply_overrides(p, varargin{:});
end

%% LOCAL_APPLY_OVERRIDES Validate and apply name/value overrides in place.
function p = local_apply_overrides(p, varargin)
    if mod(numel(varargin), 2) ~= 0
        error('csp_params_event_kernel:badOverrides', ...
            'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_event_kernel:unknownParam', ...
                'Unknown event-kernel parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end

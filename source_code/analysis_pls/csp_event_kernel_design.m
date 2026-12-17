%% CSP_EVENT_KERNEL_DESIGN Lagged step-event predictors and the neural response they predict.
%
%   design = csp_event_kernel_design(ds, csp_params_event_kernel())
%   design = csp_event_kernel_design(ds, params, clusterIds)   % only these neurons
%
% Builds the design for the encoding direction: every behaviour_spec channel
% (the four step onsets by default), each replicated at every tap of the kernel
% grid, predicting one neuron's smoothed rate. This is the mirror image of csp_pls_design, which builds neurons as
% predictors of behaviour.
%
% OUTPUT
%   .Z             T x (B*L) lagged predictors, channel-major: the columns
%                  of channel b are (b-1)*L + (1:L). NaN where a tap would leave
%                  the behaviour segment or land on a missing sample.
%   .R             T x N smoothed neural rates, the response
%   .events        T x B predictor channels, unsmoothed: onset impulse trains
%                  as-is, continuous channels z-scored (see below)
%   .channel_is_event  1 x B, true for an onset impulse channel
%   .channel_offset    1 x B mean removed from each continuous channel (0 for events)
%   .channel_scale     1 x B SD each continuous channel was divided by (1 for events)
%   .taps_samples  1 x L tap grid, NEGATIVE = neuron leads the event
%   .taps_ms       the same grid in ms
%   .block_of      1 x (B*L) which behaviour channel owns each column
%   .analysis_rows rows with complete behaviour AND neural support
%   plus cluster_ids, spike_counts, behaviours, kernel, sr, segment ids, trial_id
%
% WHY THE PREDICTORS ARE NOT SMOOTHED
% The PLS smooths both sides so neither is filtered more than the other. Here
% there is no symmetry to preserve: the FIR kernel is free to take any shape, so
% whatever the smoothing kernel would have imposed on the event train the fit
% recovers by itself. Convolving the predictors first would only blur the
% estimate and make the kernel harder to read.
%
% CONTINUOUS BEHAVIOUR_SPEC (E.G. KINEMATICS)
% Nothing below requires the predictors to be sparse impulses -- behaviour_spec
% can just as well resolve to continuous channels (joint angles), and the
% design is built the same way either way, with three differences:
%
%   * Every continuous channel is z-scored over its in-segment samples. All
%     channels share one penalty (csp_event_kernel_fit), which is only fair when
%     they share a scale: 0/1 onset trains do by construction, but joint angles
%     differ several-fold in SD within one recording, and the penalty would
%     shrink a low-variance joint (typically the hip) harder than a
%     high-variance one and bias the unique-variance partition against it.
%     A continuous channel's kernel is therefore in rate per SD of that
%     channel. Onset channels are left untouched, so the onset model is
%     unchanged.
%   * Tap-to-tap collinearity is higher than for a sparse onset train (a
%     slowly-varying signal looks similar to its own neighbours 10 ms either
%     side); the smoothness + ridge penalty is what keeps that solvable.
%   * A continuous channel can have missing samples inside a segment. Unlike an
%     absent event, a missing angle cannot honestly be read as zero, so every row
%     whose kernel window touches one is dropped, as csp_pls_design drops rows
%     with a nonfinite target.
%
% The cycle-period identifiability guard is measured from the dataset's own
% step onsets regardless of behaviour_spec, so it stays meaningful even when
% the fitted channels are continuous.
%
% ROW SUPPORT
% A row is kept when its entire kernel window lies inside the same observed
% behaviour segment (so no tap is silently zero because the event record ended),
% every tap of it has a finite predictor value, AND its neural causal-filter
% history lies inside the same ephys segment. The
% first condition costs the outer +/-400 ms of every segment; that is the price
% of never inventing an absent event.
%
% Author: Antoine Valera

function design = csp_event_kernel_design(ds, params, clusterSubset)
    arguments
        ds struct
        params struct
        % Optional: model only these cluster ids (still subject to min_spikes).
        % A positioned fit groups neurons by window, one design per group.
        clusterSubset double = []
    end

    %% neural response: the same causal smoothing the PLS applies to its predictors
    kernel = csp_causal_kernel(params.tau_rise, params.tau_decay, ...
        params.kernel_length, 'sum');

    if strcmp(params.min_spikes_source, 'legacy_ref_table')
        spikeCounts = csp_legacy_neuron_spike_counts(ds);
    else
        spikeCounts = ds.spike_counts;
    end
    keep = spikeCounts >= params.min_spikes;
    if ~isempty(clusterSubset)
        keep = keep & reshape(ismember(ds.cluster_ids, clusterSubset), size(keep));
    end
    if ~any(keep)
        error('csp_event_kernel_design:noNeurons', ...
            'No cluster in %s reaches min_spikes = %d (max is %d).', ...
            ds.dataset_id, params.min_spikes, max(spikeCounts, [], 'omitnan'));
    end
    spikeRate = csp_spike_rate_matrix(ds.spiketimes(keep), numel(ds.time), ds.sr, 1);
    R = csp_segment_filter(spikeRate, kernel, ds.ephys_segment_id);

    %% predictors: one column per behaviour channel
    [events, behaviours, specInfo] = csp_resolve_behaviour_spec(ds.signal_names, ds.signal_matrix, ...
        ds.event_names, ds.event_matrix, params.behaviour_spec, ds.sr);
    B = size(events, 2);
    if B < 2
        error('csp_event_kernel_design:tooFewChannels', ...
            ['The kernel model exists to arbitrate BETWEEN channels; the spec ' ...
             'resolved to %d.'], B);
    end

    %% put continuous channels on the common scale the shared penalty assumes
    % Onset impulse trains stay raw 0/1; see CONTINUOUS BEHAVIOUR_SPEC above.
    channelIsEvent = reshape(strcmp(specInfo.metrics, 'event'), 1, []);
    [events, channelOffset, channelScale] = local_standardise_continuous( ...
        events, channelIsEvent, ds.segment_id, behaviours, ds.dataset_id);

    %% tap grid, in samples of the analysis time base
    stepSamples = max(1, round(params.kernel_step_ms * ds.sr / 1000));
    minSamples = round(params.kernel_range_ms(1) * ds.sr / 1000);
    maxSamples = round(params.kernel_range_ms(2) * ds.sr / 1000);
    taps = minSamples:stepSamples:maxSamples;
    L = numel(taps);
    maxTap = max(abs(taps));

    %% check the window against the period it has to stay inside
    % Measured from the dataset's own step onsets (ds.event_matrix), not from
    % whatever behaviour_spec resolved to for the predictors: the step cycle is
    % a property of the gait, not of which channels are being fit. A continuous
    % behaviour_spec (e.g. kinematics joint angles) is nonzero almost
    % everywhere, so measuring the period from it directly would degenerate;
    % the four onset channels are always present on ds regardless of spec.
    cyclePeriodMs = local_cycle_period(ds.event_matrix, ds.segment_id, ds.sr);
    spanMs = (max(taps) - min(taps)) / ds.sr * 1000;
    if isfinite(cyclePeriodMs) && spanMs > cyclePeriodMs
        warning('csp_event_kernel_design:aliasedKernel', ...
            ['The kernel spans %.0f ms but the step cycle is %.0f ms, so k(tau) ' ...
             'and k(tau +/- %.0f ms) align to the same onsets and cannot be told ' ...
             'apart. Kernel latencies will be one member of an alias family; the ' ...
             'variance partition is unaffected. Narrow kernel_range_ms to fix.'], ...
            spanMs, cyclePeriodMs, cyclePeriodMs);
    end

    %% replicate every channel at every tap
    T = numel(ds.time);
    Z = csp_event_kernel_predictors(events, taps, ds.segment_id);
    blockOf = repelem(1:B, L);

    %% rows where both sides are fully supported
    % The behaviour interior condition keeps every tap inside the segment; the
    % finite-predictor condition then drops the rows whose window touches a
    % missing continuous sample (never a row for onset impulse trains, which
    % have no missing samples inside a segment).
    behaviourInterior = csp_segment_interior_mask(ds.segment_id, maxTap);
    neuralSupport = csp_predictor_support_mask( ...
        ds.segment_id, ds.ephys_segment_id, 0, numel(kernel));
    finiteResponse = all(isfinite(R), 2);
    finitePredictors = all(isfinite(Z), 2);
    analysisRows = find(behaviourInterior & neuralSupport & finiteResponse & finitePredictors);

    if isempty(analysisRows)
        error('csp_event_kernel_design:noSupportedRows', ...
            ['No row keeps a full +/-%d ms kernel window inside its behaviour ' ...
             'segment and a complete neural filter history. Shorten ' ...
             'kernel_range_ms or rebuild the Dataset with longer segments.'], ...
            round(maxTap / ds.sr * 1000));
    end
    if any(~isfinite(Z(analysisRows, :)), 'all')
        error('csp_event_kernel_design:nonfinitePredictor', ...
            'A supported row still carries a nonfinite predictor; this is a bug.');
    end

    %% assemble the design struct
    design = struct();
    design.Z             = Z;
    design.R             = R;
    design.events        = events;
    design.taps_samples  = taps;
    design.taps_ms       = taps / ds.sr * 1000;
    design.block_of      = blockOf;
    design.behaviours    = behaviours;
    design.channel_is_event = channelIsEvent;
    design.channel_offset = channelOffset;
    design.channel_scale = channelScale;
    design.cluster_ids   = ds.cluster_ids(keep);
    design.spike_counts  = spikeCounts(keep);
    design.kernel        = kernel;
    design.sr            = ds.sr;
    design.n_timepoints  = T;
    design.segment_id    = ds.segment_id;
    design.ephys_segment_id = ds.ephys_segment_id;
    design.trial_id      = ds.trial_id;
    design.analysis_rows = analysisRows;
    design.n_analysis_timepoints = numel(analysisRows);
    design.max_tap_samples = maxTap;
    design.n_behaviour_rows = nnz(ds.segment_id > 0);
    % Interior rows lost only to a missing continuous sample, for auditing.
    design.n_nonfinite_predictor_rows = nnz(behaviourInterior & ~finitePredictors);
    design.cycle_period_ms = cyclePeriodMs;
    design.kernel_span_ms = spanMs;
end

%% LOCAL_CYCLE_PERIOD Median interval between successive onsets of the same channel.
%
% This is the period the kernel window has to fit inside to stay identifiable, so
% it is measured from the events themselves rather than assumed. Intervals that
% straddle a segment boundary are excluded: the gap between the last step of one
% crossing and the first of the next is a pause, not a cycle.
function periodMs = local_cycle_period(events, segmentId, sr)
    intervals = [];
    for b = 1:size(events, 2)
        onsets = find(events(:, b) > 0);
        if numel(onsets) < 2; continue; end
        gaps = diff(onsets);
        sameSegment = segmentId(onsets(1:end-1)) == segmentId(onsets(2:end)) & ...
            segmentId(onsets(1:end-1)) > 0;
        intervals = [intervals; gaps(sameSegment)]; %#ok<AGROW>
    end

    if isempty(intervals)
        periodMs = NaN;
    else
        periodMs = median(intervals) / sr * 1000;
    end
end

%% LOCAL_STANDARDISE_CONTINUOUS Z-score every continuous channel over its in-segment samples.
%
% Event channels pass through untouched (offset 0, scale 1). The mean and SD are
% taken over every finite in-segment sample of the channel, so they describe
% the behaviour the model sees and ignore anything outside the segments. A
% channel with no spread cannot be scaled -- nor fitted -- so it is an error
% rather than a silent division by zero.
function [events, offset, scale] = local_standardise_continuous(events, isEvent, segmentId, labels, datasetId)
    B = size(events, 2);
    offset = zeros(1, B);
    scale = ones(1, B);
    inSegment = segmentId(:) > 0;

    for b = find(~isEvent)
        %% statistics over the observed, in-segment samples only
        values = events(inSegment & isfinite(events(:, b)), b);
        sd = std(values);
        if isempty(values) || ~isfinite(sd) || sd <= 0
            error('csp_event_kernel_design:flatChannel', ...
                'Continuous channel ''%s'' has no finite in-segment spread in %s.', ...
                labels{b}, datasetId);
        end

        %% rescale; NaN samples stay NaN so the row-support mask can drop them
        offset(b) = mean(values);
        scale(b) = sd;
        events(:, b) = (events(:, b) - offset(b)) / scale(b);
    end
end

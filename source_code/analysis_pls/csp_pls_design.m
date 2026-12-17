%% CSP_PLS_DESIGN Build the predictor and target matrices for the PLS analysis.
%
%   design = csp_pls_design(ds, csp_params_pls())
%
% OUTPUT
%   .X            T x N smoothed neural rate predictors
%   .Y            T x B smoothed behaviour targets
%   .cluster_ids  N x 1, the neurons kept
%   .behaviours   1 x B labels
%   .lags_samples 1 x L lag grid, negative = neural leads behaviour
%   .lags_ms      1 x L the same grid in ms
%   .kernel       the causal kernel used on BOTH sides
%   .sr, .n_timepoints
%
% Both sides are smoothed with the same causal kernel; see csp_causal_kernel
% for why that symmetry matters for lag estimation. Neural filtering uses the
% ephys-only context around each observed behaviour segment. Behaviour filtering
% resets at the observed boundary. analysis_rows contains observed behaviour
% rows whose complete neural kernel-plus-lag support is available.
%
% Author: Antoine Valera

function design = csp_pls_design(ds, params)
    arguments
        ds struct
        params struct
    end

    kernel = csp_causal_kernel(params.tau_rise, params.tau_decay, params.kernel_length, 'sum');

    %% neural predictors
    if strcmp(params.min_spikes_source, 'legacy_ref_table')
        spikeCounts = csp_legacy_neuron_spike_counts(ds);
    else
        spikeCounts = ds.spike_counts;
    end
    keep = spikeCounts >= params.min_spikes;
    nTotalClusters = numel(ds.cluster_ids);
    nExcludedMinSpikes = nnz(~keep);
    if ~any(keep)
        error('csp_pls_design:noNeurons', ...
            'No cluster in %s reaches min_spikes = %d (max is %d).', ...
            ds.dataset_id, params.min_spikes, max(spikeCounts, [], 'omitnan'));
    end
    spikeRate = csp_spike_rate_matrix(ds.spiketimes(keep), numel(ds.time), ds.sr, 1);
    X = csp_segment_filter(spikeRate, kernel, ds.ephys_segment_id);

    %% behaviour targets
    [Y, labels] = csp_resolve_behaviour_spec(ds.signal_names, ds.signal_matrix, ...
        ds.event_names, ds.event_matrix, params.behaviour_spec, ds.sr);
    YRaw = Y;

    if params.smooth_behaviour
        Y = csp_segment_filter(Y, kernel, ds.segment_id);
    end

    %% lag grid, and the rows with complete segment/lag/kernel support
    stepSamples = max(1, round(params.lag_step_ms * ds.sr / 1000));
    minSamples = round(params.lag_range_ms(1) * ds.sr / 1000);
    maxSamples = round(params.lag_range_ms(2) * ds.sr / 1000);
    lagsSamples = minSamples:stepSamples:maxSamples;
    cropSamples = local_crop_samples(params, ds.sr);
    targetInterior = csp_segment_interior_mask(ds.segment_id, cropSamples);
    predictorSupport = csp_predictor_support_mask( ...
        ds.segment_id, ds.ephys_segment_id, lagsSamples, numel(kernel));
    finiteTargets = all(isfinite(Y), 2);
    analysisRows = find(predictorSupport & targetInterior & finiteTargets);
    [stepId, stepIntervals] = local_step_units(ds);
    if strcmp(params.cv_unit, 'step')
        analysisRows = analysisRows(stepId(analysisRows) > 0);
    end

    unsupportedBehaviour = targetInterior & ~predictorSupport;
    if any(unsupportedBehaviour)
        error('csp_pls_design:insufficientEphysContext', ...
            ['%d observed behaviour rows lack the requested neural filter/lag ' ...
             'support. Rebuild the Dataset with larger ephys context.'], ...
            nnz(unsupportedBehaviour));
    end

    if isempty(analysisRows)
        error('csp_pls_design:noSupportedRows', ...
            'No rows retain complete segment, lag and kernel support.');
    end

    %% assemble the design struct
    design = struct();
    design.X            = X;
    design.Y            = Y;
    design.Y_raw        = YRaw;
    design.cluster_ids  = ds.cluster_ids(keep);
    design.spike_counts = spikeCounts(keep);
    design.n_total_clusters = nTotalClusters;
    design.n_excluded_min_spikes = nExcludedMinSpikes;
    design.behaviours   = labels;
    design.lags_samples = lagsSamples;
    design.lags_ms      = lagsSamples / ds.sr * 1000;
    design.kernel       = kernel;
    design.sr           = ds.sr;
    design.n_timepoints = numel(ds.time);
    design.segment_id   = ds.segment_id;
    design.ephys_segment_id = ds.ephys_segment_id;
    design.trial_id     = ds.trial_id;
    design.step_id       = stepId;
    design.step_intervals_samples = stepIntervals;
    design.analysis_rows = analysisRows;
    design.n_analysis_timepoints = numel(analysisRows);
    design.n_nonfinite_target_rows = nnz(ds.segment_id > 0 & ~finiteTargets);
    design.segment_edge_crop_samples = cropSamples;
    design.n_requested_target_rows = nnz(targetInterior);
    design.n_cropped_target_rows = nnz(ds.segment_id > 0 & ~targetInterior);
end

%% LOCAL_CROP_SAMPLES Validate and convert segment_edge_crop_ms to samples.
function cropSamples = local_crop_samples(params, sr)
    cropMs = 0;
    if isfield(params, 'segment_edge_crop_ms')
        cropMs = params.segment_edge_crop_ms;
    end
    if ~isscalar(cropMs) || ~isfinite(cropMs) || cropMs < 0
        error('csp_pls_design:badSegmentEdgeCrop', ...
            'segment_edge_crop_ms must be a finite non-negative scalar, got %s.', ...
            mat2str(cropMs));
    end
    cropSamples = round(cropMs * sr / 1000);
end

%% LOCAL_STEP_UNITS Same-limb swing onsets delimit complete detected steps.
function [stepId, intervals] = local_step_units(ds)
    names = lower(string(ds.event_names));
    priority = [find(contains(names, "r swing")), ...
        find(contains(names, "l swing")), find(contains(names, "swing")), ...
        find(contains(names, "stance"))];
    priority = unique(priority, 'stable');
    stepId = zeros(size(ds.segment_id));
    intervals = zeros(0, 1);
    nextStep = 0;
    segments = unique(ds.segment_id(ds.segment_id > 0), 'stable');
    for s = segments(:)'
        anchors = [];
        for c = priority(:)'
            candidate = find(ds.segment_id == s & ds.event_matrix(:, c) > 0);
            if numel(candidate) >= 2
                anchors = candidate;
                break
            end
        end
        for k = 1:numel(anchors)-1
            nextStep = nextStep + 1;
            stepId(anchors(k):anchors(k+1)-1) = nextStep;
            intervals(end+1, 1) = anchors(k+1) - anchors(k); %#ok<AGROW>
        end
    end
    intervals = intervals(isfinite(intervals) & intervals > 0);
end

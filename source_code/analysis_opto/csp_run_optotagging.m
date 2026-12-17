%% CSP_RUN_OPTOTAGGING Which units are directly light-activated, from the laser-evoked PSTH.
%
%   [results, table] = csp_run_optotagging('m0023_s01')
%   [results, table] = csp_run_optotagging('m0023_s01', 'save', false)
%
% Port of legacy_code/functions/check_optotagging.m. For every curated good
% unit it builds a 0.1 ms PSTH around the laser onsets, smooths it, and asks
% three things: does the unit respond (response window above baseline + 2 SD),
% how quickly and how consistently does it fire its first spike (2-10 ms after
% the onset), and on what share of the trials does it do so. A unit is tagged
% (optotagged) when it responds, with a mean first-spike latency under 7 ms, a
% latency SD under 3 ms and a spike on more than 20 % of the trials. A responsive
% unit that fails that test is "indirect". A unit that dips below baseline - 1 SD
% without responding is flagged inhibited.
%
% Units are the curated good ones (cgs == 2) of the recording's sorted spikes;
% the laser onsets come from csp_read_opto_events. No Dataset is involved: the
% laser trains live on the recording's own ephys clock, before any trial
% segmentation.
%
% NOT PORTED. check_optotagging also ran a latency-of-inhibition loop whose
% result was assigned to a local variable that the function never returned
% (and which would have errored on a unit whose smoothed trace never crosses
% its threshold). Nothing consumed it, so it is left out. The per-trial smoothed
% responses (tableOpto.all_responses) are not stored either: they are large and
% only the figure code uses them; the mean PSTH and the per-trial latencies and
% rate ratios are kept.
%
% Author: Charlotte Bichara

function [results, longTable] = csp_run_optotagging(recordingId, varargin)
    arguments
        recordingId (1,:) char
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('params', [], 'save', true), ...
        'csp_run_optotagging', varargin);
    if isempty(opts.params); opts.params = csp_params_optotagging(); end
    params = opts.params;

    %% read the laser onsets and the curated good units
    ev = csp_read_opto_events(recordingId);
    ks = csp_read_sorted_spikes(ev.recording_id, params.cluster_quality);
    clusters = ks.cluster_ids;
    nClusters = numel(clusters);

    %% smoothing kernel: Gaussian over smooth_ms, normalised to unit sum
    kernel = gausswin(round(params.smooth_ms * 6), params.smooth_alpha);
    kernel = kernel ./ sum(kernel);

    %% laser-evoked PSTH, latency and rate ratio for every unit
    latency = nan(nClusters, 1);
    latencySd = nan(nClusters, 1);
    reliability = nan(nClusters, 1);
    rateRatio = nan(nClusters, 1);
    meanBaseline = nan(nClusters, 1);
    sdBaseline = nan(nClusters, 1);
    meanResponse = nan(nClusters, 1);
    trialLatency = cell(nClusters, 1);
    trialRateRatio = cell(nClusters, 1);
    psth = [];
    bins = [];
    for i = 1:nClusters
        spikeTimes = ks.spike_times(ks.spike_clusters == clusters(i));

        % binned spike counts per laser pulse (cortex-lab spikes toolbox)
        [~, bins, ~, ~, ~, binned] = psthAndBA(spikeTimes, ev.stim_onsets_s, ...
            params.window_s, params.bin_s);

        % Gaussian smoothing along time, in Hz
        smoothed = conv2(kernel, 1, binned', 'same')' ./ 0.001;
        psth(i, :) = mean(smoothed); %#ok<AGROW>

        %% first-spike latency on each pulse, within the first-spike window
        inWindow = find(bins > params.first_spike_window_s(1) & ...
            bins <= params.first_spike_window_s(2));
        nPulses = size(binned, 1);
        latencies = nan(1, nPulses);
        for j = 1:nPulses
            firstSpike = find(binned(j, inWindow) == 1, 1);
            if ~isempty(firstSpike)
                latencies(j) = bins(inWindow(firstSpike));
            end
        end
        trialLatency{i} = latencies;
        latency(i) = mean(latencies, 'omitnan');
        latencySd(i) = std(latencies, 'omitnan');

        %% response rate over baseline rate, per pulse and on the mean PSTH
        afterArtifact = bins > params.artifact_s;
        beforeArtifact = bins < -params.artifact_s;
        ratios = nan(1, nPulses);
        for j = 1:nPulses
            ratios(j) = max(smoothed(j, afterArtifact)) / mean(smoothed(j, beforeArtifact));
        end
        trialRateRatio{i} = ratios;
        rateRatio(i) = max(psth(i, afterArtifact)) / mean(psth(i, beforeArtifact));

        %% share of pulses that evoked a spike in the first-spike window
        reliability(i) = nnz(~isnan(latencies)) / numel(latencies);

        %% baseline and response means on the PSTH
        base = psth(i, params.baseline_bins(1):params.baseline_bins(2));
        meanBaseline(i) = mean(base);
        sdBaseline(i) = std(base);
        meanResponse(i) = mean(psth(i, params.response_bins(1):params.response_bins(2)));
    end

    %% classify the units
    responsive = meanResponse > (meanBaseline + params.responsive_sd * sdBaseline);
    inhibited = meanResponse < (meanBaseline - params.inhibited_sd * sdBaseline) & ~responsive;
    optotagged = latency < params.max_latency_s & responsive & ...
        reliability > params.min_reliability & latencySd < params.max_latency_sd_s;
    optotaggedIndirect = responsive & ~optotagged;

    %% assemble the results
    results = struct();
    results.schema = csp_results_schema('optotagging');
    results.dataset_id = ev.recording_id;
    results.recording_id = ev.recording_id;
    results.event_format = ev.format;
    results.n_laser_events = ev.n_events;
    results.cluster_id = clusters;
    results.bins_s = bins(:)';
    results.psth_hz = psth;
    results.average_latency_s = latency;
    results.latency_sd_s = latencySd;
    results.reliability = reliability;
    results.average_rate_ratio = rateRatio;
    results.mean_baseline_hz = meanBaseline;
    results.sd_baseline_hz = sdBaseline;
    results.mean_response_hz = meanResponse;
    results.responsive = responsive;
    results.inhibited = inhibited;
    results.optotagged = optotagged;
    results.optotagged_indirect = optotaggedIndirect;
    results.trial_latency_s = trialLatency;
    results.trial_rate_ratio = trialRateRatio;

    provParams = struct('optotagging', params);
    results.provenance = csp_provenance('inputs', ev.source_files, 'params', provParams, ...
        'params_id', csp_params_id(provParams, 'optotagging'));

    longTable = local_table(results);
    if opts.save
        csp_write_results('optotagging', results, longTable);
    end
end

%% LOCAL_TABLE One row per unit, the tidy form of the results.
function T = local_table(results)
    n = numel(results.cluster_id);
    T = table(repmat(string(results.recording_id), n, 1), results.cluster_id, ...
        repmat(results.n_laser_events, n, 1), results.average_latency_s, ...
        results.latency_sd_s, results.reliability, results.average_rate_ratio, ...
        results.responsive, results.inhibited, results.optotagged, ...
        results.optotagged_indirect, ...
        'VariableNames', {'recording_id', 'cluster_id', 'n_laser_events', ...
        'average_latency_s', 'latency_sd_s', 'reliability', 'average_rate_ratio', ...
        'responsive', 'inhibited', 'optotagged', 'optotagged_indirect'});
end

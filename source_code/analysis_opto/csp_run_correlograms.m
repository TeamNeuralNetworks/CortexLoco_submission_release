%% CSP_RUN_CORRELOGRAMS Autocorrelograms of every unit and tagged-to-indirect cross-correlograms.
%
%   [results, table] = csp_run_correlograms('m0026_s01')
%   [results, table] = csp_run_correlograms('m0026_s01', 'optotagging', optoResults)
%   [results, table] = csp_run_correlograms('m0026_s01', 'seed_clusters', 17, 'save', false)
%
% Port of legacy_code/analysis/optotagging_waveforms/Auto_Cross_correlogram.m.
% Two products per recording:
%   autocorrelograms   one per curated good unit: a refractory dip and a bursty
%                      or regular firing signature, which is how the waveform
%                      figure shows the units are well isolated
%   cross-correlograms each seed unit against every "indirect" unit, i.e. a unit
%                      that responds to the laser but was not tagged. A peak at a
%                      short positive lag from a tagged seed marks a unit driven
%                      through it (a synaptic follower) rather than light-activated
%
% The seeds default to every tagged unit of the recording. The manuscript script
% took one chosen tagged unit (`Tagged(7)` of recording slot 2); pass
% 'seed_clusters' to reproduce that choice by cluster id. The tagging comes from
% csp_run_optotagging, run here if no result is given.
%
% OPTIONS
%   'optotagging'    a csp_run_optotagging result for this recording
%   'seed_clusters'  cluster ids to use as seeds (default: all tagged units)
%   'bin_s'          bin width, 0.001 s as in the script
%   'max_lag_s'      half-window, 0.05 s as in the script
%   'save'           write results.mat and results_long.tsv (default true)
%
% Author: Charlotte Bichara

function [results, longTable] = csp_run_correlograms(recordingId, varargin)
    arguments
        recordingId (1,:) char
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('optotagging', [], 'seed_clusters', [], ...
        'bin_s', 0.001, 'max_lag_s', 0.05, 'save', true), ...
        'csp_run_correlograms', varargin);

    %% tagging for this recording
    if isempty(opts.optotagging)
        opts.optotagging = csp_run_optotagging(recordingId, 'save', false);
    end
    tagging = opts.optotagging;
    ks = csp_read_sorted_spikes(tagging.recording_id, 'good');
    if ~isequal(ks.cluster_ids(:), tagging.cluster_id(:))
        error('csp_run_correlograms:clusterMismatch', ...
            'The optotagging result does not list the same good units as the sorted spikes.');
    end

    %% choose seeds and targets
    if isempty(opts.seed_clusters)
        seeds = tagging.cluster_id(tagging.optotagged);
    else
        seeds = opts.seed_clusters(:);
        unknown = ~ismember(seeds, tagging.cluster_id);
        if any(unknown)
            error('csp_run_correlograms:unknownSeed', ...
                'Seed cluster(s) not among the good units: %s.', mat2str(seeds(unknown)'));
        end
    end
    targets = tagging.cluster_id(tagging.optotagged_indirect);

    %% autocorrelogram of every unit
    nUnits = numel(ks.cluster_ids);
    nLags = numel(-opts.max_lag_s:opts.bin_s:opts.max_lag_s);
    autocorrelogram = nan(nUnits, nLags);
    nSpikes = zeros(nUnits, 1);
    for i = 1:nUnits
        spikes = ks.spike_times(ks.spike_clusters == ks.cluster_ids(i));
        nSpikes(i) = numel(spikes);
        [autocorrelogram(i, :), lags] = csp_correlogram(spikes, [], ...
            'bin_s', opts.bin_s, 'max_lag_s', opts.max_lag_s);
    end

    %% cross-correlogram of every seed against every indirect unit
    pairs = [repelem(seeds, numel(targets)), repmat(targets, numel(seeds), 1)];
    pairs = pairs(pairs(:, 1) ~= pairs(:, 2), :);
    crosscorrelogram = nan(size(pairs, 1), nLags);
    for k = 1:size(pairs, 1)
        spikesSeed = ks.spike_times(ks.spike_clusters == pairs(k, 1));
        spikesTarget = ks.spike_times(ks.spike_clusters == pairs(k, 2));
        crosscorrelogram(k, :) = csp_correlogram(spikesSeed, spikesTarget, ...
            'bin_s', opts.bin_s, 'max_lag_s', opts.max_lag_s);
    end

    %% assemble the results
    results = struct();
    results.schema = csp_results_schema('correlograms');
    results.dataset_id = tagging.recording_id;
    results.recording_id = tagging.recording_id;
    results.lags_s = lags;
    results.bin_s = opts.bin_s;
    results.max_lag_s = opts.max_lag_s;
    results.cluster_id = ks.cluster_ids;
    results.n_spikes = nSpikes;
    results.autocorrelogram = autocorrelogram;
    results.seed_clusters = seeds;
    results.pair_clusters = pairs;
    results.crosscorrelogram = crosscorrelogram;
    results.optotagging_params_id = tagging.provenance.params_id;

    provParams = struct('correlograms', rmfield(opts, 'optotagging'), ...
        'optotagging_params_id', tagging.provenance.params_id);
    results.provenance = csp_provenance('inputs', ks.source_files, 'params', provParams, ...
        'params_id', csp_params_id(provParams, 'correlograms'));

    longTable = local_table(results);
    if opts.save
        csp_write_results('correlograms', results, longTable);
    end
end

%% LOCAL_TABLE One row per correlogram (auto and cross), with its peak.
function T = local_table(results)
    nAuto = numel(results.cluster_id);
    nCross = size(results.pair_clusters, 1);
    kind = [repmat("auto", nAuto, 1); repmat("cross", nCross, 1)];
    clusterA = [results.cluster_id; results.pair_clusters(:, 1)];
    clusterB = [results.cluster_id; results.pair_clusters(:, 2)];
    curves = [results.autocorrelogram; results.crosscorrelogram];

    % the zero-lag bin of an autocorrelogram is blanked, so it is skipped for its peak
    peakValue = nan(size(curves, 1), 1);
    peakLag = nan(size(curves, 1), 1);
    for r = 1:size(curves, 1)
        [peakValue(r), at] = max(curves(r, :));
        peakLag(r) = results.lags_s(at);
    end
    T = table(repmat(string(results.recording_id), numel(kind), 1), kind, ...
        clusterA, clusterB, peakValue, peakLag, ...
        'VariableNames', {'recording_id', 'kind', 'cluster_a', 'cluster_b', ...
        'peak_value', 'peak_lag_s'});
end

%% CSP_READ_SORTED_SPIKES Read the curated Kilosort output for one recording.
%
%   ks = csp_read_sorted_spikes('m0023_s01')
%   ks = csp_read_sorted_spikes('m0023_s01', 'all')
%
% clusterQuality:
%   'good'  (default) curated "good" clusters only, i.e. loadKSdir cgs == 2.
%   'all'   every cluster, with .cluster_quality reporting the cgs code.
%
% OUTPUT
%   .spike_times        all spike times in ephys seconds
%   .spike_clusters     cluster id per spike
%   .cluster_ids        selected cluster ids
%   .cluster_quality    cgs code per selected cluster
%   .ttl_mocap_onsets_s mocap trial onsets in ephys seconds
%   .source_files       files read, for the provenance stamp
%
% Cluster quality is an argument rather than a hard-coded `cgs == 2`, so which
% clusters entered an analysis is a recorded, reviewable decision.
%
% Author: Charlotte Bichara

function ks = csp_read_sorted_spikes(recordingId, clusterQuality)
    arguments
        recordingId (1,:) char
        clusterQuality (1,:) char {mustBeMember(clusterQuality, {'good', 'all'})} = 'good'
    end

    %% locate and read the Kilosort/phy export
    s = csp_source_folder(recordingId);
    raw = loadKSdir(s.sortedSpikes);

    switch clusterQuality
        case 'good'
            keep = raw.cgs == 2;
        case 'all'
            keep = true(size(raw.cgs));
    end

    %% assemble the selected clusters and their spikes
    ks = struct();
    ks.recording_id     = recordingId;
    ks.spike_times      = raw.st;
    ks.spike_clusters   = raw.clu;
    ks.cluster_ids      = raw.cids(keep);
    ks.cluster_ids      = ks.cluster_ids(:);
    ks.cluster_quality  = raw.cgs(keep);
    ks.cluster_quality  = ks.cluster_quality(:);
    ks.cluster_selection = clusterQuality;
    ks.sample_rate      = raw.sample_rate;

    if isempty(ks.cluster_ids)
        error('csp_read_sorted_spikes:noClusters', ...
            'No ''%s'' clusters for %s in %s.', clusterQuality, recordingId, s.sortedSpikes);
    end

    %% TTL alignment: mocap onsets in ephys seconds
    if ~isfile(s.ttlMocapFile)
        error('csp_read_sorted_spikes:noTtl', ...
            'ttl_mocap.mat not found for %s at %s.', recordingId, s.ttlMocapFile);
    end
    ttl = load(s.ttlMocapFile);
    if ~isfield(ttl, 'ttl_mocap')
        error('csp_read_sorted_spikes:badTtl', ...
            '%s does not contain a ttl_mocap variable.', s.ttlMocapFile);
    end
    % TTL pulses alternate on/off; odd entries are the onsets.
    ks.ttl_mocap_onsets_s = ttl.ttl_mocap(1:2:end) / raw.sample_rate;

    ks.source_files = local_source_files(s);
end

%% LOCAL_SOURCE_FILES Files that determine this read, for hashing.
function files = local_source_files(s)
    candidates = { ...
        'params.py', 'spike_times.npy', 'spike_clusters.npy', 'spike_templates.npy', ...
        'amplitudes.npy', 'templates.npy', 'channel_positions.npy', ...
        'whitening_mat_inv.npy', 'cluster_group.tsv', 'cluster_groups.csv', ...
        'ttl_mocap.mat'};
    files = {};
    for i = 1:numel(candidates)
        f = fullfile(s.sortedSpikes, candidates{i});
        if isfile(f)
            files{end+1} = f; %#ok<AGROW>
        end
    end
end

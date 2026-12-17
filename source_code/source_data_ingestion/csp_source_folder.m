%% CSP_SOURCE_FOLDER Resolve a recording_id to its read-only source locations.
%
%   s = csp_source_folder('m0023_s01')
%
% OUTPUT
%   s.root         <data_root>/source/recordings/<source_folder>
%   s.sortedSpikes .../sorted_spikes    (Kilosort/phy export subset)
%   s.mocapTrials  .../mocap_trials     (selected Analysis_*.xlsx)
%   s.ttlMocapFile .../sorted_spikes/ttl_mocap.mat
%
% This is the ONLY place that maps a canonical id onto a path under source/.
% Everything downstream addresses data by recording_id, so the on-disk folder
% naming never leaks into the analysis code.
%
% Author: Charlotte Bichara

function s = csp_source_folder(recordingId)
    arguments
        recordingId (1,:) char
    end

    %% resolve the recording row
    % Recording-level lookup: the source folder does not depend on condition, so
    % this must not require one (m0031_s02 has both runway and ladder).
    [row, recordingId] = csp_recording_row(recordingId);
    p = csp_paths();

    %% build the fixed subfolder layout under this recording's source root
    s = struct();
    s.root         = fullfile(p.recordingsRoot, row.source_folder{1});
    s.sortedSpikes = fullfile(s.root, 'sorted_spikes');
    s.mocapTrials  = fullfile(s.root, 'mocap_trials');
    s.ttlMocapFile = fullfile(s.sortedSpikes, 'ttl_mocap.mat');

    %% fail early if the expected folders are not actually there
    if ~isfolder(s.root)
        error('csp_source_folder:missingRecording', ...
            ['Source folder for %s not found:\n  %s\n' ...
             'Check data_root in config/csp_paths.ini.'], recordingId, s.root);
    end
    if ~isfolder(s.sortedSpikes)
        error('csp_source_folder:missingSortedSpikes', ...
            'No sorted_spikes folder for %s at %s.', recordingId, s.sortedSpikes);
    end
end

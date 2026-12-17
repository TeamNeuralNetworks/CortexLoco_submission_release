%% CSP_LEGACY_RECORDING_NUMBER The ordinal "recNNN" index cleanup_v2 keyed this recording on.
%
%   n = csp_legacy_recording_number(recordingId)
%
% cleanup_v2 keyed per-recording lookups -- seeds, and columns in cleanup-era
% exports such as No_SS_20spkthresh_Cluster_ID_Table2.mat -- on the ordinal
% "recNNN" index baked into each source folder name, not on the mouse/session
% id embedded in the current recording_id. Those are different numbers: e.g.
% m0022_s01 is legacy recording 1, from source folder
% 'rec001_mouse0022_session01', while m0023_s01 is legacy recording 19. Any
% code matching rows against a cleanup-era table by recording must derive
% this number rather than compare against session_id.
%
% Author: Charlotte Bichara

function recording = csp_legacy_recording_number(recordingId)
    arguments
        recordingId (1,:) char
    end

    %% pull the source folder name and read off its leading recNNN token
    row = csp_recording_row(recordingId);
    token = regexp(row.source_folder{1}, '^rec(\d+)_', 'tokens', 'once');
    if isempty(token)
        error('csp_legacy_recording_number:badRecordingId', ...
            'Could not derive a numeric legacy recording token from source_folder ''%s''.', ...
            row.source_folder{1});
    end
    recording = str2double(token{1});
end

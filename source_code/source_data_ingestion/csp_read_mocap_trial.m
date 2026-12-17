%% CSP_READ_MOCAP_TRIAL Read one gap-filled mocap trial table from source/.
%
%   [tbl, info] = csp_read_mocap_trial('m0023_s01', 4)
%
% OUTPUT
%   tbl        the Analysis_*.xlsx contents, or an empty table if absent
%   info.found        logical
%   info.path         full path attempted
%   info.file_name    Analysis_<mouse>_<session>_<trial>.xlsx
%
% Returns rather than errors on a missing file, because seven trials are known
% to be absent from the copied source (manifests/missing_files.tsv). The caller
% -- csp_build_dataset -- must check each miss against the registry's
% trials_known_missing and fail on any that are unexpected. Skipping a missing
% file without that check silently changes the analysed trial set.
%
% Author: Charlotte Bichara

function [tbl, info] = csp_read_mocap_trial(recordingId, trial)
    arguments
        recordingId (1,:) char
        trial (1,1) double {mustBeInteger, mustBePositive}
    end

    %% resolve the recording and build the expected file path
    % Recording-level lookup: the mocap file name does not depend on condition.
    row = csp_recording_row(recordingId);
    s = csp_source_folder(recordingId);

    fileName = sprintf('Analysis_%s_%s_%02d.xlsx', ...
        row.mouse_id{1}, row.session_id{1}, trial);
    fullPath = fullfile(s.mocapTrials, fileName);

    info = struct('found', isfile(fullPath), 'path', fullPath, 'file_name', fileName);

    %% return an empty table for a known-absent trial rather than erroring
    if ~info.found
        tbl = table();
        return
    end

    % MATLAB R2026a's native XLSX reader crashes in libxl on some of the larger
    % gap-filled workbooks (notably m0022). On Windows, the Excel-backed reader is
    % stable for the same files. Other platforms have no Excel COM server and use
    % the native reader.
    tbl = readtable(fullPath, 'UseExcel', ispc);
end

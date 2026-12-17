%% CSP_READ_OPTO_EVENTS Read the laser (optotagging) stimulation onsets of one recording.
%
%   ev = csp_read_opto_events('m0023_s01')
%
% Reads sorted_spikes/EventOpto.mat and returns the stimulation onsets in ephys
% seconds, on the same clock as csp_read_sorted_spikes' spike times.
%
% TWO FILE FORMATS exist in the acquired data, and the manuscript's
% check_optotagging.m told them apart by recording slot (2, 9, 14 and 18 were
% "reloaded in the correct format"):
%   samples  stim_opto is a column of ephys-clock samples at 20 kHz in which
%            onsets and offsets alternate; the onsets are the odd entries.
%   seconds  stim_opto is a row vector of onsets already in seconds.
% Only slot 18 (m0041_s02) of those four is part of the published recordings, so
% m0041_s02 is the one recording read as seconds. That list is cross-checked
% against the file itself: the seconds layout is a row vector and the samples
% layout a column, so a recording whose file shape disagrees with the list is an
% error rather than a silent misreading. Last, every onset has to fall inside the
% recording's spike times, which catches a samples file read as seconds.
%
% OUTPUT
%   .recording_id     canonical recording id
%   .stim_onsets_s    column of onsets, ephys seconds
%   .n_events         number of onsets
%   .format           'samples' or 'seconds'
%   .sample_rate      Hz used for the samples format (the recording's own)
%   .source_files     files read, for the provenance stamp
%
% Author: Charlotte Bichara

function ev = csp_read_opto_events(recordingId)
    arguments
        recordingId (1,:) char
    end

    %% locate the file next to the sorted spikes
    % a dataset id such as m0041_s02_runway resolves to its recording id
    [~, recordingId] = csp_recording_row(recordingId);
    s = csp_source_folder(recordingId);
    file = fullfile(s.sortedSpikes, 'EventOpto.mat');
    if ~isfile(file)
        error('csp_read_opto_events:noEventFile', ...
            'EventOpto.mat not found for %s at %s.', recordingId, file);
    end
    raw = load(file);
    if ~isfield(raw, 'stim_opto')
        error('csp_read_opto_events:badFile', ...
            '%s does not contain a stim_opto variable.', file);
    end

    %% read the onsets in the format this recording was saved in
    % the ephys sample rate is the spike clock's own (params.py), as in
    % csp_read_sorted_spikes
    ks = csp_read_sorted_spikes(recordingId);
    fileFormat = local_format(recordingId);
    shapeFormat = 'samples';
    if isrow(raw.stim_opto) && numel(raw.stim_opto) > 1
        shapeFormat = 'seconds';
    end
    if ~strcmp(shapeFormat, fileFormat)
        error('csp_read_opto_events:formatMismatch', ...
            ['%s: the registry says ''%s'' but stim_opto is a %s vector, which is the ' ...
             '''%s'' layout. Check which format this recording was saved in.'], ...
            recordingId, fileFormat, local_shape(raw.stim_opto), shapeFormat);
    end
    stim = double(raw.stim_opto(:));
    switch fileFormat
        case 'samples'
            onsets = stim(1:2:end) / ks.sample_rate;
        case 'seconds'
            onsets = stim;
    end

    %% the onsets must sit inside the recording's own clock
    if isempty(onsets) || min(onsets) < 0 || max(onsets) > max(ks.spike_times)
        error('csp_read_opto_events:clockMismatch', ...
            ['%s: stimulation onsets span [%.3g, %.3g] s but spikes end at %.3g s. ' ...
             'The file is probably not in the ''%s'' format.'], ...
            recordingId, min(onsets), max(onsets), max(ks.spike_times), fileFormat);
    end

    %% assemble the output
    ev = struct();
    ev.recording_id = recordingId;
    ev.stim_onsets_s = onsets;
    ev.n_events = numel(onsets);
    ev.format = fileFormat;
    ev.sample_rate = ks.sample_rate;
    ev.source_files = [{file}, ks.source_files];
end

%% LOCAL_SHAPE Row or column, for the error message.
function name = local_shape(v)
    if isrow(v)
        name = 'row';
    else
        name = 'column';
    end
end

%% LOCAL_FORMAT Which of the two EventOpto layouts a recording was saved in.
function fileFormat = local_format(recordingId)
    % recordings the manuscript's script reloaded as already-in-seconds
    secondsRecordings = {'m0041_s02'};
    if any(strcmp(recordingId, secondsRecordings))
        fileFormat = 'seconds';
    else
        fileFormat = 'samples';
    end
end

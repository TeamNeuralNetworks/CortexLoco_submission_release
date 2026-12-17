%% CSP_RECORDING_ROW Resolve a reference to a registry row, condition optional.
%
%   [row, recordingId, condition] = csp_recording_row('m0023_s01')
%   [row, recordingId, condition] = csp_recording_row('m0023_s01_runway')
%   [row, recordingId, condition] = csp_recording_row('0023_01')
%
% Accepts a recording_id, a dataset_id, or the short '<mouse>_<session>' form,
% and returns the registry row plus whatever condition was embedded in the
% reference ('' if none).
%
% Use this when you need recording-level facts that do not depend on condition
% -- source paths, mouse id, depth column. Use csp_resolve_recording when you
% need a specific (recording, condition) unit of analysis; that one requires a
% condition and errors if the recording has more than one.
%
% Author: Charlotte Bichara

function [row, recordingId, condition] = csp_recording_row(spec)
    arguments
        spec (1,:) char
    end

    T = csp_recordings();
    condition = '';

    %% try the spec as a bare recording_id first
    normalized = local_normalize_id(spec);
    if ismember(normalized, T.recording_id)
        recordingId = normalized;
    else
        % Not a recording_id on its own -- peel a trailing condition off a
        % dataset_id by trying each underscore split from the right.
        recordingId = normalized;
        underscores = strfind(spec, '_');
        for k = numel(underscores):-1:1
            candidateId = local_normalize_id(spec(1:underscores(k)-1));
            if ismember(candidateId, T.recording_id)
                recordingId = candidateId;
                condition = lower(spec(underscores(k)+1:end));
                break
            end
        end
    end

    if ~ismember(recordingId, T.recording_id)
        error('csp_recording_row:unknownRecording', ...
            'Unknown recording ''%s''. Known ids: %s', ...
            spec, strjoin(T.recording_id', ', '));
    end

    row = T(recordingId, :);
end

%% LOCAL_NORMALIZE_ID '0023_01' and 'm0023_s01' both mean m0023_s01.
function id = local_normalize_id(txt)
    txt = strtrim(txt);
    tokens = regexp(txt, '^m?(\w+?)_s?(\d+)$', 'tokens', 'once');
    if isempty(tokens)
        id = txt;
        return
    end
    id = sprintf('m%s_s%s', tokens{1}, tokens{2});
end

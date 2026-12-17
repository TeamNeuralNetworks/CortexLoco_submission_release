%% CSP_RESOLVE_RECORDING Turn a flexible reference into a canonical dataset key.
%
%   d = csp_resolve_recording('m0023_s01', 'runway')
%   d = csp_resolve_recording('m0023_s01_runway')    % dataset id, one argument
%   d = csp_resolve_recording('0023_01', 'ladder')   % 'm'/'s' prefixes optional
%   d = csp_resolve_recording(struct('recording_id','m0023_s01','condition','runway'))
%
% OUTPUT
%   d.recording_id  'm0023_s01'
%   d.condition     'runway'
%   d.dataset_id    'm0023_s01_runway'
%   d.row           the validated registry row (table row)
%   d.spec          that condition's trial spec (.trials, .trials_known_missing,
%                   .ttl_trial_offset)
%
% Author: Charlotte Bichara

function d = csp_resolve_recording(spec, condition)
    arguments
        spec
        condition (1,:) char = ''
    end

    %% accept a struct, a recording_id, or a dataset_id
    if isstruct(spec)
        [reference, condition] = local_from_struct(spec, condition);
    elseif ischar(spec) || isstring(spec)
        reference = char(spec);
    else
        error('csp_resolve_recording:badSpec', ...
            ['spec must be a recording_id, a dataset_id or a struct. Got a %s.\n' ...
             'Recordings are addressed by mouse and session, e.g. ''m0023_s01_runway''.'], ...
            class(spec));
    end

    %% resolve the recording, taking any condition already embedded in the reference
    [row, recordingId, conditionFromRef] = csp_recording_row(reference);
    if isempty(condition)
        condition = conditionFromRef;
    end

    %% if still no condition, only accept a recording with exactly one
    if isempty(condition)
        available = row.conditions{1};
        if numel(available) > 1
            error('csp_resolve_recording:conditionRequired', ...
                'Recording %s has conditions %s; specify which one.', ...
                recordingId, strjoin(available, ', '));
        end
        condition = available{1};
    end
    condition = lower(condition);

    if ~isfield(row.condition_spec{1}, condition)
        error('csp_resolve_recording:noSuchCondition', ...
            'Recording %s has no ''%s'' condition (available: %s).', ...
            recordingId, condition, strjoin(row.conditions{1}, ', '));
    end

    %% assemble the canonical result
    d = struct();
    d.recording_id = recordingId;
    d.condition    = condition;
    d.dataset_id   = sprintf('%s_%s', recordingId, condition);
    d.row          = row;
    d.spec         = row.condition_spec{1}.(condition);
end

%% LOCAL_FROM_STRUCT Extract a recording/dataset reference and condition from a struct spec.
function [reference, condition] = local_from_struct(s, condition)
    if isfield(s, 'dataset_id') && ~isempty(s.dataset_id)
        reference = char(s.dataset_id);
        return
    end
    if ~isfield(s, 'recording_id') || isempty(s.recording_id)
        error('csp_resolve_recording:structNeedsId', ...
            'A struct spec must carry .recording_id or .dataset_id.');
    end
    reference = char(s.recording_id);
    if isempty(condition) && isfield(s, 'condition') && ~isempty(s.condition)
        condition = char(s.condition);
    end
end

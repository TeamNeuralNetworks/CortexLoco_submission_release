%% CSP_PARAMS_ID Short stable identifier for a parameter set.
%
%   id = csp_params_id(params)            -> 'p_3f9a1c2d'
%   id = csp_params_id(params, 'paper2026') -> 'paper2026_3f9a1c2d'
%
% The hash is computed from a canonical serialization: field names sorted
% recursively, so two structs that differ only in field order produce the same
% id. Any change to a parameter value produces a different id, which is what
% makes results/<dataset_id>/<params_id>/ a safe cache key.
%
% Pass `label` for the frozen presets (paper2026, ...) so the directory name
% stays human-readable while remaining sensitive to accidental edits.
%
% Author: Charlotte Bichara, Antoine Valera

function id = csp_params_id(params, label)
    arguments
        params
        label (1,:) char = ''
    end

    %% canonicalize the params into one deterministic text string
    canonical = local_serialize(params);

    %% hash the canonical text and take the first 8 hex characters
    digest = java.security.MessageDigest.getInstance('SHA-256');
    digest.update(uint8(canonical));
    raw = typecast(digest.digest(), 'uint8');
    hex = lower(reshape(dec2hex(raw, 2)', 1, []));
    short = hex(1:8);

    %% prefix with the caller's label, or the generic 'p_' if none given
    if isempty(label)
        id = ['p_', short];
    else
        id = [label, '_', short];
    end
end

%% LOCAL_SERIALIZE Deterministic text form of an arbitrary parameter value.
function s = local_serialize(v)
    if isobject(v) && ~isenum(v)
        % Params classes (PlsParams, SignalParams, ...) serialize as their
        % public properties, so a class and an equivalent struct agree.
        v = local_object_to_struct(v);
    end

    if isstruct(v)
        if numel(v) ~= 1
            % A struct array serializes as an ordered list of its elements'
            % serializations -- order matters here, unlike for field names.
            parts = cell(1, numel(v));
            for i = 1:numel(v)
                parts{i} = local_serialize(v(i));
            end
            s = ['{', strjoin(parts, ','), '}'];
            return
        end
        % Field names are sorted so struct field order never changes the hash.
        names = sort(fieldnames(v));
        parts = cell(1, numel(names));
        for i = 1:numel(names)
            parts{i} = [names{i}, '=', local_serialize(v.(names{i}))];
        end
        s = ['(', strjoin(parts, ';'), ')'];

    elseif iscell(v)
        parts = cell(1, numel(v));
        for i = 1:numel(v)
            parts{i} = local_serialize(v{i});
        end
        s = ['[', strjoin(parts, ','), ']'];

    elseif ischar(v)
        s = ['"', v, '"'];

    elseif isstring(v)
        s = ['[', strjoin(cellfun(@(x) ['"', x, '"'], cellstr(v(:)'), ...
            'UniformOutput', false), ','), ']'];

    elseif islogical(v)
        s = ['[', strjoin(cellstr(string(double(v(:)'))), ','), ']'];

    elseif isnumeric(v)
        if isempty(v)
            s = '[]';
        else
            % %.17g round-trips a double exactly, so a value change never hides.
            s = ['[', strjoin(cellstr(compose('%.17g', double(v(:)'))), ','), ']'];
        end

    elseif isenum(v)
        s = ['"', char(v), '"'];

    else
        error('csp_params_id:unsupported', ...
            'Cannot serialize a parameter of class ''%s''.', class(v));
    end
end

%% LOCAL_OBJECT_TO_STRUCT Flatten a params object's public properties into a struct.
function s = local_object_to_struct(obj)
    s = struct();
    props = properties(obj);
    for i = 1:numel(props)
        s.(props{i}) = obj.(props{i});
    end
end

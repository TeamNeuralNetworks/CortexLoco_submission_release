%% CSP_LOAD_ARTIFACT Read a Dataset or Results artifact and check its schema.
%
%   payload = csp_load_artifact(inPath)
%   payload = csp_load_artifact(inPath, 'csp.dataset/3')
%
% Passing expectedSchema turns a silent wrong-artifact bug into an error at
% load time. Figure code should always pass it.
%
% Author: Charlotte Bichara, Antoine Valera

function payload = csp_load_artifact(inPath, expectedSchema)
    arguments
        inPath (1,:) char
        expectedSchema (1,:) char = ''
    end

    %% require the file to exist
    if ~isfile(inPath)
        error('csp_load_artifact:notFound', ...
            ['Artifact not found: %s\n' ...
             'Build it first (csp_build_dataset / the relevant analysis entry point).'], ...
            inPath);
    end

    %% load and check it actually is a csp artifact
    payload = load(inPath);

    if ~isfield(payload, 'schema')
        error('csp_load_artifact:noSchema', ...
            '%s is not a csp artifact (no schema field).', inPath);
    end

    %% enforce the caller's expected schema, if given
    if ~isempty(expectedSchema) && ~strcmp(payload.schema, expectedSchema)
        error('csp_load_artifact:schemaMismatch', ...
            'Expected schema ''%s'' but %s declares ''%s''.', ...
            expectedSchema, inPath, payload.schema);
    end
end

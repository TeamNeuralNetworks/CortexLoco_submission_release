%% CSP_SAVE_ARTIFACT Write a Dataset or Results artifact, provenance required.
%
%   csp_save_artifact(outPath, payload)
%
% payload must be a scalar struct carrying:
%   .schema      char, e.g. 'csp.dataset/3' or 'csp.results.pls/2'
%   .provenance  struct from csp_provenance()
%
% The function REFUSES to write otherwise. This is deliberate: an artifact
% without provenance cannot be traced back to the code and parameters that
% produced it, which makes any figure derived from it unpublishable.
%
% See docs/ARCHITECTURE.md, "The artifact contract".
%
% Author: Charlotte Bichara, Antoine Valera

function outPath = csp_save_artifact(outPath, payload)
    arguments
        outPath (1,:) char
        payload struct
    end

    %% require exactly one struct, not an array
    if ~isscalar(payload)
        error('csp_save_artifact:notScalar', 'payload must be a scalar struct.');
    end

    %% refuse to write without the top-level provenance fields
    required = {'schema', 'provenance'};
    missing = required(~isfield(payload, required));
    if ~isempty(missing)
        error('csp_save_artifact:missingProvenance', ...
            ['Refusing to write %s: payload is missing required field(s) %s.\n' ...
             'Build the stamp with csp_provenance() before saving.'], ...
            outPath, strjoin(missing, ', '));
    end

    %% refuse to write if the provenance stamp itself is incomplete
    prov = payload.provenance;
    provRequired = {'code_sha', 'created', 'params_id', 'inputs'};
    provMissing = provRequired(~isfield(prov, provRequired));
    if ~isempty(provMissing)
        error('csp_save_artifact:incompleteProvenance', ...
            'Refusing to write %s: provenance is missing field(s) %s.', ...
            outPath, strjoin(provMissing, ', '));
    end

    %% warn (but don't block) on states that make the artifact untraceable
    if isempty(prov.code_sha)
        warning('csp_save_artifact:noCodeSha', ...
            ['Writing %s with an empty code_sha (not a git checkout?).\n' ...
             'This artifact is NOT publication-traceable.'], outPath);
    elseif prov.code_dirty
        warning('csp_save_artifact:dirtyTree', ...
            ['Writing %s from a DIRTY working tree (uncommitted changes).\n' ...
             'Commit before generating publication artifacts.'], outPath);
    end

    %% create the output directory if needed, then write
    outDir = fileparts(outPath);
    if ~isempty(outDir) && ~isfolder(outDir)
        mkdir(outDir);
    end

    save(outPath, '-struct', 'payload', '-v7.3');
end

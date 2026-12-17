%% CSP_PROVENANCE Stamp describing exactly what produced an artifact.
%
%   prov = csp_provenance()
%   prov = csp_provenance('inputs', {file1, file2}, 'params', paramsStruct)
%   prov = csp_provenance('params', p, 'params_id', 'dataset_e6b7be38')
%
% Every artifact written under datasets/ or results/ must carry one of these.
% csp_save_artifact refuses to write without it, so a published figure can
% always be traced back to a code state and a parameter set.
%
% FIELDS
%   .code_sha        git commit of the working tree, '' if not a git repo
%   .code_dirty      true if the working tree had uncommitted changes
%   .created         ISO-8601 local timestamp
%   .matlab_version  e.g. '24.1.0.2537033 (R2024a)'
%   .host            machine name
%   .params          full parameter snapshot (struct), [] if none given
%   .params_id       short stable hash of .params, '' if none given
%   .inputs          table of input files with SHA-256 hashes
%
% Author: Charlotte Bichara, Antoine Valera

function prov = csp_provenance(varargin)
    opts = local_parse(varargin{:});

    %% stamp the code state and environment
    prov = struct();
    [prov.code_sha, prov.code_dirty] = local_git_state();
    prov.created        = char(datetime('now', 'Format', 'yyyy-MM-dd''T''HH:mm:ssXXX', ...
        'TimeZone', 'local'));
    prov.matlab_version = version();
    prov.host           = local_host();

    %% stamp the parameter snapshot and its id
    prov.params = opts.params;
    if ~isempty(opts.params_id)
        % Caller already derived a labelled id and used it in the output path;
        % reuse it so the artifact and its directory name always agree.
        prov.params_id = opts.params_id;
    elseif isempty(opts.params)
        prov.params_id = '';
    else
        prov.params_id = csp_params_id(opts.params);
    end

    %% hash every input file so the artifact can be traced back to its inputs
    prov.inputs = local_hash_inputs(opts.inputs);
end

%% LOCAL_PARSE Name/value options: inputs, params, params_id.
function opts = local_parse(varargin)
    opts = struct('inputs', {{}}, 'params', [], 'params_id', '');
    for i = 1:2:numel(varargin)
        key = lower(char(varargin{i}));
        switch key
            case 'inputs'
                v = varargin{i+1};
                if ischar(v) || isstring(v); v = cellstr(v); end
                opts.inputs = v;
            case 'params'
                opts.params = varargin{i+1};
            case 'params_id'
                opts.params_id = char(varargin{i+1});
            otherwise
                error('csp_provenance:badOption', 'Unknown option ''%s''.', key);
        end
    end
end

%% LOCAL_GIT_STATE The working tree's HEAD sha and dirty flag, empty/false if not a git repo.
function [sha, dirty] = local_git_state()
    sha = '';
    dirty = false;
    p = csp_paths();
    oldDir = pwd;
    try
        cd(p.projectRoot);
        [status, out] = system('git rev-parse HEAD');
        if status == 0
            sha = strtrim(out);
        end
        [status, out] = system('git status --porcelain');
        if status == 0
            dirty = ~isempty(strtrim(out));
        end
    catch
        % Not a git repo, or git unavailable. Leave the defaults.
    end
    cd(oldDir);
end

%% LOCAL_HOST The machine's hostname, checking both Windows and Unix env vars.
function name = local_host()
    name = getenv('COMPUTERNAME');
    if isempty(name)
        name = getenv('HOSTNAME');
    end
    if isempty(name)
        name = 'unknown';
    end
end

%% LOCAL_HASH_INPUTS SHA-256 and byte size of every input file, as a table.
function T = local_hash_inputs(files)
    files = files(:);
    n = numel(files);
    path_col = cell(n, 1);
    hash_col = cell(n, 1);
    bytes_col = zeros(n, 1);
    for i = 1:n
        f = char(files{i});
        path_col{i} = f;
        if isfile(f)
            hash_col{i} = csp_hash_file(f);
            d = dir(f);
            bytes_col(i) = d.bytes;
        else
            hash_col{i} = '<missing>';
            bytes_col(i) = NaN;
        end
    end
    T = table(path_col, hash_col, bytes_col, ...
        'VariableNames', {'path', 'sha256', 'bytes'});
end

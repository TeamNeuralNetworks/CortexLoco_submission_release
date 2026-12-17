%% CSP_VERIFY_SOURCE Check source/ against the copy manifests.
%
%   report = csp_verify_source()                  % presence only (fast)
%   report = csp_verify_source('hashes', true)    % also re-hash every file
%
% Validation rule 1 from the DMP: "source/ alone is enough to rebuild every
% dataset". This checks the weaker but cheap precondition -- that every file the
% copy claims to have written is present, and optionally that its SHA-256 still
% matches manifests/checksums.sha256.tsv.
%
% OUTPUT
%   report.ok               all checks passed
%   report.missing_files    table of manifest rows whose file is absent
%   report.hash_mismatches  table of files whose hash changed ('hashes', true)
%   report.expected_missing table of the known-absent mocap trials
%
% Run this before a publication build. Re-hashing ~1.1 GiB takes a few minutes.
%
% Author: Charlotte Bichara

function report = csp_verify_source(varargin)
    opts = local_parse(varargin{:});
    p = csp_paths();

    %% load the checksum manifest
    checksumFile = fullfile(p.manifestsRoot, 'checksums.sha256.tsv');
    if ~isfile(checksumFile)
        error('csp_verify_source:noChecksums', ...
            'Checksum manifest not found: %s', checksumFile);
    end

    C = readtable(checksumFile, 'FileType', 'text', 'Delimiter', '\t', ...
        'TextType', 'char', 'VariableNamingRule', 'preserve');

    %% check presence, and optionally re-hash, every manifest entry
    nRows = height(C);
    present = false(nRows, 1);
    matches = true(nRows, 1);
    actual = repmat({''}, nRows, 1);

    fprintf('csp_verify_source: checking %d manifest entries...\n', nRows);
    for i = 1:nRows
        f = C.Path{i};
        % relative manifest paths are resolved against the data root
        if isempty(regexp(f, '^([A-Za-z]:|[\\/])', 'once'))
            f = fullfile(p.dataRoot, f);
        end
        present(i) = isfile(f);
        if present(i) && opts.hashes
            actual{i} = csp_hash_file(f);
            matches(i) = strcmpi(actual{i}, C.Hash{i});
        end
    end

    %% assemble the report
    report = struct();
    report.checked_hashes = opts.hashes;
    report.n_manifest_entries = nRows;
    report.missing_files = C(~present, :);
    if opts.hashes
        bad = present & ~matches;
        report.hash_mismatches = [C(bad, :), table(actual(bad), ...
            'VariableNames', {'ActualHash'})];
    else
        report.hash_mismatches = C([], :);
    end

    report.expected_missing = local_expected_missing();

    report.ok = isempty(report.missing_files) && isempty(report.hash_mismatches);

    if report.ok
        fprintf('csp_verify_source: OK (%d files present%s).\n', nRows, ...
            local_iif(opts.hashes, ', hashes match', ''));
    else
        fprintf(2, 'csp_verify_source: FAILED (%d missing, %d hash mismatches).\n', ...
            height(report.missing_files), height(report.hash_mismatches));
    end
end

%% LOCAL_PARSE Name/value options: 'hashes' (default false).
function opts = local_parse(varargin)
    opts = struct('hashes', false);
    opts = csp_parse_options(opts, 'csp_verify_source', varargin);
end

%% LOCAL_EXPECTED_MISSING The known-absent trials, from the registry.
function T = local_expected_missing()
    R = csp_recordings();
    recordingId = {}; conditionName = {}; trialNum = [];
    for i = 1:height(R)
        conds = R.conditions{i};
        for c = 1:numel(conds)
            spec = R.condition_spec{i}.(conds{c});
            for t = spec.trials_known_missing
                recordingId{end+1} = R.recording_id{i}; %#ok<AGROW>
                conditionName{end+1} = conds{c};        %#ok<AGROW>
                trialNum(end+1) = t;                    %#ok<AGROW>
            end
        end
    end
    T = table(recordingId', conditionName', trialNum', ...
        'VariableNames', {'recording_id', 'condition', 'trial'});
end

%% LOCAL_IIF Ternary helper: a if cond, else b.
function out = local_iif(cond, a, b)
    if cond; out = a; else; out = b; end
end

%% CSP_RUN_RELIABILITY_TABLE Reliability of every event-locked neuron, written into a reference-table copy.
%
%   report = csp_run_reliability_table()
%   report = csp_run_reliability_table('psth_run', runFolder, 'ref_table_path', file)
%
% Runs csp_run_reliability on every dataset of an existing legacy-mode PSTH run
% (no PSTH refit, no surrogate), writes the reliability and delta-FR columns into
% a copy of the newest reference table (csp_reliability_into_reference_table),
% and saves that copy as Ref_table_with_reliability.mat in csp_paths().tablesRoot.
% manuscript_figures/csp_fig3hi4c_reliability reads it.
%
% OPTIONS
%   'psth_run'        run folder holding data/psth (default: newest run whose
%                     manifest lists psth with psth_mode legacy_cleanup_v2)
%   'ref_table_path'  reference table to extend (default: the newest
%                     Ref_table_*.mat under runs/*/tables)
%
% OUTPUT (struct): psth_run, ref_table_path, out_path, n_datasets, n_neurons.
%
% Author: Charlotte Bichara

function report = csp_run_reliability_table(varargin)
    opts = csp_parse_options(struct('psth_run', '', 'ref_table_path', ''), ...
        'csp_run_reliability_table', varargin);

    %% locate the PSTH run and the reference table
    p = csp_paths();
    psthRun = char(opts.psth_run);
    if isempty(psthRun)
        psthRun = local_find_legacy_psth_run(p.runsRoot);
    end
    tablePath = char(opts.ref_table_path);
    if isempty(tablePath)
        files = dir(fullfile(char(p.runsRoot), '*', 'tables', 'Ref_table_*.mat'));
        [~, order] = sort([files.datenum], 'descend');
        tablePath = fullfile(files(order(1)).folder, files(order(1)).name);
    end
    fprintf('csp_run_reliability_table: PSTH from %s\n  table %s\n', psthRun, tablePath);

    %% reliability of every dataset, from its saved PSTH
    psthRoot = fullfile(psthRun, 'data', 'psth');
    d = dir(psthRoot);
    ids = {d([d.isdir]).name};
    ids = ids(~ismember(ids, {'.', '..'}));
    results = cell(1, numel(ids));
    for k = 1:numel(ids)
        sub = dir(fullfile(psthRoot, ids{k}));
        sub = {sub([sub.isdir]).name};
        sub = sub(~ismember(sub, {'.', '..'}));
        if numel(sub) ~= 1
            error('csp_run_reliability_table:ambiguousParams', ...
                '%s holds %d parameter run(s); expected exactly one.', ids{k}, numel(sub));
        end
        psth = csp_load_artifact(fullfile(psthRoot, ids{k}, sub{1}, 'results.mat'), ...
            csp_results_schema('psth'));
        results{k} = csp_run_reliability(ids{k}, psth, 'save', false);
    end

    %% write the columns into a copy of the reference table
    loaded = load(tablePath, 'No_SS_Cluster_ID_Table');
    T = csp_reliability_into_reference_table(loaded.No_SS_Cluster_ID_Table, results);
    No_SS_Cluster_ID_Table = T; %#ok<NASGU>
    if ~isfolder(p.tablesRoot)
        mkdir(p.tablesRoot);
    end
    outPath = fullfile(char(p.tablesRoot), 'Ref_table_with_reliability.mat');
    save(outPath, 'No_SS_Cluster_ID_Table');
    fprintf('csp_run_reliability_table: %d datasets -> %s\n', numel(ids), outPath);
    report = struct('psth_run', psthRun, 'ref_table_path', tablePath, 'out_path', outPath, ...
        'n_datasets', numel(ids), 'n_neurons', height(T));
end

%% LOCAL_FIND_LEGACY_PSTH_RUN Newest run whose manifest lists psth with psth_mode legacy_cleanup_v2.
function runDir = local_find_legacy_psth_run(runsRoot)
    entries = dir(char(runsRoot));
    names = {entries([entries.isdir]).name};
    names = names(~ismember(names, {'.', '..', 'group', 'diagnostic', 'TO DELETE'}));
    names = flip(sort(names)); % newest timestamp first
    for i = 1:numel(names)
        manifest = fullfile(char(runsRoot), names{i}, 'manifest.txt');
        if ~isfile(manifest)
            continue
        end
        text = fileread(manifest);
        tok = regexp(text, 'analyses:\s*(.*)', 'tokens', 'once');
        if ~isempty(tok) && any(strcmp(strsplit(tok{1}, {'+', ',', ' '}), 'psth')) ...
                && contains(text, 'psth_mode: legacy_cleanup_v2')
            runDir = fullfile(char(runsRoot), names{i});
            return
        end
    end
    error('csp_run_reliability_table:noRun', ...
        'No run under %s holds a legacy_cleanup_v2 PSTH.', char(runsRoot));
end

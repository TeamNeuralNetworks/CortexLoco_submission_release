%% CSP_RUN_PSTH_PLS_CORRELATION_BAR Fig. 5d bars: PSTH/PLS correlations from a run's saved comparisons.
%
%   report = csp_run_psth_pls_correlation_bar()
%   report = csp_run_psth_pls_correlation_bar('run_dir', runFolder)
%
% Loads every data/psth_pls_compare/<dataset>/<params>/results.mat of an onset
% run (default: newest run whose manifest lists psth_pls_compare), computes
% csp_psth_pls_correlations, writes psth_pls_correlations.tsv and draws the
% bar figure. Replaces script10_psth_pls_correlation_bar.m, whose values were
% typed in by hand.
%
% OPTIONS: 'run_dir', 'save' (default true), 'close' (default true), 'style'.
% OUTPUT: report.run_dir, report.table, report.table_path, report.figure_path.
%
% Author: Matilde Cordero-Erausquin

function report = csp_run_psth_pls_correlation_bar(varargin)
    opts = csp_parse_options(struct('run_dir', '', 'save', true, 'close', true, ...
        'style', csp_figure_style()), 'csp_run_psth_pls_correlation_bar', varargin);

    %% choose the run
    p = csp_paths();
    runDir = char(opts.run_dir);
    if isempty(runDir)
        runDir = local_find_run(p.runsRoot);
    end
    fprintf('csp_run_psth_pls_correlation_bar: reading %s\n', runDir);

    %% load every dataset's comparison
    root = fullfile(runDir, 'data', 'psth_pls_compare');
    d = dir(root);
    ids = {d([d.isdir]).name};
    ids = ids(~ismember(ids, {'.', '..'}));
    comparisons = cell(1, numel(ids));
    for k = 1:numel(ids)
        sub = dir(fullfile(root, ids{k}));
        sub = {sub([sub.isdir]).name};
        sub = sub(~ismember(sub, {'.', '..'}));
        if numel(sub) ~= 1
            error('csp_run_psth_pls_correlation_bar:ambiguousParams', ...
                '%s holds %d parameter run(s); expected exactly one.', ids{k}, numel(sub));
        end
        comparisons{k} = csp_load_artifact(fullfile(root, ids{k}, sub{1}, 'results.mat'), ...
            csp_results_schema('psth_pls_compare'));
    end

    %% statistics
    T = csp_psth_pls_correlations(comparisons);
    disp(T);
    report = struct('run_dir', runDir, 'table', T, 'table_path', '', 'figure_path', '');

    %% write and draw
    if opts.save
        if ~isfolder(p.tablesRoot)
            mkdir(p.tablesRoot);
        end
        report.table_path = fullfile(char(p.tablesRoot), 'psth_pls_correlations.tsv');
        writetable(T, report.table_path, 'FileType', 'text', 'Delimiter', '\t');
        fh = csp_fig_psth_pls_correlation_bar(T, opts.style);
        report.figure_path = csp_save_figure(fh, 'fig05d_psth_pls_correlation_bar', ...
            'subdir', 'group', 'style', opts.style);
        if opts.close
            close(fh);
        end
    end
end

%% LOCAL_FIND_RUN Newest run whose manifest lists psth_pls_compare.
function runDir = local_find_run(runsRoot)
    entries = dir(char(runsRoot));
    names = {entries([entries.isdir]).name};
    names = names(~ismember(names, {'.', '..', 'group', 'diagnostic', 'TO DELETE'}));
    names = flip(sort(names)); % newest timestamp first
    for i = 1:numel(names)
        manifest = fullfile(char(runsRoot), names{i}, 'manifest.txt');
        if ~isfile(manifest)
            continue
        end
        tok = regexp(fileread(manifest), 'analyses:\s*(.*)', 'tokens', 'once');
        if ~isempty(tok) && any(contains(strsplit(tok{1}, {'+', ',', ' '}), 'psth_pls_compare'))
            runDir = fullfile(char(runsRoot), names{i});
            return
        end
    end
    error('csp_run_psth_pls_correlation_bar:noRun', ...
        'No run under %s lists psth_pls_compare.', char(runsRoot));
end

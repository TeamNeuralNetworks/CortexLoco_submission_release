%% CSP_RUN_KERNEL_PLS_AGREEMENT Is the most specifically encoded channel also the preferred one? Tables and figure.
%
%   report = csp_run_kernel_pls_agreement()
%   report = csp_run_kernel_pls_agreement('ref_table_path', path)
%
% Reads a reference table carrying both the event-kernel columns
% (onset_residuals_*) and the onset PLS columns (PLS2_onset_*), hands it to
% csp_kernel_pls_agreement, writes the three tables below into
% csp_paths().tablesRoot, and draws csp_fig_kernel_pls_agreement into the
% 'group' figures subfolder. Inside a batch both resolve to the running run's
% own folders.
%
% Called by csp_run_analysis_set after any call that ran 'event_kernel', on
% that call's own reference-table snapshot. Every snapshot carries forward the
% newest columns of every earlier run, so it also holds the onset PLS columns
% of the most recent onset sweep -- the same inheritance
% csp_run_kinematic_onset_correlation relies on. With no onset PLS in that
% history there is nothing to compare, and csp_kernel_pls_agreement errors with
% csp_kernel_pls_agreement:missingColumns, which the batch treats as a skip.
%
%   kernel_pls_agreement_summary.tsv    one row per scope (pooled, runway, ladder)
%   kernel_pls_agreement_confusion.tsv  long form: scope, most_specific, preferred, count
%   kernel_pls_agreement_neurons.tsv    one row per neuron both models ran on
%
% OPTIONS
%   'ref_table_path'    Ref_table_*.mat to read. Default '' reads the newest one
%                       in csp_paths().tablesRoot, i.e. the running run's own
%   'kernel_prefix'     default 'onset_residuals'
%   'preferred_prefix'  default 'PLS2_onset'
%   'save_tables'       write the three tables (default true)
%   'render'            draw and save the figure (default true)
%   'close'             close the figure after saving (default true)
%   'style'             csp_figure_style() struct (default csp_figure_style())
%
% OUTPUT (report struct)
%   summary, pairs, confusion   csp_kernel_pls_agreement's outputs
%   ref_table_path              the reference table read
%   table_paths                 struct with fields summary/confusion/neurons,
%                               each a written path or '' when not written
%   figure_path                 the saved figure, '' when not drawn
%
% Author: Antoine Valera

function report = csp_run_kernel_pls_agreement(varargin)
    opts = csp_parse_options(struct('ref_table_path', '', ...
        'kernel_prefix', 'onset_residuals', 'preferred_prefix', 'PLS2_onset', ...
        'save_tables', true, 'render', true, 'close', true, 'style', csp_figure_style()), ...
        'csp_run_kernel_pls_agreement', varargin);

    %% locate and load the reference table
    p = csp_paths();
    tablePath = local_resolve_ref_table(p.tablesRoot, opts.ref_table_path);
    loaded = load(tablePath, 'No_SS_Cluster_ID_Table');
    refTable = loaded.No_SS_Cluster_ID_Table;
    fprintf('csp_run_kernel_pls_agreement: reading %s\n', tablePath);

    %% compare the two channel choices
    [summary, pairs, confusion] = csp_kernel_pls_agreement(refTable, ...
        'kernel_prefix', opts.kernel_prefix, 'preferred_prefix', opts.preferred_prefix);
    report = struct('summary', summary, 'pairs', pairs, 'confusion', confusion, ...
        'ref_table_path', tablePath, ...
        'table_paths', struct('summary', '', 'confusion', '', 'neurons', ''), ...
        'figure_path', '');

    %% write the numbers, independent of whether the figure is drawn
    if opts.save_tables
        report.table_paths = local_write_tables(p.tablesRoot, summary, pairs, confusion);
    end

    %% draw
    if opts.render
        fh = csp_fig_kernel_pls_agreement(summary, confusion, opts.style);
        report.figure_path = csp_save_figure(fh, 'fig05s2e_kernel_pls_preferred_agreement', ...
            'subdir', 'group', 'style', opts.style);
        if opts.close
            close(fh);
        end
    end
end

%% LOCAL_RESOLVE_REF_TABLE The explicit reference table, or the newest one in this run's tables folder.
function tablePath = local_resolve_ref_table(tablesRoot, requestedPath)
    if ~isempty(requestedPath)
        tablePath = char(requestedPath);
        if ~isfile(tablePath)
            error('csp_run_kernel_pls_agreement:refTableNotFound', ...
                'Reference table not found: %s', tablePath);
        end
        return
    end
    copies = dir(fullfile(char(tablesRoot), 'Ref_table_*.mat'));
    if isempty(copies)
        error('csp_run_kernel_pls_agreement:noRefTable', ...
            ['No Ref_table_*.mat in %s. Pass ''ref_table_path'', or run the onset and ' ...
             'event-kernel analyses first.'], char(tablesRoot));
    end
    [~, newest] = max([copies.datenum]);
    tablePath = fullfile(copies(newest).folder, copies(newest).name);
end

%% LOCAL_WRITE_TABLES The summary, the confusion counts in long form, and the per-neuron rows.
function paths = local_write_tables(tablesRoot, summary, pairs, confusion)
    root = char(tablesRoot);
    if ~isfolder(root)
        mkdir(root);
    end

    % Long form: one row per (scope, most specific, preferred) cell, so every
    % matrix, including its empty cells, can be rebuilt with a pivot.
    scope = {}; mostSpecific = {}; preferred = {}; count = [];
    for s = 1:numel(confusion)
        labels = confusion(s).labels;
        for i = 1:numel(labels)
            for j = 1:numel(labels)
                scope{end+1, 1} = confusion(s).scope; %#ok<AGROW>
                mostSpecific{end+1, 1} = labels{i}; %#ok<AGROW>
                preferred{end+1, 1} = labels{j}; %#ok<AGROW>
                count(end+1, 1) = confusion(s).counts(i, j); %#ok<AGROW>
            end
        end
    end
    longConfusion = table(scope, mostSpecific, preferred, count, ...
        'VariableNames', {'scope', 'most_specific', 'preferred', 'count'});

    paths = struct( ...
        'summary', fullfile(root, 'kernel_pls_agreement_summary.tsv'), ...
        'confusion', fullfile(root, 'kernel_pls_agreement_confusion.tsv'), ...
        'neurons', fullfile(root, 'kernel_pls_agreement_neurons.tsv'));
    writetable(summary, paths.summary, 'FileType', 'text', 'Delimiter', '\t');
    writetable(longConfusion, paths.confusion, 'FileType', 'text', 'Delimiter', '\t');
    writetable(pairs, paths.neurons, 'FileType', 'text', 'Delimiter', '\t');
    fprintf('csp_run_kernel_pls_agreement: %d neurons compared -> %s\n', ...
        summary.n_compared(strcmp(summary.scope, 'pooled')), root);
end

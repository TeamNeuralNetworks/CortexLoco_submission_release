%% CSP_RUN_PEAK_LAG_SUMMARY Peak-lag lollipops, densities, anticipation counts and dispersion tests.
%
%   out = csp_run_peak_lag_summary('ref_table_path', '<...>/Ref_table_<stamp>.mat')
%   out = csp_run_peak_lag_summary('ref_table', T, 'optotagged_only', true)
%   out = csp_run_peak_lag_summary('ref_table', T, 'draw', false, 'save', false)
%
% Reads one reference table (a Ref_table_*.mat written by a run, or a table you
% already loaded), computes the numbers with csp_peak_lag_summary and draws the
% manuscript's peak-lag panels from them: the per-neuron lollipop, the lag against
% reliability and against delta FR (per neuron and per event), and the lag density
% per event. The three tables are written next to the other exported tables.
%
% The reliability and delta-FR panels need the columns csp_run_reliability fills
% (see csp_reliability_into_reference_table); without them those panels are
% skipped with a note.
%
% OPTIONS
%   'ref_table_path'   Ref_table_*.mat to read (variable No_SS_Cluster_ID_Table)
%   'ref_table'        an already-loaded table (wins over the path)
%   'optotagged_only'  restrict to optotagged neurons (default false)
%   'best_event_rule'  'threshold' (default) | 'lag_quirk', see csp_peak_lag_summary
%   'draw'             draw and save the figures (default true)
%   'save'             write the three TSV tables (default true)
%   'style'            csp_figure_style() struct
%   'close'            close each figure after saving (default true)
%
% Author: Charlotte Bichara

function out = csp_run_peak_lag_summary(varargin)
    opts = csp_parse_options(struct('ref_table_path', '', 'ref_table', [], ...
        'optotagged_only', false, 'best_event_rule', 'threshold', 'draw', true, ...
        'save', true, 'style', csp_figure_style(), 'close', true), ...
        'csp_run_peak_lag_summary', varargin);

    %% load the reference table
    if istable(opts.ref_table)
        refTable = opts.ref_table;
    elseif ~isempty(opts.ref_table_path)
        loaded = load(opts.ref_table_path, 'No_SS_Cluster_ID_Table');
        refTable = loaded.No_SS_Cluster_ID_Table;
    else
        error('csp_run_peak_lag_summary:noTable', ...
            'Pass ''ref_table_path'' (a Ref_table_*.mat) or ''ref_table'' (a table).');
    end

    %% numbers
    suffix = '';
    if opts.optotagged_only
        suffix = '_optotagged';
    end
    out = csp_peak_lag_summary(refTable, 'optotagged_only', opts.optotagged_only, ...
        'best_event_rule', opts.best_event_rule);
    local_print(out);

    %% tables
    if opts.save
        p = csp_paths();
        tableDir = fullfile(p.tablesRoot, 'peak_lag');
        if ~isfolder(tableDir); mkdir(tableDir); end
        writetable(local_flat(out.neurons), fullfile(tableDir, ['peak_lag_neurons' suffix '.tsv']), ...
            'FileType', 'text', 'Delimiter', '\t');
        writetable(out.anticipatory, fullfile(tableDir, ['peak_lag_anticipatory' suffix '.tsv']), ...
            'FileType', 'text', 'Delimiter', '\t');
        writetable(out.dispersion, fullfile(tableDir, ['peak_lag_dispersion' suffix '.tsv']), ...
            'FileType', 'text', 'Delimiter', '\t');
    end

    %% figures
    if ~opts.draw
        return
    end
    hasValues = any(isfinite(out.neurons.reliability)) && any(isfinite(out.neurons.delta_fr));
    figs = {'peak_lag_lollipop', @() csp_fig_peak_lag_lollipop(out, opts.style); ...
            'peak_lag_density', @() csp_fig_peak_lag_density(out, opts.style)};
    if hasValues
        figs = [figs; { ...
            'peak_lag_vs_reliability', @() csp_fig_peak_lag_vs_value(out, opts.style, 'value', 'reliability'); ...
            'peak_lag_vs_delta_fr', @() csp_fig_peak_lag_vs_value(out, opts.style, 'value', 'delta_fr'); ...
            'peak_lag_vs_reliability_events', @() csp_fig_peak_lag_vs_value(out, opts.style, 'value', 'reliability', 'mode', 'events'); ...
            'peak_lag_vs_delta_fr_events', @() csp_fig_peak_lag_vs_value(out, opts.style, 'value', 'delta_fr', 'mode', 'events')}];
    else
        fprintf('csp_run_peak_lag_summary: no reliability / delta FR columns, panels skipped.\n');
    end
    for i = 1:size(figs, 1)
        fig = figs{i, 2}();
        csp_save_figure(fig, [figs{i, 1} suffix], 'subdir', 'group', 'style', opts.style);
        if opts.close
            close(fig);
        end
    end
end

%% LOCAL_FLAT Neuron table with its 1 x 4 matrices spread over named columns, for a TSV.
function T = local_flat(N)
    T = removevars(N, {'lag_ms', 'sig', 'is_best'});
    names = {'R_swing', 'R_stance', 'L_swing', 'L_stance'};
    for k = 1:4
        T.(['lag_' names{k}]) = N.lag_ms(:, k);
        T.(['sig_' names{k}]) = N.sig(:, k);
    end
end

%% LOCAL_PRINT The numbers a reader quotes, on the console.
function local_print(out)
    fprintf('\nANTICIPATION, RIGHT LIMB (best right event, lag < 0)\n');
    disp(out.anticipatory);
    fprintf('DISPERSION OF BEST-EVENT LAGS, %s vs %s\n', out.behaviours{1}, out.behaviours{2});
    disp(out.dispersion);
end

%% CSP_RUN_PHASE_COMPARISON Runway-vs-ladder phase-locking and stride-modulation statistics, printed and exported.
%
%   out = csp_run_phase_comparison()
%   out = csp_run_phase_comparison('ref_table', T, 'save', false)
%
% Reads the manuscript's frozen reference table and frozen phase-binned firing-rate
% maps (csp_params_phase_compare), computes the comparisons with
% csp_phase_comparison and writes five tables next to the other exported tables:
% the per-neuron rows, the group sizes, the Venn regions, the chi-square, amplitude
% and circular tests, then draws the phase panels from those numbers:
% z-scored and grouped phase heatmaps, stride modulation, share of phase-locked
% neurons, locking amplitude, Venn diagram of the three neuron sets, polar plots,
% and the comparison of the neurons recorded in both tasks (paired heatmaps and
% preferred-phase shift).
%
% The red transition line of the heatmaps and polar plots is the peak of the frozen
% warping reference step (csp_params_phase_dtw), as a fraction of the cycle. The
% manuscript script halves the index of the resampled reference once more in two of
% its panels; the position used here is the peak of the reference itself. Figures
% are saved under figures/group/.
%
% OPTIONS
%   'params'     csp_params_phase_compare() struct (default)
%   'ref_table'  an already-loaded table (wins over params.ref_table_file)
%   'save'       write the TSV tables (default true)
%   'draw'       draw and save the figures (default true)
%   'style'      csp_figure_style() struct
%   'close'      close each figure after saving (default true)
%
% Author: Charlotte Bichara

function out = csp_run_phase_comparison(varargin)
    opts = csp_parse_options(struct('params', csp_params_phase_compare(), ...
        'ref_table', [], 'save', true, 'draw', true, 'style', csp_figure_style(), ...
        'close', true), 'csp_run_phase_comparison', varargin);
    params = opts.params;

    %% load the frozen reference table and maps
    if istable(opts.ref_table)
        refTable = opts.ref_table;
    else
        refTable = csp_load_reference_table(params.ref_table_file);
    end
    matrices = csp_load_phase_matrices(params);

    %% numbers
    out = csp_phase_comparison(refTable, matrices, params);
    local_print(out);

    %% tables
    if opts.save
        p = csp_paths();
        tableDir = fullfile(p.tablesRoot, 'phase_compare');
        if ~isfolder(tableDir); mkdir(tableDir); end
        local_write(out.neurons, fullfile(tableDir, 'phase_compare_neurons.tsv'));
        local_write(out.counts, fullfile(tableDir, 'phase_compare_counts.tsv'));
        local_write(out.venn, fullfile(tableDir, 'phase_compare_venn.tsv'));
        local_write(out.proportions, fullfile(tableDir, 'phase_compare_proportions.tsv'));
        local_write(out.paired.neurons, fullfile(tableDir, 'phase_compare_paired_neurons.tsv'));
        local_write(out.paired.counts, fullfile(tableDir, 'phase_compare_paired_counts.tsv'));
        local_write(out.paired.summary, fullfile(tableDir, 'phase_compare_paired_summary.tsv'));
        local_write(out.paired.flows, fullfile(tableDir, 'phase_compare_paired_flows.tsv'));
        tests = local_tests(out);
        local_write(tests, fullfile(tableDir, 'phase_compare_tests.tsv'));
    end

    %% figures
    if ~opts.draw
        return
    end
    transition = local_transition();
    style = opts.style;
    figs = {'phase_z_heatmap',      @() csp_fig_phase_z_heatmap(out, transition, style); ...
            'phase_groups_heatmap', @() csp_fig_phase_groups_heatmap(out, transition, style); ...
            'phase_modulation',     @() csp_fig_phase_modulation(out, style); ...
            'phase_proportions',    @() csp_fig_phase_proportions(out, style); ...
            'phase_amplitude',      @() csp_fig_phase_amplitude(out, style); ...
            'phase_venn',           @() csp_fig_phase_venn(out, style); ...
            'phase_polar',          @() csp_fig_phase_polar(out, transition, style); ...
            'phase_paired_heatmaps', @() csp_fig_phase_paired_heatmaps(out, transition, style); ...
            'phase_paired_shift',   @() csp_fig_phase_paired_shift(out, style); ...
            'sankey_phase_all',     @() csp_fig_paired_sankey(out, style, 'measure', 'phase', 'population', 'all'); ...
            'sankey_event_all',     @() csp_fig_paired_sankey(out, style, 'measure', 'event', 'population', 'all'); ...
            'sankey_phase_optotagged', @() csp_fig_paired_sankey(out, style, 'measure', 'phase', 'population', 'optotagged'); ...
            'sankey_event_optotagged', @() csp_fig_paired_sankey(out, style, 'measure', 'event', 'population', 'optotagged')};
    for i = 1:size(figs, 1)
        fig = figs{i, 2}();
        csp_save_figure(fig, figs{i, 1}, 'subdir', 'group', 'style', style);
        if opts.close
            close(fig);
        end
    end
end

%% LOCAL_TRANSITION Peak of the frozen warping reference step of each task, as a fraction of the cycle.
function transition = local_transition()
    dtw = csp_params_phase_dtw();
    transition = struct();
    names = {'runway', 'ladder'};
    for c = 1:2
        % the reference step is one cycle sampled on its own grid
        refStep = csp_load_dtw_reference(dtw, c);
        [~, at] = max(refStep);
        transition.(names{c}) = at / numel(refStep);
    end
end

%% LOCAL_WRITE Write one table as a tab-separated file.
function local_write(T, file)
    writetable(T, file, 'FileType', 'text', 'Delimiter', '\t');
end

%% LOCAL_TESTS Amplitude and circular tests as one name / value table.
function T = local_tests(out)
    a = out.amplitude;
    c = out.circular;
    name = {'amplitude_t'; 'amplitude_df'; 'amplitude_p_ttest'; 'amplitude_p_ks_ladder'; ...
            'circular_P'; 'circular_p'; 'circular_mean_deg_runway'; 'circular_R_runway'; ...
            'circular_mean_deg_ladder'; 'circular_R_ladder'};
    value = [a.t; a.df; a.p_ttest; a.p_ks_ladder_normality; c.statistic_P; c.p_value; ...
             c.per_task.mean_phase_deg(1); c.per_task.R(1); c.per_task.mean_phase_deg(2); c.per_task.R(2)];
    T = table(name, value);
end

%% LOCAL_PRINT The numbers a reader quotes, on the console.
function local_print(out)
    fprintf('\nGROUP SIZES\n');
    disp(out.counts);
    fprintf('STRIDE / PHASE / EVENT LOCKED (exclusive regions)\n');
    disp(out.venn);
    fprintf('PHASE-LOCKED SHARE, RUNWAY vs LADDER (chi-square)\n');
    disp(out.proportions);
    fprintf('LOCKING AMPLITUDE OF PHASE-LOCKED NEURONS (t-test)\n');
    disp(out.amplitude);
    fprintf('PREFERRED PHASE OF PHASE-LOCKED NEURONS\n');
    disp(out.circular.per_task);
    fprintf('%s: P = %.3f, p = %.4f\n', out.circular.test, out.circular.statistic_P, out.circular.p_value);
    if out.circular.small_sample
        fprintf('  a group has fewer than 10 phases: the test is not applicable.\n');
    end
    fprintf('NEURONS RECORDED IN BOTH TASKS\n');
    disp(out.paired.counts);
    fprintf('PREFERRED-PHASE SHIFT, LADDER MINUS RUNWAY (share above %d deg)\n', out.paired.shift_threshold_deg);
    disp(out.paired.summary);
    fprintf('RUNWAY-TO-LADDER FLOWS OF PHASE AND EVENT LOCKING (Sankey counts)\n');
    disp(out.paired.flows);
end

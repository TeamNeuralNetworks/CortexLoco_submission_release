%% CSP_RUN_STEP_DURATION_VARIABILITY Fig. 1f: step-duration variability on runway and ladder.
%
%   report = csp_run_step_duration_variability()
%   report = csp_run_step_duration_variability('save', false)
%
% Reads the full-step traces of every Dataset (ds.cleanup_v2_legacy.step_traces),
% takes each step's duration (samples / sampling rate of the legacy time axis),
% groups the recordings by task and summarises them with
% csp_step_duration_variability. Writes the pooled-density and per-recording
% scatter figures and tables/step_duration_variability.tsv (one row per task:
% n, mean, SD raw, SD centred, MAD, IQR).
%
% OPTIONS
%   'min_steps'  recordings with fewer steps are left out of the pool (default 4)
%   'save'       write figures and table (default true)
%   'style'      csp_figure_style() struct
%
% Author: Charlotte Bichara

function report = csp_run_step_duration_variability(varargin)
    opts = csp_parse_options(struct('min_steps', 4, 'save', true, ...
        'style', csp_figure_style()), 'csp_run_step_duration_variability', varargin);

    %% step durations of every recording, split by task
    registry = csp_list_datasets();
    taskNames = {'runway', 'ladder'};
    durations = {{}, {}};
    ids = {{}, {}};
    for i = 1:height(registry)
        ds = csp_load_dataset(registry.dataset_id{i});
        traces = ds.cleanup_v2_legacy.step_traces;
        d = zeros(numel(traces), 1);
        for s = 1:numel(traces)
            t = traces(s).time(:);
            d(s) = numel(t) * median(diff(t));   % samples x sampling interval
        end
        k = 1 + strcmpi(ds.condition, 'ladder');
        durations{k}{end+1} = d;
        ids{k}{end+1} = ds.dataset_id;
    end

    %% summarise each task
    variability = cell(1, 2);
    rows = cell(2, 7);
    for k = 1:2
        variability{k} = csp_step_duration_variability(durations{k}, 'min_steps', opts.min_steps);
        v = variability{k};
        rows(k, :) = {taskNames{k}, v.n, v.mean, v.sd_raw, v.sd, v.mad, v.iqr};
        fprintf('%-7s n = %5d steps | mean = %.4f s | SD raw = %.4f | SD centred = %.4f | MAD = %.4f | IQR = %.4f\n', ...
            rows{k, :});
    end
    summary = cell2table(rows, 'VariableNames', ...
        {'task', 'n_steps', 'mean_s', 'sd_raw_s', 'sd_centered_s', 'mad_s', 'iqr_s'});
    report = struct('variability', {variability}, 'summary', summary, ...
        'dataset_ids', {ids}, 'figure_paths', {{}});

    %% figures and table
    if opts.save
        paths = csp_paths();
        tblDir = paths.tablesRoot;
        if ~isfolder(tblDir); mkdir(tblDir); end
        writetable(summary, fullfile(tblDir, 'step_duration_variability.tsv'), ...
            'FileType', 'text', 'Delimiter', '\t');
        views = {'kde', 'scatter'};
        for j = 1:2
            fh = csp_fig_step_duration_variability(variability, opts.style, ...
                'view', views{j}, 'names', {'Runway', 'Ladder'});
            report.figure_paths{end+1} = csp_save_figure(fh, ...
                sprintf('fig01f_step_duration_%s', views{j}), 'subdir', 'group', 'style', opts.style);
            close(fh);
        end
    end
end

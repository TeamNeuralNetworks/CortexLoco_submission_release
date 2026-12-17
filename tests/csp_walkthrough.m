%% CSP_WALKTHROUGH Run every step of docs/USAGE.md in order.
%
%   csp_walkthrough()                              % one dataset, figures shown
%   csp_walkthrough('dataset', 'm0031_s02_ladder') % a deliberately hard case
%   csp_walkthrough('pause', true)                 % keypress between steps
%   csp_walkthrough('group', true)                 % + the multi-animal comparison
%   csp_walkthrough('close', true)                 % for -batch runs
%
% A smoke test with eyes on it: every step prints what it produced, so a
% surprise is recognisable without knowing the expected numbers by heart.
% Nothing is saved -- every analysis runs with 'save', false -- so this cannot
% pollute results/.
%
% Run it after any change to the pipeline, and after moving the data root.
%
% Author: Charlotte Bichara, Antoine Valera

function csp_walkthrough(varargin)
    opts = local_parse(varargin{:});
    D = opts.dataset;

    fprintf('\n%s\n  csp_walkthrough -- %s\n%s\n', repmat('=',1,70), D, repmat('=',1,70));
    totalTimer = tic;

    %% step 0: wiring
    local_step(0, 'Wiring: registry and layer invariants', opts);
    csp_test_registry();
    csp_test_layer_invariants();

    %% step 1: load the dataset
    local_step(1, 'Load the dataset', opts);
    ds = csp_load_dataset(D);
    fprintf(['  %d bins @ %g Hz: %d behaviour + %d neural context; ' ...
        '%d neurons, %d signal channels\n'], ...
        numel(ds.time), ds.sr, nnz(ds.segment_id > 0), ...
        nnz(ds.ephys_segment_id > 0 & ds.segment_id == 0), ...
        numel(ds.cluster_ids), numel(ds.signal_names));
    fprintf('  trials requested %s\n', mat2str(ds.trials_requested));
    fprintf('  trials used      %s\n', mat2str(ds.trials_used));
    fprintf('  trials missing   %s   no steps %s\n', ...
        mat2str(ds.trials_missing), mat2str(ds.trials_no_steps));
    fprintf('  events per channel: %s  (%s)\n', ...
        mat2str(sum(ds.event_matrix > 0, 1)), strjoin(ds.event_names, ', '));
    fprintf('  provenance: %s%s, built %s\n', ds.provenance.code_sha(1:min(8,end)), ...
        local_dirty(ds.provenance), ds.provenance.created);

    %% step 2: plot one behaviour
    local_step(2, 'Plot one behaviour', opts);
    csp_behaviour(D, 'left_foot_x_norm', 'render', true);
    local_flush(opts);

    %% step 3: plot several, then exercise the naming grammar
    local_step(3, 'Plot several, then exercise the naming grammar', opts);
    beh = csp_behaviour(D, {'left_foot_x_norm', 'right_foot_x_norm', 'R swing', 'L swing'});
    csp_plot_behaviour(beh);
    local_flush(opts);

    specs = {'left_ankle_*_norm', 'left_ankle_*_norm[angle]', ...
             'left_foot_x_norm[velocity]', '**[angle]', '**'};
    for i = 1:numel(specs)
        b = csp_behaviour(D, specs{i});
        fprintf('  %-28s -> %2d channel(s)   %s\n', specs{i}, size(b.targets, 2), ...
            local_first_label(b));
    end

    %% step 4: stick chart
    local_step(4, 'Stick chart', opts);
    % One crossing, one leg, sagittal: the clearest single view of a stride.
    csp_plot_stick_diagram(D, 'crossing', 1, 'legs', 'right', 'view', 'xz');
    local_flush(opts);
    csp_plot_stick_diagram(D, 'crossing', 1:3, 'legs', 'right');
    local_flush(opts);

    %% step 5: rasters
    local_step(5, 'Rasters', opts);
    csp_plot_raster(D);
    local_flush(opts);
    csp_plot_raster(D, 'show_rate', true, 'events', true);
    local_flush(opts);
    csp_plot_raster(D, 'max_neurons', 10, 'xlim', [0 15]);
    local_flush(opts);

    %% step 6: steps -- the check that matters most
    local_step(6, 'Steps -- the check that matters most', opts);
    csp_plot_steps(D);
    local_flush(opts);
    csp_plot_steps(D, 'xlim', [0 15]);
    local_flush(opts);
    fprintf('  Count the onsets against the foot trace. Everything downstream is\n');
    fprintf('  locked to these events, so a doubled or missed step propagates.\n');

    %% step 7: which event, not just which delay
    local_step(7, 'Event-kernel variance partition', opts);
    kernelResults = csp_run_event_kernel(D, ...
        'params', csp_params_event_kernel('n_shuffle', 0), 'save', false);
    csp_show(kernelResults, 'only', 'fig05s2a_kernel_variance_partition');
    local_flush(opts);
    fprintf(['  All four step channels predict each neuron in ONE fit, each with its\n' ...
             '  own kernel, so the fixed gait order is accounted for inside the model\n' ...
             '  instead of being subtracted out of a regressor beforehand.\n']);
    fprintf(['  Coloured bar = variance only that channel explains. Grey = what the\n' ...
             '  four explain jointly and none owns. Median shared fraction here: %.0f%%.\n'], ...
        100 * median(kernelResults.shared_fraction, 'omitnan'));
    fprintf(['  A grey-dominated bar is a result, not a failed fit: at this gait\n' ...
             '  regularity that neuron cannot be attributed to one event.\n']);

    %% step 8: PSTH
    local_step(8, 'PSTH', opts);
    % A small null, not none: psth_z is normalised against the surrogates, so with
    % n_shuffle = 0 the z-scores are NaN and step 11's comparison cannot run at
    % all. Twenty is enough to normalise and costs a few seconds; a real run wants
    % the parameter default.
    psth = csp_run_psth(D, 'params', ...
        csp_params_psth('n_shuffle', 20), 'save', false);
    fprintf('  psth %s (neurons x events x bins), window %g..%g ms\n', ...
        mat2str(size(psth.psth)), psth.time_ms(1), psth.time_ms(end));
    fprintf('  onsets per event: %s\n', mat2str(psth.n_events));
    [peakZ, peakBin] = max(abs(psth.psth_z), [], 3, 'omitnan');
    fprintf('  strongest |z| = %.1f at %+.0f ms\n', ...
        max(peakZ, [], 'all'), psth.time_ms(peakBin(find(peakZ == max(peakZ,[],'all'), 1))));

    %% step 9: PLS
    local_step(9, 'PLS', opts);
    pls = csp_run_pls(D, 'params', csp_params_pls('n_shuffle', 0), 'save', false);
    fprintf('  population EV   zero %+.3f | optimal %+.3f | all %+.3f\n', ...
        mean(pls.population.zero_lag_ev, 'omitnan'), ...
        mean(pls.population.optimal_lag_ev, 'omitnan'), ...
        mean(pls.population.all_lag_ev, 'omitnan'));
    local_report_ev_sanity(pls, ds);

    %% step 10: phase
    local_step(10, 'Phase', opts);
    phase = csp_run_phase_dtw(D, 'params', csp_params_phase_dtw('n_shuffle', 200), 'save', false);
    fprintf('  %d cycles, duration CV %.2f, %d neurons phase locked (p<0.05)\n', ...
        phase.n_cycles, phase.cycle_duration_cv, sum(phase.phase_locked));
    fprintf(['  A high locking value on a sparse neuron is usually a handful of\n' ...
             '  strides, not a tuning: read it with its spike count.\n']);

    %% step 11: compare the analyses
    local_step(11, 'Compare the analyses', opts);
    comparison = csp_compare_psth_pls(pls, psth);
    fprintf('  %d neurons x %d behaviours matched by cluster_id\n', ...
        numel(comparison.cluster_ids), numel(comparison.behaviours));
    csp_fig_psth_pls_compare(comparison);
    local_flush(opts);

    %% step 12: compare neurons across tasks
    local_step(12, 'Compare neurons across tasks', opts);
    local_cross_task(opts);

    %% step 13: group summary
    local_step(13, 'Group summary', opts);
    if opts.group
        local_group_comparison(opts);
    else
        [~, L] = csp_run_pls(D, 'params', csp_params_pls('n_shuffle', 0), 'save', false);
        peaks = L(L.is_peak & L.is_preferred, :);
        fprintf('  %d neurons, one preferred peak each\n', height(peaks));
        disp(local_lag_summary(peaks, 'behaviour', {'median', 'mean'}));
        fprintf('  lead %d | follow %d | simultaneous %d\n', ...
            sum(peaks.lag_ms < 0), sum(peaks.lag_ms > 0), sum(peaks.lag_ms == 0));
        fprintf('\n  Pass ''group'', true to pool across every runway dataset.\n');
    end

    fprintf('\n%s\n  walkthrough complete in %.0f s\n%s\n\n', ...
        repmat('=',1,70), toc(totalTimer), repmat('=',1,70));
end

%% LOCAL_PARSE Name/value options: dataset, pause, group, close.
function opts = local_parse(varargin)
    opts = struct('dataset', 'm0023_s01_runway', 'pause', false, ...
        'group', false, 'close', false);
    opts = csp_parse_options(opts, 'csp_walkthrough', varargin);
end

%% LOCAL_CROSS_TASK Pair a recording's neurons between its two conditions.
% Only recordings whose runway and ladder sessions are the SAME session share
% cluster ids, so the pair has to be found rather than assumed.
function local_cross_task(opts)
    T = csp_list_datasets();
    [~, ~, groupOf] = unique(T.recording_id, 'stable');
    counts = accumarray(groupOf, 1);
    pairable = find(counts >= 2, 1);
    if isempty(pairable)
        fprintf('  No recording has two conditions under one session; nothing to pair.\n');
        return
    end
    ids = T.dataset_id(groupOf == pairable);

    fprintf('  %s vs %s (n_shuffle = 50 for speed)\n', ids{1}, ids{2});
    p = csp_params_pls('n_shuffle', 50);
    A = csp_run_pls(ids{1}, 'params', p, 'save', false);
    B = csp_run_pls(ids{2}, 'params', p, 'save', false);

    % 'raw' rather than the default FWER: at 50 shuffles on a handful of neurons the
    % corrected test admits almost nobody, and an empty panel teaches nothing here.
    comparison = csp_compare_datasets({A, B}, 'correction', 'raw');
    csp_fig_dataset_compare(comparison);
    local_flush(opts);
    fprintf(['  Filled markers on the identity line = the neuron kept its lag when\n' ...
             '  the task changed. Uncorrected p, so this is a look, not a result.\n']);
end

%% LOCAL_STEP Print a step header, pausing first if requested.
function local_step(n, title, opts)
    if opts.pause && n > 0
        fprintf('\n  [press any key]\n');
        pause
    end
    fprintf('\n--- %d. %s %s\n', n, title, repmat('-', 1, max(0, 56 - numel(title))));
end

%% LOCAL_FLUSH Close figures when scripted. MATLAB -batch can crash once a few
% dozen invisible figures accumulate, so a scripted run must not hoard them.
function local_flush(opts)
    if opts.close
        close all force
    else
        drawnow
    end
end

%% LOCAL_DIRTY ' (dirty tree)' when the code that built the dataset had uncommitted changes.
function s = local_dirty(prov)
    if isfield(prov, 'code_dirty') && prov.code_dirty
        s = ' (dirty tree)';
    else
        s = '';
    end
end

%% LOCAL_FIRST_LABEL The first (or only) resolved channel label, for a compact status line.
function s = local_first_label(b)
    if isempty(b.target_labels)
        s = '';
    elseif isscalar(b.target_labels)
        s = b.target_labels{1};
    else
        s = sprintf('%s, ...', b.target_labels{1});
    end
end

%% LOCAL_REPORT_EV_SANITY Flag the two conditions that make EV hard to read.
function local_report_ev_sanity(pls, ds)
    zeroEv = mean(pls.population.zero_lag_ev, 'omitnan');
    optEv  = mean(pls.population.optimal_lag_ev, 'omitnan');
    allEv  = mean(pls.population.all_lag_ev, 'omitnan');

    if optEv > zeroEv
        fprintf('  zero < optimal: temporal delay carries information, as expected.\n');
    else
        fprintf(2, '  optimal is NOT above zero-lag -- little delay structure here.\n');
    end

    nTrials = numel(unique(ds.trial_id(ds.trial_id > 0)));
    nPred = numel(pls.cluster_ids) * numel(pls.lags_ms);
    if allEv < optEv
        fprintf(2, ['  all_lag (%+.3f) is below optimal (%+.3f): the all-lag model is\n' ...
                    '  overfitting. %d predictors assessed across %d source trials.\n' ...
                    '  Use the zero -> optimal contrast, not all_lag.\n'], ...
            allEv, optEv, nPred, nTrials);
    end
end

%% LOCAL_GROUP_COMPARISON Pool the tidy tables across every runway dataset.
function local_group_comparison(opts) %#ok<INUSD>
    fprintf('  pooling PLS across every runway dataset...\n');
    T = [];
    ids = csp_list_datasets('runway').dataset_id;
    for i = 1:numel(ids)
        [~, L] = csp_run_pls(ids{i}, 'params', csp_params_pls('n_shuffle', 0), 'save', false);
        T = [T; L]; %#ok<AGROW>
    end

    peaks = T(T.is_peak & T.is_preferred, :);
    fprintf('\n  %d neurons across %d datasets\n', height(peaks), numel(unique(peaks.dataset_id)));
    disp(local_lag_summary(peaks, 'behaviour', {'median', 'mean'}));
    fprintf('  lead %d | follow %d | simultaneous %d\n', ...
        sum(peaks.lag_ms < 0), sum(peaks.lag_ms > 0), sum(peaks.lag_ms == 0));

    fprintf('\n  same mouse, both conditions:\n');
    Tb = [];
    for d = {'m0031_s02_runway', 'm0031_s02_ladder'}
        [~, L] = csp_run_pls(d{1}, 'params', csp_params_pls('n_shuffle', 0), 'save', false);
        Tb = [Tb; L]; %#ok<AGROW>
    end
    pk = Tb(Tb.is_peak & Tb.is_preferred, :);
    disp(local_lag_summary(pk, 'condition', {'median'}));
end

%% LOCAL_LAG_SUMMARY Summarise lag_ms without MATLAB's text groupsummary path.
%
% R2026a Update 3 can access-violate inside its native string aggregation
% code when GROUPSUMMARY groups a table by text. The walkthrough only needs a
% compact display, so group text explicitly and apply numeric reductions.
function summary = local_lag_summary(rows, groupVariable, statistics)
    labels = cellstr(rows.(groupVariable));
    groups = unique(labels, 'stable');
    nGroups = numel(groups);

    summary = table(groups, zeros(nGroups, 1), ...
        'VariableNames', {groupVariable, 'GroupCount'});

    for s = 1:numel(statistics)
        statistic = statistics{s};
        values = NaN(nGroups, 1);
        for g = 1:nGroups
            lag = rows.lag_ms(strcmp(labels, groups{g}));
            values(g) = feval(statistic, lag, 'omitnan');
        end
        summary.([statistic '_lag_ms']) = values;
    end

    for g = 1:nGroups
        summary.GroupCount(g) = nnz(strcmp(labels, groups{g}));
    end
end

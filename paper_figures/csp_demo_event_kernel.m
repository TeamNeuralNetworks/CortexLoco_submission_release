%% CSP_DEMO_EVENT_KERNEL What the kernel model says, beside what the lag scan says.
%
%   csp_demo_event_kernel()                                  % first runway dataset
%   csp_demo_event_kernel('datasets', 'm0023_s01_runway')
%   csp_demo_event_kernel('n_shuffle', 200)                  % with p-values
%   csp_demo_event_kernel('compare', false)                  % skip the PLS runs
%   csp_demo_event_kernel('save', true)                      % write the PDFs
%
% Three halves, which is one more than the joke allows:
%
%   1. The fit. csp_run_event_kernel puts all four step channels into one model
%      of each neuron's rate, each with its own kernel over kernel_range_ms
%      (+/-150 ms by default, capped at one gait cycle wide), and partitions
%      the held-out R2 into what each channel uniquely explains and what they
%      only explain together.
%   2. The figures. csp_fig_kernel_partition is the summary, csp_fig_kernel_shapes
%      the kernels behind it, csp_fig_kernel_traces the time-domain
%      decomposition.
%   3. The contrast (optional, on by default). The same dataset through the PLS
%      lag scan, printed beside the kernel model's answer for the neurons the
%      model can explain at all. The point is not that one number is bigger --
%      the two run in opposite directions and their units differ. It is that the
%      lag scan assigns nearly every neuron a preferred channel while the
%      partition says how much of that assignment was ever attributable.
%
% OPTIONS
%   'datasets'   'all', a condition, a dataset_id, or a cellstr
%   'n_shuffle'  surrogates for the kernel model AND the PLS runs (default 0)
%   'render'      draw the three figures (default true)
%   'sensitivity' refit at several kernel half-widths and tabulate what moves
%                 (default true) -- the one modelling choice the partition rests on
%   'compare'     also run the PLS lag scan for comparison (default true)
%   'save'       write the figures to the figures tree (default false)
%   'style'      csp_figure_style struct
%
% OUT is a struct array, one element per dataset, with .dataset_id, .results,
% .figures, .sensitivity, and when compared .pls_raw and .summary.
%
% Author: Antoine Valera

function out = csp_demo_event_kernel(varargin)
    opts = local_parse(varargin{:});
    datasetIds = csp_resolve_datasets(opts.datasets);

    out = local_empty_out();
    for i = 1:numel(datasetIds)
        out(i) = local_one(datasetIds{i}, opts);
    end
end

%% LOCAL_ONE Fit, draw and (optionally) contrast one dataset.
function out = local_one(datasetId, opts)
    fprintf('\n%s\n csp_demo_event_kernel -- %s\n%s\n', ...
        repmat('=', 1, 74), datasetId, repmat('=', 1, 74));

    out = local_empty_out();
    out(1).dataset_id = datasetId;

    %% 1. the fit
    params = csp_params_event_kernel('n_shuffle', opts.n_shuffle);
    % 'save' is off: this is a demonstration, not the run that backs a published
    % figure, and it must not land in the Results tree beside the real artifacts.
    results = csp_run_event_kernel(datasetId, 'params', params, 'save', false);
    out.results = results;

    local_report(results);

    %% 2. the figures
    if opts.render
        out.figures = csp_show(results, 'style', opts.style, ...
            'save', opts.save, 'close', false);
    end

    %% 3. how much the answer depends on how long a response we allow
    if opts.sensitivity
        fprintf('\n--- kernel half-width sensitivity ---\n');
        out.sensitivity = local_width_sensitivity(datasetId);
        disp(out.sensitivity);
        fprintf(['The half-width is the assumed maximum response latency, and the ' ...
            'partition is\nconditional on it. A window as long as a step cycle lets ' ...
            'ANY single channel\nreproduce the whole cycle, so unique variance is ' ...
            'squeezed toward zero -- the\nconservative reading. A short window ' ...
            'asserts that responses are prompt and\nlets the channels separate. ' ...
            'A channel assignment that survives the whole range\nis the one worth ' ...
            'reporting.\n']);
    end

    if ~opts.compare
        return
    end

    %% 4. the contrast with the lag scan
    fprintf('\n--- the same dataset through the PLS lag scan (n_shuffle = %d) ---\n', ...
        opts.n_shuffle);
    out.pls_raw = csp_run_pls(datasetId, ...
        'params', csp_params_pls('n_shuffle', opts.n_shuffle), 'save', false);

    out.summary = local_summary(results, out.pls_raw);
    fprintf('\n--- per neuron, best-explained first ---\n');
    disp(out.summary);
    fprintf(['\nplsEV is the lag scan''s peak held-out EV for the neuron''s ' ...
        'preferred channel:\nhow well the NEURON predicts the BEHAVIOUR. evFull ' ...
        'and uniqueEV run the other\nway and are fractions of within-trial neural ' ...
        'variance. Read the columns for\nwhat they agree and disagree about -- ' ...
        'which channel each picks, and how much of\nthat choice was ever ' ...
        'attributable -- not as rival effect sizes.\n']);
end

%% LOCAL_WIDTH_SENSITIVITY Refit at several kernel half-widths and tabulate what moves.
%
% The one modelling choice the partition genuinely rests on. Reported rather than
% hidden: the columns show, per half-width, how much of the explainable variance
% stays unattributable and whether the best-explained neurons keep the same
% preferred channel.
function T = local_width_sensitivity(datasetId)
    halfWidths = [60, 100, 150, 250];
    n = numel(halfWidths);

    halfWidthMs = halfWidths(:);
    medianSharedPct = nan(n, 1);
    medianFullR2 = nan(n, 1);
    nUniqueOverShared = nan(n, 1);
    topChannels = cell(n, 1);

    % The widest row deliberately overruns the step cycle so the reader can see
    % what aliasing costs; its warning is the expected outcome, not a surprise.
    warnState = warning('off', 'csp_event_kernel_design:aliasedKernel');
    restore = onCleanup(@() warning(warnState));

    for k = 1:n
        params = csp_params_event_kernel('n_shuffle', 0, ...
            'kernel_range_ms', [-halfWidths(k), halfWidths(k)]);
        res = csp_run_event_kernel(datasetId, 'params', params, 'save', false);

        good = res.ev_full > 0.01;
        medianSharedPct(k) = 100 * median(res.shared_fraction(good), 'omitnan');
        medianFullR2(k) = median(res.ev_full(good), 'omitnan');
        nUniqueOverShared(k) = nnz(max(res.unique_ev, [], 2) > res.shared_ev);

        [~, order] = sort(res.ev_full, 'descend', 'MissingPlacement', 'last');
        top = order(1:min(3, numel(order)));
        topChannels{k} = strjoin(arrayfun(@(i) sprintf('#%d:%s', ...
            res.cluster_ids(i), res.behaviours{res.preferred(i)}), ...
            top(:)', 'UniformOutput', false), '  ');
    end

    T = table(halfWidthMs, medianFullR2, medianSharedPct, nUniqueOverShared, ...
        topChannels, 'VariableNames', {'halfWidthMs', 'medianFullR2', ...
        'medianSharedPct', 'nUniqueBeatsShared', 'topThreePreferred'});
end

%% LOCAL_REPORT The printed per-neuron partition, in the order the figure sorts them.
function local_report(results)
    [~, order] = sort(results.ev_full, 'descend', 'MissingPlacement', 'last');
    behaviours = results.behaviours;

    fprintf('\n--- variance partition, %s ---\n', results.dataset_id);
    fprintf('%6s %8s %9s', 'unit', 'R2full', 'shared%');
    fprintf(' %12s', behaviours{:});
    fprintf('   %s\n', 'best unique');

    for k = 1:numel(order)
        n = order(k);
        if ~isfinite(results.ev_full(n)) || results.ev_full(n) <= 0.005
            continue
        end
        fprintf('%6d %8.3f %9.0f', results.cluster_ids(n), results.ev_full(n), ...
            100 * results.shared_fraction(n));
        fprintf(' %12.4f', results.unique_ev(n, :));
        best = results.preferred(n);
        marker = '';
        if results.null.computed && ...
            results.null.unique.p_value(n, best) < results.null.alpha
            marker = ' *';
        end
        fprintf('   %s%s\n', behaviours{best}, marker);
    end

    if results.null.computed
        fprintf(['  * unique variance clears the %s null at alpha = %.2f\n'], ...
            strrep(results.null.unique.correction, '_', ' '), results.null.alpha);
    else
        fprintf('  (no null computed; every value above is descriptive)\n');
    end
end

%% LOCAL_SUMMARY One row per neuron: the kernel partition beside the lag scan.
function T = local_summary(results, plsRaw)
    [~, order] = sort(results.ev_full, 'descend', 'MissingPlacement', 'last');
    keep = order(results.ev_full(order) > 0.005);

    n = numel(keep);
    cluster = results.cluster_ids(keep);
    evFull = results.ev_full(keep);
    sharedPct = 100 * results.shared_fraction(keep);

    kernelChannel = cell(n, 1);
    uniqueEv = nan(n, 1);
    kernelPeakMs = nan(n, 1);
    plsChannel = cell(n, 1);
    plsEv = nan(n, 1);
    plsLagMs = nan(n, 1);

    for k = 1:n
        idx = keep(k);
        b = results.preferred(idx);
        kernelChannel{k} = results.behaviours{b};
        uniqueEv(k) = results.unique_ev(idx, b);
        kernelPeakMs(k) = results.peak_tap_ms(idx, b);

        [plsChannel{k}, plsEv(k), plsLagMs(k)] = ...
            local_pls_pick(plsRaw, results.cluster_ids(idx));
    end

    T = table(cluster(:), evFull(:), sharedPct(:), kernelChannel, uniqueEv, ...
        kernelPeakMs, plsChannel, plsEv, plsLagMs, ...
        'VariableNames', {'cluster', 'evFull', 'sharedPct', 'kernelChannel', ...
                          'uniqueEV', 'kernelPeakMs', 'plsChannel', 'plsEV', ...
                          'plsLagMs'});
end

%% LOCAL_PLS_PICK That cluster's preferred channel, peak EV and peak lag in a PLS result.
function [channel, ev, lagMs] = local_pls_pick(pls, clusterId)
    channel = '';
    ev = NaN;
    lagMs = NaN;
    idx = find(pls.cluster_ids == clusterId, 1);
    if isempty(idx)
        return
    end
    b = pls.preferred(idx);
    channel = pls.behaviours{b};
    ev = pls.best_ev(idx, b);
    lagMs = pls.best_lag_ms(idx, b);
end

%% LOCAL_PARSE Name/value options: datasets, n_shuffle, render, compare, save, style.
function opts = local_parse(varargin)
    opts = struct('datasets', '', 'n_shuffle', 0, 'render', true, ...
        'compare', true, 'sensitivity', true, 'save', false, ...
        'style', csp_figure_style());
    opts = csp_parse_options(opts, 'csp_demo_event_kernel', varargin);
    if isempty(opts.datasets)
        opts.datasets = csp_default_dataset();
    end
end

%% LOCAL_EMPTY_OUT Fixed field order so the per-dataset elements concatenate.
function out = local_empty_out()
    out = struct('dataset_id', '', 'results', [], 'figures', [], ...
        'sensitivity', [], 'pls_raw', [], 'summary', []);
end

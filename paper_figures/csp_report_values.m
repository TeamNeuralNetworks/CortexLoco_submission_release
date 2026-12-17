%% CSP_REPORT_VALUES Recompute every number quoted in the paper draft, from the three runs it is based on.
%
%   values = csp_report_values()
%   values = csp_report_values('save_tsv', false)
%   values = csp_report_values('kernel_run', '<data_root>\results\runs\...')
%
% One row per quoted number. Each row carries the TAG that the draft marks the
% number with (data-tag="..." on the corresponding span), so any figure in the
% text can be traced back to the line of code that produced it and re-checked
% against the run folders.
%
% WHICH RUNS ARE READ, AND WHY IT MATTERS
% Exactly three, one per analysis, and nothing else:
%
%   onset run       PSTH + PLS over the four step events (PSTH_onset_*, PLS2_onset_*)
%   kinematics run  PLS over the six joint angles (PLS2_kin_*), and the
%                   step-amplitude tables written beside it
%   kernel run      the event-kernel model with each neuron's window POSITIONED
%                   on its own two leading onset PLS peaks, one-cycle rule on,
%                   and the span capped strictly below each recording's own
%                   measured step cycle (onset_residuals_positioned_*). The span
%                   is therefore per-recording, not a constant: see the
%                   kernel_span_* rows, and csp_event_kernel_span.m for the rule.
%
% The defaults are the clean 2026-09-28 publication run (csp_demo_all with
% n_shuffle 2000, started from an empty runs/ folder, commit d17161b). Its
% results match the earlier runs (archived under results/archive/) except for
% what c369f5f changed on purpose: PSTH peak |z|, threshold and p-value now
% come from the joint amplitude+width null that decides significance, which
% changes the preferred PSTH event of 3 ladder neurons and the numbers built
% on it. Kinematics and both kernel models are bit-identical.
%
% A reference-table snapshot inherits every earlier run's columns, so a kernel
% run's snapshot can carry onset_residuals_* -- the FIXED zero-centred
% window's columns, from a superseded run. Those are stale: a window centred on
% the event truncates a response that sits ~200 ms before it, so its channel
% attribution is determined by the window rather than by the neuron. This
% function therefore reads the onset_residuals_positioned_ prefix everywhere and
% warns if the stale prefix is present, rather than silently preferring one.
%
% OPTIONS
%   'onset_run'/'kinematics_run'/'kernel_run'  run folders (defaults below)
%   'save_tsv'   write report_values.tsv beside this run set (default true)
%   'out_dir'    where to write it (default: the kernel run's tables folder)
%   'print'      echo the table to the command window (default true)
%
% OUTPUT
%   table with columns tag, scope, value, n, units, source
%
% Author: Charlotte Bichara, Antoine Valera

function values = csp_report_values(varargin)
    runsRoot = fullfile(csp_paths().dataRoot, 'results', 'runs');
    defaults = struct( ...
        'onset_run', fullfile(runsRoot, '20260928_111107_onset_n2000'), ...
        'kinematics_run', fullfile(runsRoot, '20260928_115738_kinematics_n2000'), ...
        'kernel_run', fullfile(runsRoot, '20260928_122611_onset_residuals_n2000'), ...
        'save_tsv', true, ...
        'out_dir', '', ...
        'print', true);
    opts = csp_parse_options(defaults, 'csp_report_values', varargin);

    %% load the three runs' reference-table snapshots and results
    refOnset = local_newest_ref(opts.onset_run);
    refKin = local_newest_ref(opts.kinematics_run);
    refKernel = local_newest_ref(opts.kernel_run);
    kernel = local_load_kernel(opts.kernel_run);
    psth = local_load_results(opts.onset_run, 'psth');

    % The positioned prefix is the only kernel prefix this function trusts.
    kp = 'onset_residuals_positioned';
    if ismember('onset_residuals_best_behavior', refKernel.Properties.VariableNames)
        fprintf(['csp_report_values: note -- the kernel snapshot also carries fixed-window\n' ...
                 '  onset_residuals_* columns inherited from a superseded run. Ignored; every\n' ...
                 '  kernel value below comes from %s_*.\n'], kp);
    end

    % "Well sampled" is defined once, here, and reused wherever pooling across
    % recordings of very unequal quality would otherwise distort a median: the
    % population models and the cycle statistics.
    % Ten neurons is the same boundary the yield analysis below splits on, so
    % "well sampled" means one thing in this report rather than two. It is a
    % criterion on YIELD alone: a session that met it while contributing no
    % significant neuron still counts, which is what keeps the population
    % medians from being selected on the outcome they are meant to describe.
    minWellSampled = 10;
    wellSampled = local_well_sampled(refOnset, minWellSampled);

    %% assemble every quoted number, section by section
    blocks = { ...
        local_facts(refOnset), ...
        local_cycle(kernel, wellSampled), ...
        local_population_ev(opts.onset_run, opts.kinematics_run, wellSampled, minWellSampled), ...
        local_phase(opts.onset_run), ...
        local_concordance(refOnset), ...
        local_channel_agreement(refOnset), ...
        local_kernel_partition(kernel), ...
        local_kernel_placement(kernel, refKernel), ...
        local_kernel_span(kernel), ...
        local_kernel_agreement(opts.kernel_run), ...
        local_leading_vs_runnerup(kernel, refKernel, kp), ...
        local_channel_structure(refOnset, refKin), ...
        local_latency(refOnset, refKin), ...
        local_task_comparison(refOnset, refKin), ...
        local_yield(refOnset), ...
        local_distributions(refOnset), ...
        local_laterality(refOnset, refKin), ...
        local_joints(refKin), ...
        local_rhythm(refOnset, psth), ...
        local_amplitude(opts.kinematics_run), ...
        local_opto(refOnset)};
    values = vertcat(blocks{:});

    %% report
    if opts.print
        local_print(values);
    end
    if opts.save_tsv
        outDir = opts.out_dir;
        if isempty(outDir); outDir = fullfile(opts.kernel_run, 'tables'); end
        if ~isfolder(outDir); mkdir(outDir); end
        path = fullfile(outDir, 'report_values.tsv');
        writetable(values, path, 'FileType', 'text', 'Delimiter', '\t');
        fprintf('csp_report_values: %d values -> %s\n', height(values), path);
    end
end

%% LOCAL_FACTS Population counts the draft's masthead quotes.
function T = local_facts(ref)
    analysed = local_analysed(ref, 'PLS2_onset');
    cond = local_condition(ref);
    T = [ ...
        local_row('n_neurons', 'all', nnz(analysed), nnz(analysed), 'count', 'onset ref table'); ...
        local_row('n_catwalk', 'catwalk', nnz(analysed & strcmp(cond, 'catwalk')), NaN, 'count', 'onset ref table'); ...
        local_row('n_ladder', 'ladder', nnz(analysed & strcmp(cond, 'ladder')), NaN, 'count', 'onset ref table'); ...
        local_row('n_recordings', 'all', numel(unique(strcat(string(ref.Mouse(analysed)), '_', ...
            string(ref.Recording(analysed)), '_', string(ref.Behavior(analysed))))), NaN, 'count', 'onset ref table'); ...
        local_row('n_mice', 'all', numel(unique(string(ref.Mouse(analysed)))), NaN, 'count', 'onset ref table'); ...
        local_row('n_optotagged', 'all', nnz(analysed & local_opto_flag(ref)), NaN, 'count', 'onset ref table')];
end

%% LOCAL_CYCLE Step-cycle duration per recording, from the event trains the kernel model fit.
%
% cycle_period_ms is the period csp_event_kernel_design measured for that
% recording. The dispersion is recomputed here from the impulse trains: interval
% between successive onsets of the same channel, dropping intervals longer than
% three times that recording's median, which are the ones spanning a pause.
function T = local_cycle(kernel, wellSampled)
    rows = {};
    keys = arrayfun(@(r) local_key3(r.mouse_id, csp_legacy_recording_number(r.recording_id), ...
        r.condition), kernel);
    for c = {'runway', 'ladder'}
        isCondition = strcmp({kernel.condition}, c{1});
        % Pooled over every recording, then over the well-sampled ones only: a
        % three-neuron session's period estimate should not set the range a
        % conclusion is stated over.
        for w = [false, true]
            use = isCondition;
            suffix = '';
            if w
                use = use & ismember(keys, wellSampled);
                suffix = '_ws';
            end
            if ~any(use); continue; end
            periods = [kernel(use).cycle_period_ms];
            scope = local_scope(c{1});
            rows{end+1} = [ ...
                local_row(['cycle_median' suffix], scope, median(periods), numel(periods), 'ms', 'kernel cycle_period_ms'); ...
                local_row(['cycle_min' suffix], scope, min(periods), numel(periods), 'ms', 'kernel cycle_period_ms'); ...
                local_row(['cycle_max' suffix], scope, max(periods), numel(periods), 'ms', 'kernel cycle_period_ms')]; %#ok<AGROW>
        end
    end
    T = vertcat(rows{:});
end

%% LOCAL_PHASE Step-timing variability of the recordings (cycle_duration_cv), per task.
%
% Read from csp_step_cycle_variability, the project's single definition of the
% measure. The phase-locking numbers of the manuscript come from the frozen
% eventlock table (phaselock_metric below), not from here.
function T = local_phase(~)
    registry = csp_list_datasets();
    rows = {};
    for c = {'runway', 'ladder'}
        ids = registry.dataset_id(strcmp(registry.condition, c{1}));
        cvs = nan(numel(ids), 1);
        for i = 1:numel(ids)
            cvs(i) = csp_step_cycle_variability(csp_load_dataset(ids{i}));
        end
        cvs = cvs(isfinite(cvs));
        scope = local_scope(c{1});
        rows{end+1} = [ ...
            local_row('cycle_cv_min', scope, min(cvs), numel(cvs), 'ratio', 'cycle_duration_cv'); ...
            local_row('cycle_cv_median', scope, median(cvs), numel(cvs), 'ratio', 'cycle_duration_cv'); ...
            local_row('cycle_cv_max', scope, max(cvs), numel(cvs), 'ratio', 'cycle_duration_cv')]; %#ok<AGROW>
    end
    T = vertcat(rows{:});
end
%% LOCAL_POPULATION_EV Median population EV per lag regime, over the well-sampled recordings.
%
% "Well sampled" is defined here rather than assumed: recordings contributing at
% least eight analysed neurons. On this dataset that is seven of thirteen, and
% it excludes exactly the three low-yield sessions (m0031, m0040, m8518) whose
% population models are undetermined.
function T = local_population_ev(onsetRun, kinRun, wellSampled, minWellSampled)
    rows = {};
    sets = {'onset', onsetRun; 'kinematics', kinRun};
    for s = 1:size(sets, 1)
        G = readtable(fullfile(sets{s, 2}, 'tables', 'global_model_summary.tsv'), ...
            'FileType', 'text', 'Delimiter', '\t');
        G = G(strcmp(G.behaviour_set, sets{s, 1}), :);
        % Join on the (mouse, recording, condition) triple both tables carry,
        % rather than on a recording_id string one of them has to reconstruct.
        gKeys = arrayfun(@(i) local_key3(G.Mouse(i), G.Recording(i), G.condition{i}), ...
            (1:height(G))');
        for c = {'runway', 'ladder'}
            for m = {'zero_lag', 'optimal_lag', 'all_lag'}
                use = strcmp(G.condition, c{1}) & strcmp(G.lag_model, m{1}) & ...
                    ismember(gKeys, wellSampled);
                rows{end+1} = local_row(sprintf('popev_%s_%s', sets{s, 1}, m{1}), ...
                    local_scope(c{1}), median(G.mean_ev_percent(use)), nnz(use), '%', ...
                    'global_model_summary.tsv, well-sampled recordings'); %#ok<AGROW>
            end
        end
    end
    T = vertcat(rows{:});
    T = [local_row('n_well_sampled', 'all', numel(wellSampled), NaN, 'count', ...
        sprintf('>= %d analysed neurons', minWellSampled)); T];
end

%% LOCAL_WELL_SAMPLED Recording keys contributing at least minNeurons analysed neurons.
function keys = local_well_sampled(ref, minNeurons)
    analysed = local_analysed(ref, 'PLS2_onset');
    cond = local_condition(ref);
    all3 = arrayfun(@(i) local_key3(ref.Mouse(i), ref.Recording(i), cond{i}), ...
        (1:height(ref))');
    keys = strings(0, 1);
    for k = unique(all3(analysed))'
        if nnz(analysed & all3 == k) >= minNeurons
            keys(end+1, 1) = k; %#ok<AGROW>
        end
    end
end

%% LOCAL_KEY3 One canonical key per recording: zero-padded mouse, recording number, condition.
%
% The three tables that have to be joined spell these differently -- the
% reference table stores 'Catwalk', the results and the global-model table store
% 'runway', and the mouse is variously text and numeric -- so every join goes
% through this one normalisation instead of each caller guessing.
function key = local_key3(mouse, recording, condition)
    m = str2double(string(mouse));
    c = lower(char(string(condition)));
    if strcmp(c, 'catwalk'); c = 'runway'; end
    key = string(sprintf('%04d|%d|%s', m, double(recording), c));
end

%% LOCAL_CONCORDANCE PSTH against PLS: significance rates and the five joint classes.
function T = local_concordance(ref)
    analysed = local_analysed(ref, 'PLS2_onset') & local_analysed(ref, 'PSTH_onset');
    cond = local_condition(ref);
    rows = {};
    for c = {'catwalk', 'ladder', 'pooled'}
        use = analysed & (strcmp(cond, c{1}) | strcmp(c{1}, 'pooled'));
        n = nnz(use);
        idx = find(use);
        plsSig = false(n, 1); psthSig = false(n, 1); shared = false(n, 1);
        pairAgree = 0; pairTotal = 0;
        for i = 1:n
            r = idx(i);
            a = local_sig_vector(ref, 'PLS2_onset', r);
            b = local_sig_vector(ref, 'PSTH_onset', r);
            la = local_labels(ref, 'PLS2_onset', r);
            lb = local_labels(ref, 'PSTH_onset', r);
            plsSig(i) = any(a); psthSig(i) = any(b);
            % Compare channel by channel, matching on label rather than index.
            for j = 1:numel(la)
                k = find(strcmp(lb, la{j}), 1);
                if isempty(k); continue; end
                pairTotal = pairTotal + 1;
                pairAgree = pairAgree + (a(j) == b(k));
                shared(i) = shared(i) || (a(j) && b(k));
            end
        end
        both = plsSig & psthSig;
        concPos = shared;
        concNeg = ~plsSig & ~psthSig;
        discordant = both & ~shared;
        scope = c{1};
        rows{end+1} = [ ...
            local_row('psth_sig_rate', scope, 100 * mean(psthSig), n, '%', 'onset ref table'); ...
            local_row('pls_sig_rate', scope, 100 * mean(plsSig), n, '%', 'onset ref table'); ...
            local_row('concordant_positive', scope, 100 * mean(concPos), n, '%', 'onset ref table'); ...
            local_row('concordant_negative', scope, 100 * mean(concNeg), n, '%', 'onset ref table'); ...
            local_row('psth_exclusive', scope, 100 * mean(psthSig & ~plsSig), n, '%', 'onset ref table'); ...
            local_row('pls_exclusive', scope, 100 * mean(plsSig & ~psthSig), n, '%', 'onset ref table'); ...
            local_row('discordant', scope, 100 * mean(discordant), n, '%', 'onset ref table'); ...
            local_row('overall_agreement', scope, 100 * mean(concPos | concNeg), n, '%', 'onset ref table'); ...
            local_row('kappa_neuron', scope, local_kappa2(concPos | concNeg, plsSig, psthSig), n, 'kappa', 'onset ref table'); ...
            local_row('pair_agreement', scope, 100 * pairAgree / pairTotal, pairTotal, '%', 'onset ref table')]; %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_KAPPA2 Cohen's kappa for two binary classifications, from their marginals.
function k = local_kappa2(agree, a, b)
    po = mean(agree);
    pe = mean(a) * mean(b) + (1 - mean(a)) * (1 - mean(b));
    k = (po - pe) / (1 - pe);
end

%% LOCAL_CHANNEL_AGREEMENT Do the PSTH and the PLS name the same preferred channel?
function T = local_channel_agreement(ref)
    analysed = local_analysed(ref, 'PLS2_onset') & local_analysed(ref, 'PSTH_onset');
    both = analysed & local_flag(ref, 'PLS2_onset_best_sig') & local_flag(ref, 'PSTH_onset_best_sig');
    idx = find(both);
    same = 0; sameSide = 0; dLag = [];
    for r = idx'
        a = local_best_label(ref, 'PLS2_onset', r);
        b = local_best_label(ref, 'PSTH_onset', r);
        same = same + strcmp(a, b);
        sameSide = sameSide + strcmp(local_side(a), local_side(b));
        if strcmp(a, b)
            dLag(end+1) = ref.PSTH_onset_best_lag_ms(r) - ref.PLS2_onset_best_lag_ms(r); %#ok<AGROW>
        end
    end
    n = numel(idx);
    T = [ ...
        local_row('preferred_channel_match', 'pooled', 100 * same / n, n, '%', 'onset ref table'); ...
        local_row('preferred_side_match', 'pooled', 100 * sameSide / n, n, '%', 'onset ref table'); ...
        local_row('lag_diff_median', 'pooled', median(dLag), numel(dLag), 'ms', 'onset ref table'); ...
        local_row('lag_diff_within_50ms', 'pooled', 100 * mean(abs(dLag) <= 50), numel(dLag), '%', 'onset ref table')];
end

%% LOCAL_KERNEL_PARTITION How much of what the model explains belongs to no single channel.
%
% Per coupled neuron: shared_fraction is the share of explainable variance no
% channel uniquely owns; the best channel's share is its unique_ev over ev_full.
% Only neurons whose window could be placed are read, matching the export rule
% in csp_event_kernel_results_to_records.
function T = local_kernel_partition(kernel)
    rows = {};
    for c = {'runway', 'ladder', 'pooled'}
        sharedFrac = []; bestShare = []; anySpecific = []; nCoupled = 0; nPlaced = 0;
        for i = 1:numel(kernel)
            res = kernel(i);
            if ~strcmp(c{1}, 'pooled') && ~strcmp(res.condition, c{1}); continue; end
            placed = res.window_contains_top2(:) == 1;
            coupled = placed & res.null.full.p_value(:) < res.null.alpha;
            nCoupled = nCoupled + nnz(coupled);
            nPlaced = nPlaced + nnz(placed);
            for n = find(coupled)'
                full = res.ev_full(n);
                if ~(full > 0); continue; end
                uniq = res.unique_ev(n, :);
                sharedFrac(end+1) = res.shared_fraction(n); %#ok<AGROW>
                bestShare(end+1) = max(uniq) / full; %#ok<AGROW>
                anySpecific(end+1) = any(res.null.unique.p_value(n, :) < res.null.alpha); %#ok<AGROW>
            end
        end
        scope = local_scope(c{1});
        rows{end+1} = [ ...
            local_row('kernel_n_coupled', scope, nCoupled, nCoupled, 'count', 'kernel results'); ...
            local_row('kernel_coupled_of_placed', scope, 100 * nCoupled / nPlaced, nPlaced, '%', 'kernel results'); ...
            local_row('shared_fraction_median', scope, median(sharedFrac), numel(sharedFrac), 'fraction', 'kernel results shared_fraction'); ...
            local_row('shared_exceeds_unique', scope, 100 * mean(sharedFrac > 0.5), numel(sharedFrac), '%', 'kernel results shared_fraction'); ...
            local_row('best_channel_share_median', scope, median(bestShare), numel(bestShare), 'fraction', 'kernel results unique_ev / ev_full'); ...
            local_row('has_significant_unique', scope, 100 * mean(anySpecific), numel(anySpecific), '%', 'kernel results null.unique')]; %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_KERNEL_PLACEMENT Where each neuron's window went, and how often the one-cycle rule was needed.
function T = local_kernel_placement(kernel, refKernel)
    %% the neurons the channel comparison is actually drawn from
    % Placement is quoted over PLS-significant neurons, because those are the
    % ones with a preferred channel to arbitrate; quoting it over every fitted
    % neuron would mix in neurons no comparison could ever use.
    cond = local_condition(refKernel);
    sigKeys = strings(0, 1);
    for r = 1:height(refKernel)
        if isempty(cond{r}); continue; end
        if local_true_at(refKernel, 'PLS2_onset_best_sig', r)
            sigKeys(end+1, 1) = local_key3(refKernel.Mouse(r), refKernel.Recording(r), ...
                cond{r}) + "|" + string(refKernel.Cluster_ID(r)); %#ok<AGROW>
        end
    end

    rows = {};
    for c = {'runway', 'ladder', 'pooled'}
        placed = 0; total = 0; shifted = 0; tooFar = 0; centres = [];
        for i = 1:numel(kernel)
            res = kernel(i);
            if ~strcmp(c{1}, 'pooled') && ~strcmp(res.condition, c{1}); continue; end
            W = res.window_positions;
            rec = csp_legacy_recording_number(res.recording_id);
            key = local_key3(res.mouse_id, rec, res.condition) + "|" + string(W.cluster_id);
            candidate = ismember(key, sigKeys);
            total = total + nnz(candidate);
            placed = placed + nnz(candidate & W.contains_top2);
            shifted = shifted + nnz(candidate & W.contains_top2 & W.top2_shift_cycles ~= 0);
            tooFar = tooFar + nnz(candidate & ~W.contains_top2);
            centres = [centres; W.centre_ms(candidate & W.contains_top2)]; %#ok<AGROW>
        end
        scope = local_scope(c{1});
        rows{end+1} = [ ...
            local_row('window_candidates', scope, total, total, 'count', 'kernel window_positions'); ...
            local_row('window_placed', scope, placed, total, 'count', 'kernel window_positions'); ...
            local_row('window_placed_pct', scope, 100 * placed / total, total, '%', 'kernel window_positions'); ...
            local_row('window_placed_by_shift', scope, shifted, total, 'count', 'kernel window_positions'); ...
            local_row('window_unplaceable', scope, tooFar, total, 'count', 'kernel window_positions'); ...
            local_row('window_centre_median', scope, median(centres), numel(centres), 'ms', 'kernel window_positions')]; %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_KERNEL_SPAN The window span each recording was actually fitted with.
%
% params.kernel_range_ms is only a request. csp_event_kernel_span caps it
% strictly below each recording's own measured step cycle, because a window as
% wide as the cycle cannot be told from its own alias. The span is therefore a
% per-recording fact, not a constant, and the report has to quote it as one --
% the more so because the cap happens at runtime and so leaves params_id
% unchanged, making results.kernel_span_ms the only record of what was used.
function T = local_kernel_span(kernel)
    rows = {};
    for c = {'runway', 'ladder', 'pooled'}
        spans = []; cycles = []; requested = []; capped = 0;
        for i = 1:numel(kernel)
            res = kernel(i);
            if ~strcmp(c{1}, 'pooled') && ~strcmp(res.condition, c{1}); continue; end
            want = diff(res.provenance.params.kernel_range_ms);
            spans(end+1) = res.kernel_span_ms; %#ok<AGROW>
            cycles(end+1) = res.cycle_period_ms; %#ok<AGROW>
            requested(end+1) = want; %#ok<AGROW>
            capped = capped + (res.kernel_span_ms < want);
        end
        scope = local_scope(c{1});
        rows{end+1} = [ ...
            local_row('kernel_span_requested', scope, max(requested), numel(spans), 'ms', 'params kernel_range_ms'); ...
            local_row('kernel_span_min', scope, min(spans), numel(spans), 'ms', 'kernel kernel_span_ms'); ...
            local_row('kernel_span_max', scope, max(spans), numel(spans), 'ms', 'kernel kernel_span_ms'); ...
            local_row('kernel_span_capped', scope, capped, numel(spans), 'count', 'recordings whose cycle forced a narrower window'); ...
            local_row('kernel_span_over_cycle_max', scope, max(spans ./ cycles), numel(spans), 'ratio', 'span / cycle, must stay < 1')]; %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_KERNEL_AGREEMENT The most specific channel against the preferred one, plus leading vs runner-up.
function T = local_kernel_agreement(kernelRun)
    S = readtable(fullfile(kernelRun, 'tables', 'kernel_pls_agreement_summary.tsv'), ...
        'FileType', 'text', 'Delimiter', '\t');
    rows = {};
    for s = 1:height(S)
        scope = local_scope(S.scope{s});
        rows{end+1} = [ ...
            local_row('agree_n', scope, S.n_compared(s), S.n_compared(s), 'count', 'kernel_pls_agreement_summary.tsv'); ...
            local_row('agree_exact', scope, 100 * S.exact_agreement(s), S.n_compared(s), '%', 'kernel_pls_agreement_summary.tsv'); ...
            local_row('agree_chance', scope, 100 * S.exact_chance(s), S.n_compared(s), '%', 'kernel_pls_agreement_summary.tsv'); ...
            local_row('agree_kappa', scope, S.kappa(s), S.n_compared(s), 'kappa', 'kernel_pls_agreement_summary.tsv'); ...
            local_row('agree_side', scope, 100 * S.same_side_agreement(s), S.n_compared(s), '%', 'kernel_pls_agreement_summary.tsv'); ...
            local_row('agree_phase', scope, 100 * S.same_phase_agreement(s), S.n_compared(s), '%', 'kernel_pls_agreement_summary.tsv'); ...
            local_row('agree_phase_chance', scope, 100 * S.same_phase_chance(s), S.n_compared(s), '%', 'kernel_pls_agreement_summary.tsv'); ...
            local_row('kernel_not_coupled', scope, S.n_not_coupled(s), S.n_preferred_sig(s), 'count', 'kernel_pls_agreement_summary.tsv'); ...
            local_row('kernel_coupled_not_specific', scope, S.n_coupled_not_specific(s), S.n_preferred_sig(s), 'count', 'kernel_pls_agreement_summary.tsv')]; %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_LEADING_VS_RUNNERUP Is the most specific channel the PLS's leading channel, or its runner-up?
%
% The fair form of the arbitration: a positioned window contains BOTH the
% leading and the runner-up peak by construction, so neither is favoured by the
% window. Each neuron whose window was placed and which both models call
% significant votes for whichever of the two its most specific channel matches.
% The two-sided exact binomial test asks whether the leading channel wins more
% often than a coin would.
function T = local_leading_vs_runnerup(kernel, refKernel, kp)
    %% index every placed neuron's two leading PLS channels by a shared key
    keys = strings(0, 1); top1 = strings(0, 1); top2 = strings(0, 1);
    for i = 1:numel(kernel)
        res = kernel(i);
        W = res.window_positions;
        placed = W.contains_top2 == 1;
        rec = csp_legacy_recording_number(res.recording_id);
        for r = find(placed)'
            keys(end+1, 1) = sprintf('%s|%s|%d|%d', res.condition, res.mouse_id, ...
                rec, W.cluster_id(r)); %#ok<AGROW>
            top1(end+1, 1) = string(W.top1_behaviour{r}); %#ok<AGROW>
            top2(end+1, 1) = string(W.top2_behaviour{r}); %#ok<AGROW>
        end
    end

    %% each compared neuron votes for the leading channel, the runner-up, or neither
    cond = local_condition(refKernel);
    rows = {};
    for c = {'catwalk', 'ladder', 'pooled'}
        lead = 0; runner = 0; other = 0;
        for r = 1:height(refKernel)
            if isempty(cond{r}); continue; end
            if ~strcmp(c{1}, 'pooled') && ~strcmp(cond{r}, c{1}); continue; end
            if ~local_true_at(refKernel, [kp '_best_sig'], r); continue; end
            if ~local_true_at(refKernel, 'PLS2_onset_best_sig', r); continue; end
            specific = local_best_label(refKernel, kp, r);
            if isempty(specific); continue; end
            % csp_legacy_condition_label spells catwalk 'Catwalk'; the kernel
            % results use the live 'runway', so map back before matching.
            live = cond{r};
            if strcmp(live, 'catwalk'); live = 'runway'; end
            key = sprintf('%s|%s|%d|%d', live, char(string(refKernel.Mouse(r))), ...
                refKernel.Recording(r), refKernel.Cluster_ID(r));
            k = find(keys == key, 1);
            if isempty(k); continue; end
            if strcmp(specific, top1(k));     lead = lead + 1;
            elseif strcmp(specific, top2(k)); runner = runner + 1;
            else;                             other = other + 1;
            end
        end
        n = lead + runner + other;
        rows{end+1} = [ ...
            local_row('leading_wins', c{1}, lead, n, 'count', 'kernel window_positions'); ...
            local_row('runnerup_wins', c{1}, runner, n, 'count', 'kernel window_positions'); ...
            local_row('neither_wins', c{1}, other, n, 'count', 'kernel window_positions'); ...
            local_row('leading_vs_runnerup_p', c{1}, local_sign_p(lead, lead + runner), ...
                lead + runner, 'p', 'exact two-sided binomial')]; %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_SIGN_P Exact two-sided binomial test of k successes in n fair trials.
function p = local_sign_p(k, n)
    if n == 0; p = NaN; return; end
    k = min(k, n - k);
    i = 0:k;
    p = min(1, 2 * sum(exp(gammaln(n + 1) - gammaln(i + 1) - gammaln(n - i + 1) - n * log(2))));
end

%% LOCAL_TRUE_AT One row of a reference-table logical column, as a plain logical.
function tf = local_true_at(ref, name, row)
    v = ref.(name);
    if iscell(v); v = v{row}; else; v = v(row); end
    tf = ~isempty(v) && isfinite(double(v(1))) && v(1) ~= 0;
end

%% LOCAL_CHANNEL_STRUCTURE How degenerate the channels are, and where each one's response sits.
%
% The count of channels a significant neuron is significant on is the direct
% measure of the collinearity the event kernel exists to arbitrate: four of four
% onset channels means the four events are near-interchangeable predictors of
% that neuron. Per-channel median latency shows the same thing from the other
% side -- apparent latency tracks the reference event.
function T = local_channel_structure(refOnset, refKin)
    rows = {};
    specs = {'PLS2_onset', refOnset, 'onset'; 'PLS2_kin', refKin, 'kin'};
    for s = 1:size(specs, 1)
        prefix = specs{s, 1}; ref = specs{s, 2}; tag = specs{s, 3};
        sig = find(local_analysed(ref, prefix) & local_flag(ref, [prefix '_best_sig']));
        counts = zeros(numel(sig), 1);
        nChannels = NaN;
        allScores = [];
        for i = 1:numel(sig)
            v = local_sig_vector(ref, prefix, sig(i));
            counts(i) = nnz(v);
            nChannels = numel(v);
        end
        % Median EV across every channel of every analysed neuron, significant
        % or not: the denominator the headline effect sizes sit in.
        for r = find(local_analysed(ref, prefix))'
            allScores = [allScores, ref.([prefix '_score_by_behavior']){r}]; %#ok<AGROW>
        end
        rows{end+1} = [ ...
            local_row([tag '_channels_sig_median'], 'pooled', median(counts), numel(sig), 'count', prefix); ...
            local_row([tag '_channels_total'], 'pooled', nChannels, numel(sig), 'count', prefix); ...
            local_row([tag '_ev_all_channels_median'], 'pooled', median(local_finite(allScores)), ...
                numel(allScores), '%', [prefix '_score_by_behavior'])]; %#ok<AGROW>
    end

    %% median preferred lag of each onset channel, at that channel's own peak
    cond = local_condition(refOnset);
    analysed = local_analysed(refOnset, 'PLS2_onset');
    for c = {'catwalk', 'ladder'}
        byChannel = containers.Map('KeyType', 'char', 'ValueType', 'any');
        for r = find(analysed & strcmp(cond, c{1}))'
            labels = local_labels(refOnset, 'PLS2_onset', r);
            sigv = local_sig_vector(refOnset, 'PLS2_onset', r);
            lags = refOnset.PLS2_onset_lag_ms_by_behavior{r};
            for j = 1:numel(labels)
                if ~sigv(j) || ~isfinite(lags(j)); continue; end
                if ~byChannel.isKey(labels{j}); byChannel(labels{j}) = []; end
                byChannel(labels{j}) = [byChannel(labels{j}), lags(j)];
            end
        end
        for k = byChannel.keys
            v = byChannel(k{1});
            rows{end+1} = local_row(sprintf('channel_lag_%s', strrep(lower(k{1}), ' ', '_')), ...
                c{1}, median(v), numel(v), 'ms', 'PLS2_onset_lag_ms_by_behavior'); %#ok<AGROW>
        end
    end
    T = vertcat(rows{:});
end

%% LOCAL_LATENCY Preferred lag of significant neurons, per analysis and task.
function T = local_latency(refOnset, refKin)
    rows = {};
    specs = {'PLS2_onset', refOnset, 'onset_pls'; 'PSTH_onset', refOnset, 'onset_psth'; ...
        'PLS2_kin', refKin, 'kin_pls'};
    for s = 1:size(specs, 1)
        prefix = specs{s, 1}; ref = specs{s, 2}; tag = specs{s, 3};
        cond = local_condition(ref);
        sig = local_analysed(ref, prefix) & local_flag(ref, [prefix '_best_sig']);
        for c = {'catwalk', 'ladder', 'pooled'}
            use = sig & (strcmp(cond, c{1}) | strcmp(c{1}, 'pooled'));
            lags = ref.([prefix '_best_lag_ms'])(use);
            lags = lags(isfinite(lags));
            rows{end+1} = [ ...
                local_row([tag '_lag_median'], c{1}, median(lags), numel(lags), 'ms', [prefix '_best_lag_ms']); ...
                local_row([tag '_lag_q25'], c{1}, prctile(lags, 25), numel(lags), 'ms', [prefix '_best_lag_ms']); ...
                local_row([tag '_lag_q75'], c{1}, prctile(lags, 75), numel(lags), 'ms', [prefix '_best_lag_ms']); ...
                local_row([tag '_pct_preceding'], c{1}, 100 * mean(lags < 0), numel(lags), '%', [prefix '_best_lag_ms'])]; %#ok<AGROW>
        end
    end
    T = vertcat(rows{:});
end

%% LOCAL_TASK_COMPARISON Coupling prevalence and per-neuron effect size, catwalk against ladder.
function T = local_task_comparison(refOnset, refKin)
    rows = {};
    % Only the kinematic prevalence is computed here. The onset PSTH and PLS
    % rates are already reported per task by local_concordance, and emitting
    % them again under a second tag would put one quantity in the table under
    % two names -- which is exactly the ambiguity this table exists to remove.
    % The event kernel is absent for a different reason: its denominator is
    % only the neurons whose window could be placed, so listing it beside the
    % others would invite a false comparison. It is reported separately, as
    % kernel_coupled_of_placed.
    cond = local_condition(refKin);
    analysed = local_analysed(refKin, 'PLS2_kin');
    sig = local_flag(refKin, 'PLS2_kin_best_sig');
    for c = {'catwalk', 'ladder'}
        use = analysed & strcmp(cond, c{1});
        rows{end+1} = local_row('pls_kin_sig_rate', c{1}, ...
            100 * nnz(use & sig) / nnz(use), nnz(use), '%', 'PLS2_kin'); %#ok<AGROW>
    end

    %% per-neuron effect size at each neuron's best significant channel
    for s = 1:2
        specs2 = {'PLS2_onset', refOnset, 'ev_onset'; 'PLS2_kin', refKin, 'ev_kin'};
        prefix = specs2{s, 1}; ref = specs2{s, 2}; tag = specs2{s, 3};
        cond = local_condition(ref);
        sig = local_analysed(ref, prefix) & local_flag(ref, [prefix '_best_sig']);
        for c = {'catwalk', 'ladder'}
            use = sig & strcmp(cond, c{1});
            v = ref.([prefix '_best_score'])(use);
            rows{end+1} = local_row(tag, c{1}, median(v(isfinite(v))), nnz(use), '%', ...
                [prefix '_best_score']); %#ok<AGROW>
        end
    end

    %% median spikes per neuron, the candidate confound
    cond = local_condition(refOnset);
    analysed = local_analysed(refOnset, 'PLS2_onset');
    for c = {'catwalk', 'ladder'}
        use = analysed & strcmp(cond, c{1});
        rows{end+1} = local_row('spikes_median', c{1}, median(refOnset.numSPK_allsteps(use)), ...
            nnz(use), 'count', 'numSPK_allsteps'); %#ok<AGROW>
    end

    %% the same prevalence contrast, reweighted so both tasks match for firing
    for s = 1:2
        specs3 = {'PSTH_onset', 'psth'; 'PLS2_onset', 'pls_onset'};
        prefix = specs3{s, 1}; tag = specs3{s, 2};
        [cw, ld] = local_spike_matched(refOnset, prefix);
        rows{end+1} = local_row([tag '_sig_matched'], 'catwalk', cw, NaN, '%', 'spike-matched'); %#ok<AGROW>
        rows{end+1} = local_row([tag '_sig_matched'], 'ladder', ld, NaN, '%', 'spike-matched'); %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_SPIKE_MATCHED Significance rate per task after stratifying neurons into five spike-count bins.
%
% Both tasks are scored inside each bin and the bins are then averaged with the
% pooled bin occupancy as weights, so the two rates refer to the same firing
% distribution rather than to each task's own.
function [catwalkRate, ladderRate] = local_spike_matched(ref, prefix)
    analysed = local_analysed(ref, prefix);
    cond = local_condition(ref);
    sig = local_flag(ref, [prefix '_best_sig']);
    spikes = ref.numSPK_allsteps;
    use = analysed & isfinite(spikes);
    edges = prctile(spikes(use), [0 20 40 60 80 100]);
    edges(end) = edges(end) + 1;
    catwalkRate = 0; ladderRate = 0; weightTotal = 0;
    for b = 1:5
        inBin = use & spikes >= edges(b) & spikes < edges(b + 1);
        c = inBin & strcmp(cond, 'catwalk');
        l = inBin & strcmp(cond, 'ladder');
        if nnz(c) == 0 || nnz(l) == 0; continue; end
        w = nnz(inBin);
        catwalkRate = catwalkRate + w * mean(sig(c));
        ladderRate = ladderRate + w * mean(sig(l));
        weightTotal = weightTotal + w;
    end
    catwalkRate = 100 * catwalkRate / weightTotal;
    ladderRate = 100 * ladderRate / weightTotal;
end

%% LOCAL_YIELD Does the detected coupling fraction scale with how many neurons the session yielded?
function T = local_yield(ref)
    analysed = local_analysed(ref, 'PLS2_onset');
    cond = local_condition(ref);
    key = strcat(string(ref.Mouse), '|', string(ref.Recording), '|', string(cond));
    keys = unique(key(analysed));
    yield = zeros(numel(keys), 1);
    fracPls = zeros(numel(keys), 1);
    fracPsth = zeros(numel(keys), 1);
    for i = 1:numel(keys)
        use = analysed & key == keys(i);
        yield(i) = nnz(use);
        fracPls(i) = 100 * nnz(use & local_flag(ref, 'PLS2_onset_best_sig')) / yield(i);
        fracPsth(i) = 100 * nnz(use & local_flag(ref, 'PSTH_onset_best_sig')) / yield(i);
    end
    small = yield < 10;
    T = [ ...
        local_row('yield_min', 'all', min(yield), numel(yield), 'count', 'onset ref table'); ...
        local_row('yield_max', 'all', max(yield), numel(yield), 'count', 'onset ref table'); ...
        local_row('yield_r_pls', 'all', corr(yield, fracPls), numel(yield), 'r', 'Pearson'); ...
        local_row('yield_r_psth', 'all', corr(yield, fracPsth), numel(yield), 'r', 'Pearson'); ...
        local_row('yield_rho_pls', 'all', corr(yield, fracPls, 'type', 'Spearman'), numel(yield), 'rho', 'Spearman'); ...
        local_row('yield_rho_psth', 'all', corr(yield, fracPsth, 'type', 'Spearman'), numel(yield), 'rho', 'Spearman'); ...
        local_row('coupled_small_sessions_pls', 'all', mean(fracPls(small)), nnz(small), '%', '< 10 neurons'); ...
        local_row('coupled_large_sessions_pls', 'all', mean(fracPls(~small)), nnz(~small), '%', '>= 10 neurons'); ...
        local_row('coupled_small_sessions_psth', 'all', mean(fracPsth(small)), nnz(small), '%', '< 10 neurons'); ...
        local_row('coupled_large_sessions_psth', 'all', mean(fracPsth(~small)), nnz(~small), '%', '>= 10 neurons')];
end

%% LOCAL_DISTRIBUTIONS The binned distributions and per-recording points the figures plot.
%
% Every bar and every scatter point in the draft comes from a row here, so a
% figure can be checked against the data rather than trusted.
function T = local_distributions(ref)
    rows = {};
    cond = local_condition(ref);

    %% preferred-lag histograms, 100 ms bins, as a percentage of significant neurons
    edges = -450:100:450;
    specs = {'PLS2_onset', 'laghist_pls'; 'PSTH_onset', 'laghist_psth'};
    for s = 1:size(specs, 1)
        prefix = specs{s, 1}; tag = specs{s, 2};
        sig = local_analysed(ref, prefix) & local_flag(ref, [prefix '_best_sig']);
        for c = {'catwalk', 'ladder'}
            lags = ref.([prefix '_best_lag_ms'])(sig & strcmp(cond, c{1}));
            lags = lags(isfinite(lags));
            counts = histcounts(lags, edges);
            for b = 1:numel(counts)
                centre = (edges(b) + edges(b + 1)) / 2;
                rows{end+1} = local_row(sprintf('%s_%+05d', tag, centre), c{1}, ...
                    100 * counts(b) / numel(lags), numel(lags), '%', [prefix '_best_lag_ms']); %#ok<AGROW>
            end
        end
    end

    %% one point per recording: neurons yielded against the fraction called coupled
    analysed = local_analysed(ref, 'PLS2_onset');
    key = arrayfun(@(i) local_key3(ref.Mouse(i), ref.Recording(i), cond{i}), (1:height(ref))');
    for k = unique(key(analysed))'
        use = analysed & key == k;
        rows{end+1} = local_row(sprintf('yieldpoint_%s', strrep(char(k), '|', '_')), 'all', ...
            100 * nnz(use & local_flag(ref, 'PLS2_onset_best_sig')) / nnz(use), ...
            nnz(use), '%', 'PLS2_onset'); %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_LATERALITY Which body side wins each significant neuron's preferred channel.
function T = local_laterality(refOnset, refKin)
    rows = {};
    specs = {'PLS2_onset', refOnset, 'lat_onset_pls'; 'PSTH_onset', refOnset, 'lat_onset_psth'; ...
        'PLS2_kin', refKin, 'lat_kin_pls'};
    for s = 1:size(specs, 1)
        prefix = specs{s, 1}; ref = specs{s, 2}; tag = specs{s, 3};
        cond = local_condition(ref);
        sig = local_analysed(ref, prefix) & local_flag(ref, [prefix '_best_sig']);
        for c = {'catwalk', 'ladder'}
            use = find(sig & strcmp(cond, c{1}));
            right = 0; left = 0;
            for r = use'
                switch local_side(local_best_label(ref, prefix, r))
                    case 'R'; right = right + 1;
                    case 'L'; left = left + 1;
                end
            end
            n = right + left;
            rows{end+1} = [ ...
                local_row([tag '_n'], c{1}, n, n, 'count', prefix); ...
                local_row([tag '_right'], c{1}, right, n, 'count', prefix); ...
                local_row([tag '_right_pct'], c{1}, 100 * right / n, n, '%', prefix); ...
                local_row([tag '_index'], c{1}, (right - left) / n, n, 'index', prefix)]; %#ok<AGROW>
        end
    end
    T = vertcat(rows{:});
end

%% LOCAL_JOINTS Which joint wins each significant neuron's preferred kinematic channel.
function T = local_joints(refKin)
    cond = local_condition(refKin);
    sig = local_analysed(refKin, 'PLS2_kin') & local_flag(refKin, 'PLS2_kin_best_sig');
    rows = {};
    for c = {'catwalk', 'ladder'}
        use = find(sig & strcmp(cond, c{1}));
        counts = struct('hip', 0, 'knee', 0, 'ankle', 0);
        for r = use'
            label = lower(local_best_label(refKin, 'PLS2_kin', r));
            for j = {'hip', 'knee', 'ankle'}
                if contains(label, j{1}); counts.(j{1}) = counts.(j{1}) + 1; end
            end
        end
        n = numel(use);
        for j = {'hip', 'knee', 'ankle'}
            rows{end+1} = local_row(['joint_' j{1} '_pct'], c{1}, ...
                100 * counts.(j{1}) / n, n, '%', 'PLS2_kin preferred channel'); %#ok<AGROW>
        end
        rows{end+1} = local_row('joint_n_sig', c{1}, n, n, 'count', 'PLS2_kin'); %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_RHYTHM Rhythmicity against amplitude, raw and after matching for spike count.
function T = local_rhythm(ref, psth)
    cond = local_condition(ref);
    analysed = local_analysed(ref, 'PSTH_onset');
    rows = {};
    for c = {'catwalk', 'ladder'}
        use = analysed & strcmp(cond, c{1});
        rows{end+1} = [ ...
            local_row('modulation_index', c{1}, median(local_finite(ref.Modulation_index(use))), nnz(use), 'index', 'Modulation_index'); ...
            local_row('phaselock_metric', c{1}, median(local_finite(ref.Phaselock_metric(use))), nnz(use), 'resultant', 'Phaselock_metric'); ...
            local_row('peak_z', c{1}, median(local_finite(ref.PSTH_onset_best_score(use & local_flag(ref, 'PSTH_onset_best_sig')))), ...
                nnz(use), 'z', 'PSTH_onset_best_score')]; %#ok<AGROW>
    end

    %% is the modulation index simply a firing-rate proxy?
    for c = {'catwalk', 'ladder'}
        use = analysed & strcmp(cond, c{1}) & isfinite(ref.Modulation_index) & isfinite(ref.numSPK_allsteps);
        rows{end+1} = local_row('modulation_vs_spikes_rho', c{1}, ...
            corr(ref.Modulation_index(use), ref.numSPK_allsteps(use), 'type', 'Spearman'), ...
            nnz(use), 'rho', 'Spearman'); %#ok<AGROW>
    end

    %% event-locked response width, from the PSTH results themselves
    for c = {'runway', 'ladder'}
        widths = [];
        for i = 1:numel(psth)
            if ~strcmp(psth(i).condition, c{1}); continue; end
            if ~isfield(psth(i), 'peak_width_ms'); continue; end
            w = psth(i).peak_width_ms(psth(i).significant);
            widths = [widths; w(isfinite(w))]; %#ok<AGROW>
        end
        rows{end+1} = local_row('psth_width_median', local_scope(c{1}), median(widths), ...
            numel(widths), 'ms', 'psth results peak_width_ms'); %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_AMPLITUDE Does the kinematic model predict a particular step's size, or only the rhythm?
function T = local_amplitude(kinRun)
    S = readtable(fullfile(kinRun, 'tables', 'kinematic_step_amplitude_summary.tsv'), ...
        'FileType', 'text', 'Delimiter', '\t');
    rows = {};
    for s = 1:height(S)
        scope = local_scope(S.scope{s});
        rows{end+1} = [ ...
            local_row('amp_pairs', scope, S.n_pairs(s), S.n_pairs(s), 'count', 'kinematic_step_amplitude_summary.tsv'); ...
            local_row('amp_median_r', scope, S.median_r(s), S.n_pairs(s), 'r', 'kinematic_step_amplitude_summary.tsv'); ...
            local_row('amp_frac_positive', scope, 100 * S.frac_positive(s), S.n_pairs(s), '%', 'kinematic_step_amplitude_summary.tsv'); ...
            local_row('amp_sign_test_p', scope, S.sign_test_p(s), S.n_pairs(s), 'p', 'kinematic_step_amplitude_summary.tsv'); ...
            local_row('amp_signrank_p', scope, S.signrank_p(s), S.n_pairs(s), 'p', 'kinematic_step_amplitude_summary.tsv'); ...
            local_row('amp_n_sig_positive', scope, S.n_sig_positive(s), S.n_pairs(s), 'count', 'kinematic_step_amplitude_summary.tsv'); ...
            local_row('amp_n_sig_negative', scope, S.n_sig_negative(s), S.n_pairs(s), 'count', 'kinematic_step_amplitude_summary.tsv'); ...
            local_row('amp_neurons_any', scope, 100 * S.frac_neurons_any_tracking(s), S.n_neurons(s), '%', 'kinematic_step_amplitude_summary.tsv')]; %#ok<AGROW>
    end
    T = vertcat(rows{:});
end

%% LOCAL_OPTO Optotagged corticospinal neurons against untagged layer 5 neurons.
function T = local_opto(ref)
    analysed = local_analysed(ref, 'PLS2_onset') & local_analysed(ref, 'PSTH_onset');
    tagged = analysed & local_opto_flag(ref);
    untagged = analysed & ~local_opto_flag(ref);
    rows = { ...
        local_row('opto_n', 'all', nnz(tagged), nnz(analysed), 'count', 'optotagging'); ...
        local_row('opto_pls_sig', 'tagged', 100 * nnz(tagged & local_flag(ref, 'PLS2_onset_best_sig')) / nnz(tagged), nnz(tagged), '%', 'PLS2_onset'); ...
        local_row('opto_pls_sig', 'untagged', 100 * nnz(untagged & local_flag(ref, 'PLS2_onset_best_sig')) / nnz(untagged), nnz(untagged), '%', 'PLS2_onset'); ...
        local_row('opto_psth_sig', 'tagged', 100 * nnz(tagged & local_flag(ref, 'PSTH_onset_best_sig')) / nnz(tagged), nnz(tagged), '%', 'PSTH_onset'); ...
        local_row('opto_psth_sig', 'untagged', 100 * nnz(untagged & local_flag(ref, 'PSTH_onset_best_sig')) / nnz(untagged), nnz(untagged), '%', 'PSTH_onset'); ...
        local_row('opto_spikes', 'tagged', median(ref.numSPK_allsteps(tagged)), nnz(tagged), 'count', 'numSPK_allsteps'); ...
        local_row('opto_spikes', 'untagged', median(ref.numSPK_allsteps(untagged)), nnz(untagged), 'count', 'numSPK_allsteps')};
    T = vertcat(rows{:});
end

%% LOCAL_LOAD_KERNEL Every event-kernel results struct in a run, as a struct array.
function kernel = local_load_kernel(run)
    files = dir(fullfile(run, 'data', 'event_kernel', '*', 'event_kernel_*', 'results.mat'));
    kernel = struct([]);
    for i = 1:numel(files)
        S = load(fullfile(files(i).folder, files(i).name));
        fn = fieldnames(S);
        for f = 1:numel(fn)
            kernel(i).(fn{f}) = S.(fn{f});
        end
    end
end

%% LOCAL_LOAD_RESULTS Every results struct of one analysis in a run, as a struct array.
function results = local_load_results(run, analysis)
    files = dir(fullfile(run, 'data', analysis, '*', [analysis '_*'], 'results.mat'));
    results = struct([]);
    for i = 1:numel(files)
        S = load(fullfile(files(i).folder, files(i).name));
        fn = fieldnames(S);
        for f = 1:numel(fn)
            results(i).(fn{f}) = S.(fn{f});
        end
    end
end

%% LOCAL_NEWEST_REF The newest reference-table snapshot in a run's tables folder.
function T = local_newest_ref(run)
    d = dir(fullfile(run, 'tables', 'Ref_table_*.mat'));
    if isempty(d)
        error('csp_report_values:noRefTable', 'No Ref_table_*.mat under %s.', run);
    end
    [~, k] = max([d.datenum]);
    L = load(fullfile(d(k).folder, d(k).name), 'No_SS_Cluster_ID_Table');
    T = L.No_SS_Cluster_ID_Table;
end

%% LOCAL_ANALYSED Rows a given analysis prefix actually wrote.
function tf = local_analysed(ref, prefix)
    tf = local_flag(ref, [prefix '_updated']);
end

%% LOCAL_FLAG A reference-table logical column as a plain logical vector.
function tf = local_flag(ref, name)
    v = ref.(name);
    if iscell(v)
        tf = cellfun(@(x) ~isempty(x) && all(logical(x(1))), v);
    else
        tf = isfinite(v) & v ~= 0;
    end
end

%% LOCAL_OPTO_FLAG Optotagged rows, whatever type the column happens to hold.
function tf = local_opto_flag(ref)
    v = ref.optotagging;
    if iscell(v)
        tf = cellfun(@(x) ~isempty(x) && ~isequal(x, 0) && ~strcmpi(string(x), "0"), v);
    elseif isnumeric(v)
        tf = isfinite(v) & v ~= 0;
    else
        tf = v ~= 0;
    end
end

%% LOCAL_CONDITION Each row's task, from the legacy Behavior column.
function cond = local_condition(ref)
    cond = repmat({''}, height(ref), 1);
    cond(strcmpi(string(ref.Behavior), 'Catwalk')) = {'catwalk'};
    cond(strcmpi(string(ref.Behavior), 'Ladder')) = {'ladder'};
end

%% LOCAL_SIG_VECTOR One row's per-channel significance flags.
function v = local_sig_vector(ref, prefix, row)
    v = ref.([prefix '_sig_by_behavior']){row};
    v = logical(v(:)');
end

%% LOCAL_LABELS One row's channel labels.
function labels = local_labels(ref, prefix, row)
    labels = cellstr(ref.([prefix '_behavior_labels']){row});
    labels = labels(:)';
end

%% LOCAL_BEST_LABEL The label of one row's preferred (best significant) channel.
function label = local_best_label(ref, prefix, row)
    label = '';
    idx = ref.([prefix '_best_behavior'])(row);
    if ~isfinite(idx); return; end
    labels = local_labels(ref, prefix, row);
    if idx >= 1 && idx <= numel(labels)
        label = labels{round(idx)};
    end
end

%% LOCAL_SIDE 'R' or 'L' from an onset ('R swing') or kinematic ('right_hip') label.
function side = local_side(label)
    token = lower(label);
    if startsWith(token, 'r ') || startsWith(token, 'right')
        side = 'R';
    elseif startsWith(token, 'l ') || startsWith(token, 'left')
        side = 'L';
    else
        side = '';
    end
end

%% LOCAL_SCOPE Report-facing name for a condition token.
function scope = local_scope(condition)
    switch lower(condition)
        case 'runway'; scope = 'catwalk';
        otherwise;     scope = lower(condition);
    end
end

%% LOCAL_FINITE Finite entries of a vector.
function v = local_finite(v)
    v = v(isfinite(v));
end

%% LOCAL_ROW One value's row of the output table.
function T = local_row(tag, scope, value, n, units, source)
    T = table({tag}, {scope}, double(value), double(n), {units}, {source}, ...
        'VariableNames', {'tag', 'scope', 'value', 'n', 'units', 'source'});
end

%% LOCAL_PRINT Echo the values, grouped by tag, in a form easy to read against the draft.
function local_print(values)
    fprintf('\n%s\n', repmat('=', 1, 92));
    fprintf(' %-34s %-9s %12s %7s  %s\n', 'TAG', 'SCOPE', 'VALUE', 'N', 'UNITS');
    fprintf('%s\n', repmat('=', 1, 92));
    for i = 1:height(values)
        fprintf(' %-34s %-9s %12.4g %7d  %s\n', values.tag{i}, values.scope{i}, ...
            values.value(i), values.n(i), values.units{i});
    end
    fprintf('%s\n', repmat('=', 1, 92));
end

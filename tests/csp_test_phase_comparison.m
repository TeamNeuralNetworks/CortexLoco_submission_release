%% CSP_TEST_PHASE_COMPARISON Phase comparisons against hand-built answers, legacy_code and the frozen files.
%
%   report = csp_test_phase_comparison()
%
% Checks, on a small hand-built table and maps, the modulation index, the peak
% bin and the group flags with known answers; the chi-square and circular
% common-median helpers against legacy_code's chisquare, circ_cmtest, circ_mean
% and circ_r; and on the frozen manuscript files the group sizes (21/109 runway
% and 30/99 ladder phase locked), the t-test and the Venn bookkeeping.
%
% Needs the Statistics and Machine Learning Toolbox and the frozen matrices and
% reference table under results/.
%
% Author: Charlotte Bichara

function report = csp_test_phase_comparison()
    checks = {};

    %% hand-built maps: one stride-modulated neuron and one flat neuron per task
    [T, M, p] = local_synthetic();
    out = csp_phase_comparison(T, M, p);
    n = out.neurons;
    run = n(n.condition == "runway", :);

    % neuron 1: peak bin 6 of 12 (value 10, neighbours 1): window 5..7 averages 4, baseline 1
    checks{end+1} = local_check('peak is the mean over +/- nBins/12 bins around the maximum', ...
        abs(run.peak_fr(1) - 4) < 1e-12);
    checks{end+1} = local_check('baseline is the mean of the lowest third of the bins', ...
        abs(run.baseline_fr(1) - 1) < 1e-12);
    checks{end+1} = local_check('modulation index = (1 - baseline / peak) * 100', ...
        abs(run.mod_index(1) - 75) < 1e-9);
    checks{end+1} = local_check('a flat profile has a zero modulation index', ...
        abs(run.mod_index(2)) < 1e-12);
    checks{end+1} = local_check('the z-scored peak sits at bin 6 for the modulated neuron, none for the flat one', ...
        run.peak_bin(1) == 6 && run.peak_bin(2) == 0);

    % runway neuron 1 has 30 spikes and passes every filter; neuron 2 has 19 spikes and none
    checks{end+1} = local_check('stride modulation needs more than 20 spikes and an index above 50', ...
        run.stride_mod(1) && ~run.stride_mod(2));
    checks{end+1} = local_check('phase locked = p < 0.05 with at least 20 spikes', ...
        run.phase_locked(1) && ~run.phase_locked(2));
    checks{end+1} = local_check('the all-neuron phase-locked flag ignores the spike filter', ...
        run.phase_locked_all(2) == (T.Phaselock_metricP(2) < 0.05));
    checks{end+1} = local_check('event locked = a significant onset with at least 20 spikes', ...
        run.event_locked(1) && ~run.event_locked(2));
    lad = n(n.condition == "ladder", :);
    checks{end+1} = local_check('exactly 20 spikes: phase and event locked but not stride modulated', ...
        lad.phase_locked(2) && lad.event_locked(2) && ~lad.stride_mod(2) && lad.mod_index(2) > 50);
    checks{end+1} = local_check('Venn regions add up to the group sizes', ...
        local_venn_consistent(out));

    % a map that does not belong to the table is refused
    bad = M; bad.maps_runway{1}{1} = bad.maps_runway{1}{1}(1, :);
    checks{end+1} = local_check('maps and table of different sizes are refused', ...
        local_throws(@() csp_phase_comparison(T, bad, p)));

    %% helpers against legacy_code
    here = fileparts(mfilename('fullpath'));
    fnDir = fullfile(fileparts(here), 'legacy_code', 'functions');
    addpath(fnDir);
    cleanup = onCleanup(@() rmpath(fnDir));

    checks{end+1} = local_check('chi-square p equals legacy_code chisquare (9 of 20 against 3 of 9)', ...
        abs(local_chi2_p(9, 20, 3, 9) - chisquare(9, 20, 3, 9)) < 1e-14);

    rng(7);
    a1 = mod(0.9 + 0.5 * randn(25, 1), 2*pi);
    a2 = mod(2.1 + 0.6 * randn(31, 1), 2*pi);
    [pRef, ~, PRef] = circ_cmtest(a1, a2);
    S = csp_circular_compare(a1, a2);
    checks{end+1} = local_check('common-median test equals circ_cmtest (odd and even pooled size)', ...
        abs(S.p_value - pRef) < 1e-12 && abs(S.statistic_P - PRef) < 1e-10);
    a3 = a2(1:30);
    [pRef2, ~, PRef2] = circ_cmtest(a1, a3);
    S2 = csp_circular_compare(a1, a3);
    checks{end+1} = local_check('common-median test equals circ_cmtest on an even pooled sample', ...
        abs(S2.p_value - pRef2) < 1e-12 && abs(S2.statistic_P - PRef2) < 1e-10);
    checks{end+1} = local_check('circular mean and resultant length equal circ_mean and circ_r', ...
        abs(mod(deg2rad(S.mean_deg(1)), 2*pi) - mod(circ_mean(a1), 2*pi)) < 1e-9 && ...
        abs(S.R(1) - circ_r(a1)) < 1e-12);

    %% frozen manuscript files
    q = csp_params_phase_compare();
    paths = csp_paths();
    loaded = load(fullfile(paths.dataRoot, 'results', q.ref_table_file), 'No_SS_Cluster_ID_Table');
    F = loaded.No_SS_Cluster_ID_Table;
    full = csp_phase_comparison(F, csp_load_phase_matrices(q), q);
    c = full.counts;
    checks{end+1} = local_check('109 runway and 99 ladder neurons, the table rows of each task', ...
        c.n_neurons(1) == 109 && c.n_neurons(2) == 99 && ...
        sum(strcmp(F.Behavior, 'Catwalk')) == 109 && sum(strcmp(F.Behavior, 'Ladder')) == 99);
    checks{end+1} = local_check('21/109 runway and 30/99 ladder neurons phase locked', ...
        c.n_phase_locked_all(1) == 21 && c.n_phase_locked_all(2) == 30);
    checks{end+1} = local_check('every neuron maps to a distinct table row', ...
        numel(unique(full.neurons.table_row)) == height(full.neurons));
    checks{end+1} = local_check('recording and cluster id of each neuron match its table row', ...
        isequal(full.neurons.cluster_id, F.Cluster_ID(full.neurons.table_row)) && ...
        isequal(full.neurons.recording, F.Recording(full.neurons.table_row)));
    checks{end+1} = local_check('Venn regions add up to the group sizes (frozen files)', ...
        local_venn_consistent(full));

    pr = full.proportions;
    checks{end+1} = local_check('phase-locked share test on the frozen files equals legacy_code chisquare', ...
        abs(pr.p_chi2(1) - chisquare(21, 109, 30, 99)) < 1e-14 && ...
        abs(pr.p_chi2(2) - chisquare(pr.runway_locked(2), pr.runway_total(2), pr.ladder_locked(2), pr.ladder_total(2))) < 1e-14);
    yRun = F.Zscore_phase_lock(full.neurons.table_row(full.neurons.condition == "runway" & full.neurons.phase_locked));
    yLad = F.Zscore_phase_lock(full.neurons.table_row(full.neurons.condition == "ladder" & full.neurons.phase_locked));
    [~, pRef3] = ttest2(yRun, yLad);
    checks{end+1} = local_check('amplitude t-test equals ttest2 on the phase-locked neurons', ...
        abs(full.amplitude.p_ttest - pRef3) < 1e-14 && full.amplitude.runway_n == 21 && full.amplitude.ladder_n == 30);

    sel1 = F.Phaselock_metricP < 0.05 & strcmp(F.Behavior, 'Catwalk');
    sel2 = F.Phaselock_metricP < 0.05 & strcmp(F.Behavior, 'Ladder');
    ph1 = cellfun(@(x) x(find(~isnan(x), 1)), F.prefPhaseP(sel1));
    ph2 = cellfun(@(x) x(find(~isnan(x), 1)), F.prefPhaseP(sel2));
    [pRef4, ~, PRef4] = circ_cmtest(ph1, ph2);
    checks{end+1} = local_check('preferred-phase test equals circ_cmtest on the manuscript selection', ...
        abs(full.circular.p_value - pRef4) < 1e-12 && abs(full.circular.statistic_P - PRef4) < 1e-10 && ...
        full.circular.per_task.n(1) == numel(ph1) && full.circular.per_task.n(2) == numel(ph2));

    %% neurons recorded in both tasks, against the manuscript script's positional pairing
    pairedRecs = intersect(q.recordings_runway, q.recordings_ladder);
    inRec = @(task) F(ismember(F.Recording, pairedRecs) & strcmp(F.Behavior, task), :);
    cat = inRec('Catwalk'); lad = inRec('Ladder');
    pc = cat.Phaselock_metricP; pl = lad.Phaselock_metricP;
    pp = full.paired;
    checks{end+1} = local_check('the paired neurons are those of the shared recordings, same cluster in both tasks', ...
        height(pp.neurons) == height(cat) && isequal(cat.Cluster_ID, lad.Cluster_ID) && ...
        isequal(sort(pp.neurons.cluster_id), sort(cat.Cluster_ID)));
    % a missing p value (no phase test) counts as not locked
    lockRun = pc < 0.05; lockLad = pl < 0.05;
    checks{end+1} = local_check('paired counts of locked in both / runway only / ladder only / neither', ...
        pp.counts.locked_both == sum(lockRun & lockLad) && ...
        pp.counts.runway_only == sum(lockRun & ~lockLad) && ...
        pp.counts.ladder_only == sum(~lockRun & lockLad) && ...
        pp.counts.neither == sum(~lockRun & ~lockLad) && pp.counts.n_paired == height(cat));
    % first valid preferred phase of each neuron, NaN when it has none
    firstPhase = @(c) cellfun(@local_first_phase, c);
    shiftRef = angle(exp(1i * (firstPhase(lad.prefPhaseP) - firstPhase(cat.prefPhaseP))));
    selBoth = pc < 0.05 & pl < 0.05;
    selNot = ~isnan(pc) & ~isnan(pl) & (pc >= 0.05 | pl >= 0.05);
    checks{end+1} = local_check('share of shifts above 60 degrees equals the script on both sets', ...
        abs(pp.summary.pct_large_shift(1) - 100 * mean(abs(shiftRef(selNot)) > deg2rad(60))) < 1e-12 && ...
        abs(pp.summary.pct_large_shift(2) - 100 * mean(abs(shiftRef(selBoth)) > deg2rad(60))) < 1e-12 && ...
        pp.summary.n_shift(1) == nnz(selNot) && pp.summary.n_shift(2) == nnz(selBoth));

    %% Sankey flows: pairs matched on (recording, cluster id), not on cluster id alone
    evCat = cellfun(@(x) any(x == 1), cat.PSTH_onset_sig_by_behavior);
    evLad = cellfun(@(x) any(x == 1), lad.PSTH_onset_sig_by_behavior);
    flowOf = @(m, pop) pp.flows.n(pp.flows.measure == m & pp.flows.population == pop)';
    checks{end+1} = local_check('phase flows are 5 / 5 / 3 / 34 and event flows 9 / 3 / 8 / 27 (n = 47)', ...
        isequal(flowOf("phase", "all"), [sum(lockRun & lockLad), sum(lockRun & ~lockLad), sum(~lockRun & lockLad), sum(~lockRun & ~lockLad)]) && ...
        isequal(flowOf("event", "all"), [sum(evCat & evLad), sum(evCat & ~evLad), sum(~evCat & evLad), sum(~evCat & ~evLad)]) && ...
        isequal(flowOf("phase", "all"), [5 5 3 34]) && isequal(flowOf("event", "all"), [9 3 8 27]));
    % cluster ids 7, 54 and 66 occur in two recordings each: matching on the id alone pairs 50, not 47
    idCat = cat.Cluster_ID; idLad = lad.Cluster_ID;
    naive = numel(intersect(idCat(lockRun), idLad(lockLad))) + numel(intersect(idCat(lockRun), idLad(~lockLad))) + ...
            numel(intersect(idCat(~lockRun), idLad(lockLad))) + numel(intersect(idCat(~lockRun), idLad(~lockLad)));
    checks{end+1} = local_check('matching on the cluster id alone would count 50 pairs: the pipeline counts 47', ...
        naive == 50 && sum(flowOf("phase", "all")) == 47);
    checks{end+1} = local_check('optotagged pairs: 5 neurons, none lost to the cluster-id collision', ...
        sum(flowOf("phase", "optotagged")) == 5 && sum(flowOf("event", "optotagged")) == 5);

    %% profiles handed to the figures
    nRun = c.n_neurons(1);
    checks{end+1} = local_check('z and firing-rate maps have one row per neuron, 31 runway and 44 ladder bins', ...
        isequal(size(full.z_maps.runway), [nRun 31]) && isequal(size(full.fr_maps.runway), [nRun 31]) && ...
        isequal(size(full.z_maps.ladder), [c.n_neurons(2) 44]) && isequal(size(full.fr_maps.ladder), [c.n_neurons(2) 44]));
    checks{end+1} = local_check('the neuron table carries the depth of every neuron', ...
        all(isfinite(full.neurons.depth)));

    %% circular smoothing
    spike = zeros(1, 10); spike(1) = 1;
    checks{end+1} = local_check('smoothing wraps around the cycle (span 3 spreads bin 1 onto bins 10 and 2)', ...
        max(abs(csp_circular_smooth(spike, 3) - [1/3 1/3 0 0 0 0 0 0 0 1/3])) < 1e-15);
    checks{end+1} = local_check('an even span is reduced by one, as smooth does', ...
        isequal(csp_circular_smooth(spike, 4), csp_circular_smooth(spike, 3)));

    %% the seven figures draw from the frozen results
    transition = struct('runway', 0.34, 'ladder', 0.30);
    style = csp_figure_style();
    drawers = {@() csp_fig_phase_z_heatmap(full, transition, style), ...
               @() csp_fig_phase_groups_heatmap(full, transition, style), ...
               @() csp_fig_phase_modulation(full, style), ...
               @() csp_fig_phase_proportions(full, style), ...
               @() csp_fig_phase_amplitude(full, style), ...
               @() csp_fig_phase_venn(full, style), ...
               @() csp_fig_phase_polar(full, transition, style), ...
               @() csp_fig_phase_paired_heatmaps(full, transition, style), ...
               @() csp_fig_phase_paired_shift(full, style), ...
               @() csp_fig_paired_sankey(full, style), ...
               @() csp_fig_paired_sankey(full, style, 'measure', 'event', 'population', 'optotagged')};
    drawn = true;
    for i = 1:numel(drawers)
        try
            fig = drawers{i}();
            drawn = drawn && isgraphics(fig);
            close(fig);
        catch
            drawn = false;
        end
    end
    checks{end+1} = local_check('the nine phase figures draw without error', drawn);

    %% report
    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_phase_comparison ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_phase_comparison:failed', '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_SYNTHETIC One recording per task, two neurons each, with known modulation.
function [T, M, p] = local_synthetic()
    rng(3);
    nBins = 12;
    p = csp_params_phase_compare('recordings_runway', 1, 'recordings_ladder', 2);

    % neuron 1: a spike of 10 at bin 6 over a floor of 1; neuron 2: flat at 1
    peaked = ones(1, nBins); peaked(6) = 10;
    flat = ones(1, nBins);
    maps = [peaked; flat];
    mapsLad = [flat; peaked];
    nulls = cell(1, 2);
    for k = 1:2
        nulls{k} = 1 + 0.1 * randn(200, nBins);     % shuffled profiles around the floor
    end

    M = struct('maps_runway', {{{maps}}}, 'maps_ladder', {{{mapsLad}}}, ...
        'null_runway', {{{nulls}}}, 'null_ladder', {{{nulls}}});

    % four table rows, runway then ladder; ladder neuron 2 has exactly 20 spikes and the peaked map
    Recording = [1; 1; 2; 2];
    Behavior = {'Catwalk'; 'Catwalk'; 'Ladder'; 'Ladder'};
    Cluster_ID = [10; 11; 10; 11];
    numSPK_allsteps = [30; 19; 30; 20];
    Phaselock_metric = [0.5; 0.1; 0.5; 0.1];
    Phaselock_metricP = [0.01; 0.01; 0.01; 0.01];
    prefPhaseP = {[1 NaN]; [NaN NaN]; [2 NaN]; [NaN NaN]};
    Zscore_phase_lock = [3; 1; 4; 1];
    PSTH_onset_sig_by_behavior = {[1 0 0 0]; [1 0 0 0]; [0 1 0 0]; [0 1 0 0]};
    optotagging = [1; 0; 0; 0];
    T = table(Recording, Behavior, Cluster_ID, numSPK_allsteps, Phaselock_metric, ...
        Phaselock_metricP, prefPhaseP, Zscore_phase_lock, PSTH_onset_sig_by_behavior, optotagging);
end

%% LOCAL_FIRST_PHASE First valid preferred phase of a neuron, NaN when it has none.
function phi = local_first_phase(x)
    phi = NaN;
    k = find(~isnan(x), 1);
    if ~isempty(k)
        phi = x(k);
    end
end

%% LOCAL_VENN_CONSISTENT True when each set equals the sum of its Venn regions, for both tasks.
function ok = local_venn_consistent(out)
    ok = true;
    for t = {'runway', 'ladder'}
        n = out.neurons(out.neurons.condition == t{1}, :);
        v = out.venn.(t{1});
        ok = ok && sum(n.stride_mod) == v(1) + v(4) + v(5) + v(7) ...
                && sum(n.phase_locked) == v(2) + v(4) + v(6) + v(7) ...
                && sum(n.event_locked) == v(3) + v(5) + v(6) + v(7);
    end
end

%% LOCAL_CHI2_P Chi-square p of two proportions, from the public statistics function.
function p = local_chi2_p(n1, N1, n2, N2)
    T = csp_proportion_test(n1, N1, n2, N2);
    p = T.p_chi2;
end

%% LOCAL_THROWS True when the function handle raises an error.
function tf = local_throws(fn)
    tf = false;
    try
        fn();
    catch
        tf = true;
    end
end

%% LOCAL_CHECK One named pass/fail row of the report.
function c = local_check(name, passed)
    c = struct('check', string(name), 'passed', logical(passed));
end

%% CSP_PHASE_COMPARISON Runway-vs-ladder comparisons of step-cycle phase locking and stride modulation.
%
%   out = csp_phase_comparison(refTable, matrices)
%   out = csp_phase_comparison(refTable, matrices, csp_params_phase_compare('stride_mod_threshold', 40))
%
% Statistics only, no drawing. It consumes the manuscript's frozen reference table
% (columns Phaselock_metric, Phaselock_metricP, prefPhaseP, Zscore_phase_lock, ...)
% and the frozen phase-binned firing-rate maps with their shuffled nulls
% (csp_load_phase_matrices), and reproduces what legacy_code's
% Analysis_stride_mod and Analysis_phase_Lock6 report:
%
%   stride modulation   per neuron, modulation index = 1 - baseline / peak of the
%                       firing rate over the phase bins; stride modulated when the
%                       index exceeds the threshold (50 %) and the neuron has more
%                       than 20 spikes. The z-scored profile against the shuffled
%                       nulls gives the neuron's peak bin (0 if |z| < 1.96).
%   groups              stride modulated, phase locked (p < 0.05, >= 20 spikes) and
%                       event locked (PSTH onset significant, >= 20 spikes) sets per
%                       task, with the seven exclusive Venn regions.
%   proportions         chi-square test of the share of phase-locked neurons between
%                       tasks, over all neurons and over optotagged neurons only.
%                       Counted over every neuron of the task, with no spike filter,
%                       as the manuscript script does.
%   amplitude           equal-variance two-sample t-test of
%                       Zscore_phase_lock between the phase-locked neurons of the
%                       two tasks, plus a Kolmogorov-Smirnov normality check.
%   circular            preferred phase of the phase-locked neurons (first valid
%                       preferred phase per neuron): circular mean and resultant
%                       length per task and the circular common-median test (Fisher,
%                       1995) between tasks. The manuscript script labels this test
%                       "Mardia-Watson-Wheeler" in its comments, but the function it
%                       calls (circ_cmtest) is the common-median test; both names
%                       appear in this output so the text can be checked.
%
% INPUTS
%   refTable   frozen reference table (No_SS_Cluster_ID_Table)
%   matrices   struct from csp_load_phase_matrices
%   params     csp_params_phase_compare() (default)
%
% OUTPUT  struct with fields
%   .neurons      one row per neuron of the matrices (both tasks)
%   .counts       one row per task: neurons, stride modulated, phase locked, ...
%   .venn         seven exclusive regions of stride / phase / event locked, per task
%   .proportions  chi-square tests of the phase-locked share
%   .amplitude    t-test of the locking amplitude
%   .circular     per-task circular summaries and the between-task test
%   .paired       the neurons recorded in both tasks (same recording, same cluster id):
%                 .neurons one row per pair, .counts how many are phase locked in
%                 both / one / neither task, .summary the runway-to-ladder shift of
%                 the preferred phase, .flows the runway-to-ladder transitions of
%                 phase and event locking (all and optotagged pairs) behind the
%                 Sankey diagrams. Pairs are matched on (recording, cluster id).
%   .z_maps       z-scored phase profile of every neuron, one [neurons x bins] matrix
%                 per task (.runway, .ladder), rows in the order of .neurons
%   .fr_maps      phase-binned firing rate of every neuron (first iteration), same layout
%   .params     the parameters used
%
% Author: Charlotte Bichara

function out = csp_phase_comparison(refTable, matrices, params)
    arguments
        refTable table
        matrices struct
        params struct = csp_params_phase_compare()
    end

    %% describe the two tasks (runway is the manuscript's catwalk)
    tasks = struct( ...
        'id',    {'runway', 'ladder'}, ...
        'label', {'Catwalk', 'Ladder'}, ...
        'recs',  {params.recordings_runway, params.recordings_ladder}, ...
        'maps',  {matrices.maps_runway, matrices.maps_ladder}, ...
        'nulls', {matrices.null_runway, matrices.null_ladder});

    %% per-neuron quantities, task by task
    perTask = cell(1, 2);
    zMaps = struct();
    frMaps = struct();
    for c = 1:2
        [perTask{c}, zMaps.(tasks(c).id), frMaps.(tasks(c).id)] = ...
            local_task_neurons(refTable, tasks(c), params);
    end
    neurons = vertcat(perTask{:});

    %% group sizes per task
    counts = local_counts(neurons, tasks);

    %% exclusive Venn regions of stride modulated / phase locked / event locked
    venn = local_venn(neurons, tasks);

    %% share of phase-locked neurons, runway against ladder
    proportions = local_proportions(neurons);

    %% locking amplitude of the phase-locked neurons, runway against ladder
    amplitude = local_amplitude(neurons);

    %% preferred phase of the phase-locked neurons
    circular = local_circular(neurons, tasks);

    %% neurons recorded in both tasks, compared with themselves
    paired = local_paired(neurons, params);

    out = struct('neurons', neurons, 'counts', counts, 'venn', venn, ...
        'proportions', proportions, 'amplitude', amplitude, 'circular', circular, 'paired', paired, ...
        'z_maps', zMaps, 'fr_maps', frMaps, 'params', params);
end

%% LOCAL_TASK_NEURONS One table row per neuron of one task, from the frozen maps and table, with its z-scored and raw profiles.
function [T, Z, FR] = local_task_neurons(refTable, task, params)
    nSlot = numel(task.maps{1});
    nIter = numel(task.maps);
    rows = cell(1, nSlot);
    zRows = cell(1, nSlot);
    frRows = cell(1, nSlot);

    for slot = 1:nSlot
        recNum = task.recs(slot);
        M1 = task.maps{1}{slot};
        if recNum == 0 || isempty(M1)
            continue
        end

        %% table rows of this recording and task, in the order of the maps
        lines = find(refTable.Recording == recNum & strcmp(refTable.Behavior, task.label));
        nClu = size(M1, 1);
        if numel(lines) ~= nClu
            error('csp_phase_comparison:rowMismatch', ...
                ['%s slot %d (recording %d): %d map rows but %d table rows. The maps ' ...
                 'and the table are not from the same run.'], task.id, slot, recNum, nClu, numel(lines));
        end
        nBins = size(M1, 2);

        %% mean of the maps across iterations, for the z-scored profile
        allMaps = cell(1, nIter);
        for it = 1:nIter
            allMaps{it} = task.maps{it}{slot};
        end
        meanMap = mean(cat(3, allMaps{:}), 3);

        %% stride modulation index and z-scored peak, neuron by neuron
        modIndex = nan(nClu, 1); peakFr = nan(nClu, 1); baseFr = nan(nClu, 1);
        peakZ = nan(nClu, 1); peakBin = zeros(nClu, 1);
        zProfiles = nan(nClu, nBins);
        for k = 1:nClu
            % peak window: +/- nBins/12 around the maximum, clipped to the cycle
            profile = M1(k, :);
            winAdded = round(nBins / params.peak_window_divisor);
            [~, pk] = max(profile);
            if pk <= winAdded
                win = 1:pk + winAdded;
            elseif nBins - pk < winAdded
                win = pk - winAdded:nBins;
            else
                win = pk - winAdded:pk + winAdded;
            end
            peakFr(k) = mean(profile(win));
            % baseline: mean of the lowest third of the bins
            sorted = sort(profile);
            baseFr(k) = mean(sorted(1:floor(nBins * params.baseline_fraction)));
            modIndex(k) = (1 - baseFr(k) / peakFr(k)) * 100;

            % z-score of the mean profile against the shuffled profiles
            allNulls = cell(nIter, 1);
            for it = 1:nIter
                allNulls{it} = task.nulls{it}{slot}{k};
            end
            allNulls = cell2mat(allNulls);
            z = (meanMap(k, :) - mean(allNulls, 1)) ./ std(allNulls, [], 1);
            zProfiles(k, :) = z;
            [peakZ(k), peakBin(k)] = max(z);
            if isnan(peakZ(k)) || (peakZ(k) > -params.z_threshold && peakZ(k) < params.z_threshold)
                peakBin(k) = 0;
            end
        end

        %% columns copied from the reference table
        nSpikes = refTable.numSPK_allsteps(lines);
        pPhase = refTable.Phaselock_metricP(lines);
        prefPhase = nan(nClu, 1);
        for k = 1:nClu
            ph = refTable.prefPhaseP{lines(k)};
            ph = ph(~isnan(ph));
            if ~isempty(ph)
                prefPhase(k) = ph(1);
            end
        end
        eventLocked = cellfun(@(x) any(x == 1), refTable.PSTH_onset_sig_by_behavior(lines));
        opto = refTable.optotagging(lines);
        opto = ~isnan(opto) & opto ~= 0;
        % depth along the probe, first entry of the neuron's coordinates
        % (NaN when the table has no Coordinates column)
        depth = nan(nClu, 1);
        if ismember('Coordinates', refTable.Properties.VariableNames)
            depth = cellfun(@(c) c(1), refTable.Coordinates(lines));
        end

        %% decide the groups the way the manuscript script does
        strideMod = modIndex > params.stride_mod_threshold & nSpikes > params.min_spikes;
        phaseLockedAll = pPhase < params.alpha;
        phaseLocked = pPhase < params.alpha & nSpikes >= params.min_spikes;
        eventLockedAll = eventLocked(:);                        % no spike filter
        eventLocked = eventLocked(:) & nSpikes >= params.min_spikes;

        rows{slot} = table( ...
            repmat(string(task.id), nClu, 1), lines(:), repmat(recNum, nClu, 1), ...
            refTable.Cluster_ID(lines), nSpikes, opto, modIndex, peakFr, baseFr, ...
            peakZ, peakBin, refTable.Phaselock_metric(lines), pPhase, prefPhase, ...
            refTable.Zscore_phase_lock(lines), strideMod, phaseLockedAll, phaseLocked, eventLocked, depth(:), eventLockedAll, ...
            'VariableNames', {'condition', 'table_row', 'recording', 'cluster_id', ...
            'n_spikes', 'optotagged', 'mod_index', 'peak_fr', 'baseline_fr', ...
            'peak_z', 'peak_bin', 'locking', 'p_phase', 'pref_phase', ...
            'zscore_phase_lock', 'stride_mod', 'phase_locked_all', 'phase_locked', ...
            'event_locked', 'depth', 'event_locked_all'});
        zRows{slot} = zProfiles;
        frRows{slot} = M1;
    end
    T = vertcat(rows{:});
    Z = vertcat(zRows{:});
    FR = vertcat(frRows{:});
end

%% LOCAL_COUNTS Group sizes per task.
function C = local_counts(neurons, tasks)
    C = table();
    for c = 1:2
        n = neurons(neurons.condition == tasks(c).id, :);
        C = [C; table(string(tasks(c).id), height(n), sum(n.stride_mod), ...
            sum(n.phase_locked), sum(n.event_locked), sum(n.phase_locked_all), ...
            sum(n.optotagged), sum(n.optotagged & n.phase_locked_all), ...
            'VariableNames', {'condition', 'n_neurons', 'n_stride_mod', ...
            'n_phase_locked', 'n_event_locked', 'n_phase_locked_all', ...
            'n_optotagged', 'n_optotagged_phase_locked_all'})]; %#ok<AGROW>
    end
end

%% LOCAL_VENN Exclusive counts of the three neuron sets (A stride, B phase, C event) per task.
function V = local_venn(neurons, tasks)
    names = {'A only (stride modulated)'; 'B only (phase locked)'; 'C only (event locked)'; ...
             'A and B only'; 'A and C only'; 'B and C only'; 'A and B and C'};
    V = table(names, 'VariableNames', {'region'});
    for c = 1:2
        n = neurons(neurons.condition == tasks(c).id, :);
        A = n.stride_mod; B = n.phase_locked; C = n.event_locked;
        V.(tasks(c).id) = [sum(A & ~B & ~C); sum(B & ~A & ~C); sum(C & ~A & ~B); ...
                           sum(A & B & ~C); sum(A & C & ~B); sum(B & C & ~A); sum(A & B & C)];
    end
end

%% LOCAL_PROPORTIONS Chi-square test of the phase-locked share between tasks, all and optotagged.
function P = local_proportions(neurons)
    run = neurons(neurons.condition == "runway", :);
    lad = neurons(neurons.condition == "ladder", :);
    sets = {'all neurons', run.phase_locked_all, lad.phase_locked_all; ...
            'optotagged neurons', run.phase_locked_all(run.optotagged), lad.phase_locked_all(lad.optotagged)};
    P = table();
    for i = 1:size(sets, 1)
        n1 = sum(sets{i, 2}); N1 = numel(sets{i, 2});
        n2 = sum(sets{i, 3}); N2 = numel(sets{i, 3});
        P = [P; table(string(sets{i, 1}), n1, N1, n2, N2, csp_proportion_test(n1, N1, n2, N2).p_chi2, ...
            'VariableNames', {'population', 'runway_locked', 'runway_total', ...
            'ladder_locked', 'ladder_total', 'p_chi2'})]; %#ok<AGROW>
    end
end

%% LOCAL_AMPLITUDE Locking amplitude of the phase-locked neurons: t-test between tasks and a normality check.
function A = local_amplitude(neurons)
    yRun = neurons.zscore_phase_lock(neurons.condition == "runway" & neurons.phase_locked);
    yLad = neurons.zscore_phase_lock(neurons.condition == "ladder" & neurons.phase_locked);

    % too few phase-locked neurons in a task: the tests are undefined, return NaN
    pKs = NaN; pT = NaN; ci = [NaN NaN]; stats = struct('tstat', NaN, 'df', NaN);
    if numel(yRun) >= 2 && numel(yLad) >= 2
        % normality of the ladder amplitudes, standardised, as the manuscript script checks
        [~, pKs] = kstest((yLad - mean(yLad)) / std(yLad));
        [~, pT, ci, stats] = ttest2(yRun, yLad);
    end

    A = table(numel(yRun), mean(yRun, 'omitnan'), std(yRun, 'omitnan'), ...
        numel(yLad), mean(yLad, 'omitnan'), std(yLad, 'omitnan'), ...
        stats.tstat, stats.df, pT, ci(1), ci(2), pKs, ...
        'VariableNames', {'runway_n', 'runway_mean', 'runway_sd', 'ladder_n', ...
        'ladder_mean', 'ladder_sd', 't', 'df', 'p_ttest', 'ci_low', 'ci_high', ...
        'p_ks_ladder_normality'});
end

%% LOCAL_CIRCULAR Circular summaries of the preferred phases and the common-median test between tasks.
function S = local_circular(neurons, tasks)
    phases = cell(1, 2);
    nNoPhase = zeros(1, 2);
    for c = 1:2
        sel = neurons.condition == tasks(c).id & neurons.p_phase < 0.05;
        ph = neurons.pref_phase(sel);
        nNoPhase(c) = sum(isnan(ph));      % phase-locked rows without a valid preferred phase
        phases{c} = ph(~isnan(ph));
    end

    cmp = csp_circular_compare(phases{1}, phases{2});
    perTask = table(string({tasks.id})', cmp.n', nNoPhase', cmp.mean_deg', cmp.R', ...
        'VariableNames', {'condition', 'n', 'n_without_phase', 'mean_phase_deg', 'R'});
    S = struct('per_task', perTask, 'test', 'circular common-median test (Fisher 1995)', ...
        'statistic_P', cmp.statistic_P, 'p_value', cmp.p_value, 'small_sample', cmp.small_sample, ...
        'note', ['the manuscript script comments call this Mardia-Watson-Wheeler; ' ...
                 'the function it calls (circ_cmtest) is the common-median test']);
end

%% LOCAL_PAIRED Neurons recorded in both tasks: who is phase locked where, and how far the preferred phase moves.
% A pair is the same cluster of the same recording in both tasks. Locked means
% p < alpha with no spike filter, as in the manuscript script. The shift is the
% preferred phase on the ladder minus the one on the runway, wrapped to [-pi, pi].
function P = local_paired(neurons, params)
    %% match the runway and ladder rows of the same cluster of the same recording
    run = find(neurons.condition == "runway");
    lad = find(neurons.condition == "ladder");
    keyRun = neurons.recording(run) * 1e6 + neurons.cluster_id(run);
    keyLad = neurons.recording(lad) * 1e6 + neurons.cluster_id(lad);
    [isPaired, at] = ismember(keyRun, keyLad);
    rowRun = run(isPaired);
    rowLad = lad(at(isPaired));

    %% per-pair quantities
    pRun = neurons.p_phase(rowRun);
    pLad = neurons.p_phase(rowLad);
    lockedRun = pRun < params.alpha;
    lockedLad = pLad < params.alpha;
    prefRun = neurons.pref_phase(rowRun);
    prefLad = neurons.pref_phase(rowLad);
    shift = angle(exp(1i * (prefLad - prefRun)));       % NaN when either phase is missing
    large = abs(shift) > deg2rad(params.shift_threshold_deg);

    pairs = table(neurons.recording(rowRun), neurons.cluster_id(rowRun), rowRun, rowLad, ...
        pRun, pLad, lockedRun, lockedLad, lockedRun & lockedLad, pRun >= params.alpha | pLad >= params.alpha, ...
        prefRun, prefLad, shift, large, ...
        'VariableNames', {'recording', 'cluster_id', 'row_runway', 'row_ladder', 'p_runway', ...
        'p_ladder', 'locked_runway', 'locked_ladder', 'locked_both', 'not_locked_both', ...
        'pref_runway', 'pref_ladder', 'shift_rad', 'large_shift'});

    %% how many are phase locked in both, in one, in neither task
    counts = table(height(pairs), sum(pairs.locked_both), sum(pairs.locked_runway & ~pairs.locked_ladder), ...
        sum(~pairs.locked_runway & pairs.locked_ladder), sum(~pairs.locked_runway & ~pairs.locked_ladder), ...
        'VariableNames', {'n_paired', 'locked_both', 'runway_only', 'ladder_only', 'neither'});

    %% share of large shifts, among pairs not locked in both tasks and among pairs locked in both
    % (the shift needs a valid preferred phase and a p value in both tasks)
    valid = isfinite(pairs.shift_rad) & ~isnan(pairs.p_runway) & ~isnan(pairs.p_ladder);
    sets = {'not phase locked in both tasks', pairs.not_locked_both & valid; ...
            'phase locked in both tasks',     pairs.locked_both & valid};
    summary = table();
    for i = 1:size(sets, 1)
        sel = sets{i, 2};
        summary = [summary; table(string(sets{i, 1}), sum(sel), ...
            100 * mean(pairs.large_shift(sel)), ...
            'VariableNames', {'set', 'n_shift', 'pct_large_shift'})]; %#ok<AGROW>
    end

    %% flows between the tasks (the Sankey diagrams): locked or not in the runway, then in the ladder
    % Phase locked is p < alpha and event locked is any significant PSTH event, both
    % without spike filter, as in the manuscript script. Rows are matched on
    % (recording, cluster id): a cluster id alone is only unique within a recording.
    opto = neurons.optotagged(rowRun) & neurons.optotagged(rowLad);
    measures = {'phase', lockedRun, lockedLad; ...
                'event', neurons.event_locked_all(rowRun), neurons.event_locked_all(rowLad)};
    populations = {'all', true(height(pairs), 1); 'optotagged', opto};
    flows = table();
    for m = 1:size(measures, 1)
        for q = 1:size(populations, 1)
            use = populations{q, 2};
            a = measures{m, 2}(use);
            b = measures{m, 3}(use);
            n = [sum(a & b), sum(a & ~b), sum(~a & b), sum(~a & ~b)]';
            flows = [flows; table(repmat(string(measures{m, 1}), 4, 1), repmat(string(populations{q, 1}), 4, 1), ...
                ["locked"; "locked"; "not locked"; "not locked"], ["locked"; "not locked"; "locked"; "not locked"], n, ...
                'VariableNames', {'measure', 'population', 'runway', 'ladder', 'n'})]; %#ok<AGROW>
        end
    end

    P = struct('neurons', pairs, 'counts', counts, 'summary', summary, 'flows', flows, ...
        'shift_threshold_deg', params.shift_threshold_deg);
end
%% ============================================================
% ANALYSIS PARAMETERS
% ============================================================
% Import data (extracted from
% analysis\kinematic_ephys\Analysis_kinematic_vs_ephys_v5_eventLockPSTH2.m)

bw_reliability           = 5;
bw_reliabilityFS         = 5;
bw_meanPositiveDelta     = 2;
bw_meanFR                = 5;

% Set true to run the complete analysis on optotagged neurons only.
% Optotagged neurons are identified by optotagging == 1.
UseOptotaggedOnly = false;

% Include only neurons with more than this many first steps in analyses
% comparing a measure with its first-step version.
minNumFirstSteps = 1;

% Minimum first-step count for the pooled FS summary figure. Neurons with
% NumFirstStep below this value are excluded from that figure.
minNumFirstStepsPooledFS = 4;

% General violin appearance
violinWidth     = 0.05;
jitter          = 0.02;
medianLineWidth = 0.035;

% Shared layout/color constants (previously redefined identically in
% three separate plotting blocks)
groupColors = [
    0.0000 0.4510 0.7020;   % Right swing
    0.0000 0.7255 0.8510;   % Right stance
    0.8510 0.4000 0.0000;   % Left swing
    0.9922 0.6863 0.4196    % Left stance
];
catPos = [0.82 0.94 1.06 1.18];
ladPos = [1.82 1.94 2.06 2.18];

% Paired-scatter appearance (reliability vs reliability-FS, delta vs delta-FS)
pairedXLabelsRel  = {'Right: Rel','Right: RelFS','Left: Rel','Left: RelFS'};
pairedXLabelsDelt = {'Right: Delt','Right: DeltFS','Left: Delt','Left: DeltFS'};

%% ============================================================
% DATA IMPORT FROM THE EVENT-LOCK PSTH TABLE
% ============================================================
% The analysis uses only variables contained in:
%   eventlock_psth_table_4eventsPAPER.mat
%
% Best-event analyses:
%   - group/event = PSTH_onset_raw_best_behavior
%   - significant neuron = PSTH_onset_sig_global == 1
%   - reliability = reliabilityRatio_of_best
%   - reliability FS = reliabilityRatioFS_of_best
%   - delta = deltaWindow_of_best
%   - delta FS = deltaWindowFS_of_best
%
% All-significant-event analyses:
%   - event significance = PSTH_onset_sig_by_behavior
%   - reliability = reliabilityRatioAllSig
% ============================================================

% dataFile = 'eventlock_psth_table_4eventsPAPER.mat';
% S = load(dataFile);
T = No_SS_Cluster_ID_Table;

requiredVars = { ...
    'Behavior', ...
    'NumFirstStep', ...
    'PSTH_onset_raw_best_behavior', ...
    'PSTH_onset_sig_global', ...
    'PSTH_onset_sig_by_behavior', ...
    'reliabilityRatio_of_best', ...
    'reliabilityRatioFS_of_best', ...
    'deltaWindow_of_best', ...
    'deltaWindowFS_of_best', ...
    'reliabilityRatioAllSig', ...
    'FR_all', ...
    'optotagging'};

missingVars = requiredVars(~ismember(requiredVars, T.Properties.VariableNames));
if ~isempty(missingVars)
    error('Missing required table variable(s): %s', strjoin(missingVars, ', '));
end

if UseOptotaggedOnly
    optotagMask = arrayfun(@numericScalar, T.optotagging) == 1;
    T = T(optotagMask, :);
    fprintf('Optotagged-only analysis: %d neurons retained.\n', height(T));
end

% These cell structures intentionally mirror the structure expected by the
% original plotting/statistics code: {condition}{recording}.
reliabilityRatio       = {{}, {}};
reliabilityRatioFS     = {{}, {}};
deltaWindow             = {{}, {}};
deltaWindowFS           = {{}, {}};
meanFR                  = {{}, {}};
group                   = {{}, {}};
NumFirstStep            = {{}, {}};
firstStepIncluded      = {{}, {}};
recordingKeys           = {strings(0,1), strings(0,1)};

nRows = height(T);

for r = 1:nRows

    conditionCode = conditionGroupCode(T.Behavior(r));
    eventCode     = eventGroupCode(T.PSTH_onset_raw_best_behavior(r));

    if isnan(conditionCode)
        warning('Skipping table row %d: could not identify Catwalk/Ladder from Behavior.', r);
        continue
    end
    if isnan(eventCode)
        warning('Skipping table row %d: could not identify one of the four event groups from PSTH_onset_raw_best_behavior.', r);
        continue
    end

    % Start a new recording block when the recording identifier changes.
    recKey = string(rowContent(T.Recording(r)));
    recIdx = recordingIndexForCondition(recordingKeys{conditionCode}, recKey);
    if recIdx > numel(recordingKeys{conditionCode})
        recordingKeys{conditionCode}(recIdx,1) = recKey;
    end

    if numel(reliabilityRatio{conditionCode}) < recIdx
        reliabilityRatio{conditionCode}{recIdx}   = [];
        reliabilityRatioFS{conditionCode}{recIdx} = [];
        deltaWindow{conditionCode}{recIdx}        = {};
        deltaWindowFS{conditionCode}{recIdx}      = {};
        meanFR{conditionCode}{recIdx}             = [];
        group{conditionCode}{recIdx}              = [];
        NumFirstStep{conditionCode}{recIdx}       = [];
        firstStepIncluded{conditionCode}{recIdx}  = [];
    end

    % Best-only analyses are explicitly restricted to globally significant
    % event-locked neurons.
    if numericScalar(T.PSTH_onset_sig_global(r)) == 1
        reliabilityRatio{conditionCode}{recIdx}(end+1,1)   = numericScalar(T.reliabilityRatio_of_best(r));
        reliabilityRatioFS{conditionCode}{recIdx}(end+1,1) = numericScalar(T.reliabilityRatioFS_of_best(r));
        group{conditionCode}{recIdx}(end+1,1)              = eventCode;
        NumFirstStep{conditionCode}{recIdx}(end+1,1)       = numericScalar(T.NumFirstStep(r));
        firstStepIncluded{conditionCode}{recIdx}(end+1,1)  = ...
            numericScalar(T.NumFirstStep(r)) >= minNumFirstSteps;
        deltaWindow{conditionCode}{recIdx}{end+1,1}        = rowContent(T.deltaWindow_of_best(r));
        deltaWindowFS{conditionCode}{recIdx}{end+1,1}      = rowContent(T.deltaWindowFS_of_best(r));
        meanFR{conditionCode}{recIdx}(end+1,1)             = mean(numericVector(T.FR_all(r)), 'omitnan');
    end
end

%% ============================================================
% Summary statistics table
% ============================================================
% Every comparison below is appended as one row here instead of being
% printed piecemeal via disp/fprintf. See addStat() near the end of this
% file for the test logic (Lilliefors normality check -> t-test or
% Wilcoxon rank-sum, one-tailed 'right' where a directional hypothesis
% was specified, two-tailed otherwise).
%
% IMPORTANT: the table is only rendered/exported to PNG/FIG at the very
% end of this script. Do not move that save block earlier.
statsSummary = table();
runStatistics = ~(UseOptotaggedOnly && minNumFirstSteps >= 4);
if ~runStatistics
    fprintf(['Statistics are disabled because optotagged-only filtering and ' ...
        'a minimum of %d first steps are selected; plots remain enabled.\n'], ...
        minNumFirstSteps);
end

% Keep the ordinary analyses above/below based on all significant neurons.
% These filtered copies are used only when comparing against first-step
% measures.
reliabilityRatioFirstStep   = filterNestedCellByMask(reliabilityRatio, firstStepIncluded);
reliabilityRatioFSFirstStep = filterNestedCellByMask(reliabilityRatioFS, firstStepIncluded);
groupFirstStep              = filterNestedCellByMask(group, firstStepIncluded);
NumFirstStepFiltered        = filterNestedCellByMask(NumFirstStep, firstStepIncluded);
deltaWindowFirstStep        = filterNestedCellByMask(deltaWindow, firstStepIncluded);
deltaWindowFSFirstStep      = filterNestedCellByMask(deltaWindowFS, firstStepIncluded);

%% ============================================================
% RELIABILITY (best event)
% ============================================================
[catwalk, catwalkGroup] = poolAcrossRecordings(reliabilityRatio{1}, group{1}, 'Catwalk');
[ladder,  ladderGroup]  = poolAcrossRecordings(reliabilityRatio{2}, group{2}, 'Ladder');

plotGroupedViolins(catwalk, catwalkGroup, ladder, ladderGroup, groupColors, ...
    catPos, ladPos, bw_reliability, jitter, violinWidth, medianLineWidth, ...
    linspace(0,100,200), [0 100], 'Reliability (%)');

% Percent of neurons with reliability > threshold (Right hindlimb, pooled swing+stance)
thresh = 50;
rightCat = catwalk(ismember(catwalkGroup,[1 2])); rightCat = rightCat(~isnan(rightCat));
rightLad = ladder(ismember(ladderGroup,[1 2]));   rightLad = rightLad(~isnan(rightLad));

nAboveCat = numel(find(rightCat > thresh)); nTotalCat = numel(rightCat); pctAboveCat = 100*nAboveCat/nTotalCat;
nAboveLad = numel(find(rightLad > thresh)); nTotalLad = numel(rightLad); pctAboveLad = 100*nAboveLad/nTotalLad;

disp(sprintf(['Respectively %.1f%% and %.1f%% of neurons had a reliability ' ...
    'superior to %d%% for right hindlimb gait events in the runway and ladder ' ...
    'tasks (n=%d/%d, 6 mice in the runway, n=%d/%d, 7 mice in the ladder).'], ...
    pctAboveCat, pctAboveLad, thresh, nAboveCat, nTotalCat, nAboveLad, nTotalLad));

if runStatistics
    statsSummary = addStandardComparisons(statsSummary, 'Reliability ratio (%)', catwalk, catwalkGroup, ladder, ladderGroup);
end

%% ============================================================
% RELIABILITY FIRST STEP (best event)
% ============================================================
[catwalkFS, catwalkFSGroup] = poolAcrossRecordings(reliabilityRatioFSFirstStep{1}, groupFirstStep{1}, 'Catwalk FS');
[ladderFS,  ladderFSGroup]  = poolAcrossRecordings(reliabilityRatioFSFirstStep{2}, groupFirstStep{2}, 'Ladder FS');

plotGroupedViolins(catwalkFS, catwalkFSGroup, ladderFS, ladderFSGroup, groupColors, ...
    catPos, ladPos, bw_reliabilityFS, jitter, violinWidth, medianLineWidth, ...
    linspace(0,100,200), [0 100], 'Reliability First step (%)');

if runStatistics
    statsSummary = addStandardComparisons(statsSummary, 'Reliability ratio FS (%)', catwalkFS, catwalkFSGroup, ladderFS, ladderFSGroup);
end

% Pooled first-step reliability by condition, independent of event group.
statsSummary = plotPooledFSReliability(statsSummary, jitter * 2.5, ...
    medianLineWidth, reliabilityRatioFS, group, NumFirstStep, ...
    minNumFirstStepsPooledFS, runStatistics);

%% ============================================================
% MEAN FIRING RATE (best event)
% ============================================================
[catwalkFR, catwalkFRGroup] = poolAcrossRecordings(meanFR{1}, group{1}, 'Catwalk FR');
[ladderFR,  ladderFRGroup]  = poolAcrossRecordings(meanFR{2}, group{2}, 'Ladder FR');

allFR = [catwalkFR(~isnan(catwalkFR)); ladderFR(~isnan(ladderFR))];
if isempty(allFR)
    warning('No valid firing-rate values to plot - skipping figure.');
else
    yMaxFR = max(allFR);
    if yMaxFR <= 0, yMaxFR = 1; end
    plotGroupedViolins(catwalkFR, catwalkFRGroup, ladderFR, ladderFRGroup, groupColors, ...
        catPos, ladPos, bw_meanFR, jitter, violinWidth, medianLineWidth, ...
        linspace(0,yMaxFR,200), [0 yMaxFR*1.05], 'Mean firing rate (Hz)');
    if runStatistics
        statsSummary = addStandardComparisons(statsSummary, 'Mean firing rate (Hz)', ...
            catwalkFR, catwalkFRGroup, ladderFR, ladderFRGroup);
    end
end

%% ============================================================
% MEAN POSITIVE DELTA PER NEURON
%
% deltaWindow{condition}{rec}{ls} contains one delta per step for each
% neuron. mean_positive_delta{condition,rec}(ls) is the mean of the
% positive deltas for that neuron.
%
% NOTE: this is the exact same computation the original script later
% repeated (nearly verbatim) to build "mean_delta" from deltaWindow.
% mean_delta is therefore just an alias of mean_positive_delta here -
% see the "MEAN DELTA vs MEAN DELTA FS" section below.
% ============================================================
nRecMax = 7;
deltaWindowGrid   = padCellGrid(deltaWindow, 2, nRecMax);
deltaWindowFSGrid = padCellGrid(deltaWindowFS, 2, nRecMax);

[mean_positive_delta, nPositiveDeltas] = meanOfPositivePerNeuron(deltaWindowGrid);

% Each condition can have a different number of actual recordings (e.g.
% 6 mice on the runway vs 7 on the ladder), while mean_positive_delta was
% padded to a fixed nRecMax columns for both conditions - so only pool
% the columns that actually correspond to a recording in group{c}.
[catwalkDelta, catwalkDeltaGroup] = poolAcrossRecordings(mean_positive_delta(1,1:numel(group{1})), group{1}, 'Catwalk delta');
[ladderDelta,  ladderDeltaGroup]  = poolAcrossRecordings(mean_positive_delta(2,1:numel(group{2})), group{2}, 'Ladder delta');

allPositiveDeltas = [catwalkDelta(~isnan(catwalkDelta)); ladderDelta(~isnan(ladderDelta))];
if isempty(allPositiveDeltas)
    warning('No valid positive delta values to plot - skipping figure.');
else
    yMax = max(allPositiveDeltas);
    if yMax <= 0, yMax = 1; end

    plotGroupedViolins(catwalkDelta, catwalkDeltaGroup, ladderDelta, ladderDeltaGroup, groupColors, ...
        catPos, ladPos, bw_meanPositiveDelta, jitter, violinWidth, medianLineWidth, ...
        linspace(0,yMax,200), [0 yMax*1.05], 'Mean delta');

    if runStatistics
        statsSummary = addStandardComparisons(statsSummary, 'Mean positive delta', catwalkDelta, catwalkDeltaGroup, ladderDelta, ladderDeltaGroup);
    end
end

%% ============================================================
% PAIRED SCATTER + STATS: RELIABILITY vs RELIABILITY FS
% Same neurons on both sides, matched by index. Right/Left separated.
% Dot size (on the FS side) scales with NumFirstStep.
% ============================================================
conditionNames = {'Catwalk','Ladder'};
pooledRel   = cell(1,2);
pooledRelFS = cell(1,2);
pooledRelGroup = cell(1,2);
pooledRelNFS   = cell(1,2);

for c = 1:2
    [pooledRel{c}, pooledRelFS{c}, pooledRelGroup{c}, pooledRelNFS{c}] = ...
        poolPairedAcrossRecordings(reliabilityRatioFirstStep{c}, reliabilityRatioFSFirstStep{c}, ...
        groupFirstStep{c}, NumFirstStepFiltered{c}, conditionNames{c});

    nPaired = numel(pooledRel{c});
    nReliabilityDrop = sum(pooledRelFS{c} < pooledRel{c});
    if nPaired > 0
        pctReliabilityDrop = 100 * nReliabilityDrop / nPaired;
        fprintf('%s: reliability decreased for %.1f%% of paired neurons (n=%d/%d; FS < non-FS).\n', ...
            conditionNames{c}, pctReliabilityDrop, nReliabilityDrop, nPaired);
    else
        fprintf('%s: no valid paired neurons for reliability decrease calculation.\n', conditionNames{c});
    end

    plotPairedGroupScatter(pooledRel{c}, pooledRelFS{c}, pooledRelGroup{c}, pooledRelNFS{c}, ...
        groupColors, pairedXLabelsRel, 'Reliability (%)', [0 100], ...
        sprintf('%s: Reliability vs Reliability FS', conditionNames{c}));

    if runStatistics
        statsSummary = addPairedStats(statsSummary, 'Reliability vs Reliability FS', ...
            pooledRel{c}, pooledRelFS{c}, pooledRelGroup{c}, conditionNames{c});
    end
end

% Additional pooled figure: Catwalk and Ladder are combined, while the
% right and left limbs remain separate. The NumFirstStep scale is shared
% across both behaviours so marker sizes are directly comparable.
combinedRel   = [pooledRel{1}; pooledRel{2}];
combinedRelFS = [pooledRelFS{1}; pooledRelFS{2}];
combinedGroup = [pooledRelGroup{1}; pooledRelGroup{2}];
combinedNFS   = [pooledRelNFS{1}; pooledRelNFS{2}];
combinedSide  = ones(size(combinedGroup));
combinedSide(ismember(combinedGroup, [3 4])) = 2;

plotCombinedPairedReliability(combinedRel, combinedRelFS, combinedSide, combinedNFS, ...
    groupColors([1 3],:), pairedXLabelsRel, 'Reliability (%)', [0 100]);

%% ============================================================
% EQUIVALENCE TEST (TOST) + BAYES FACTOR: RELIABILITY vs RELIABILITY FS
% delta_reliability is fixed a priori (see methods) rather than derived
% from the data spread.
% ============================================================
delta_reliability = 10;

if runStatistics
for c = 1:2
    for side = 1:2
        if side == 1
            sideIdx = ismember(pooledRelGroup{c}, [1 2]); sideName = 'Right';
        else
            sideIdx = ismember(pooledRelGroup{c}, [3 4]); sideName = 'Left';
        end

        x = pooledRel{c}(sideIdx);
        y = pooledRelFS{c}(sideIdx);
        if numel(x) < 2
            continue
        end

        [pTOST, ciTOST, isEquiv, md] = pairedTOST(x, y, delta_reliability, 0.05);
        BF10 = bf_ttest_paired(x, y);
        BF01 = 1/BF10;

        newRow = table( ...
            {'Reliability vs Reliability FS (equivalence)'}, ...
            {sprintf('%s %s: Rel vs RelFS', conditionNames{c}, sideName)}, ...
            {'TOST'}, {'p_TOST'}, ...
            pTOST, isEquiv, md, BF01, ...
            'VariableNames', statsSummary.Properties.VariableNames);
        statsSummary = [statsSummary; newRow];

        fprintf('%s %s: meanDiff=%.2f, TOST CI90=[%.2f, %.2f], p_TOST=%.4f, equivalent=%d, BF01=%.2f\n', ...
            conditionNames{c}, sideName, md, ciTOST(1), ciTOST(2), pTOST, isEquiv, BF01);

        plotEquivalenceFigure(x - y, delta_reliability, md, ciTOST, ...
            sprintf('%s %s', conditionNames{c}, sideName));
    end
end

% Additional pooled equivalence figures: Catwalk and Ladder combined
% separately for the right and left limbs.
for side = 1:2
    pooledX = [];
    pooledY = [];
    if side == 1
        sideIdx = {@(g) ismember(g, [1 2])};
        sideName = 'Right';
    else
        sideIdx = {@(g) ismember(g, [3 4])};
        sideName = 'Left';
    end

    for c = 1:2
        idx = sideIdx{1}(pooledRelGroup{c});
        pooledX = [pooledX; pooledRel{c}(idx)]; %#ok<AGROW>
        pooledY = [pooledY; pooledRelFS{c}(idx)]; %#ok<AGROW>
    end

    if numel(pooledX) < 2
        continue
    end

    [pTOST, ciTOST, isEquiv, md] = pairedTOST(pooledX, pooledY, delta_reliability, 0.05);
    BF10 = bf_ttest_paired(pooledX, pooledY);
    BF01 = 1/BF10;

    newRow = table( ...
        {'Reliability vs Reliability FS (equivalence)'}, ...
        {sprintf('Catwalk + Ladder %s: Rel vs RelFS', sideName)}, ...
        {'TOST'}, {'p_TOST'}, ...
        pTOST, isEquiv, md, BF01, ...
        'VariableNames', statsSummary.Properties.VariableNames);
    statsSummary = [statsSummary; newRow];

    fprintf('Catwalk + Ladder %s: meanDiff=%.2f, TOST CI90=[%.2f, %.2f], p_TOST=%.4f, equivalent=%d\n', ...
        sideName, md, ciTOST(1), ciTOST(2), pTOST, isEquiv);
    plotEquivalenceFigure(pooledX - pooledY, delta_reliability, md, ciTOST, ...
        sprintf('Catwalk + Ladder %s', sideName));
end
end

%% ============================================================
% POOLED MEAN DELTA vs MEAN DELTA FS PER NEURON
% mean_delta is identical to mean_positive_delta (see note above), so it
% is simply reused. mean_deltaFS is computed fresh from deltaWindowFS.
% ============================================================
mean_delta   = mean_positive_delta;
nDeltas      = nPositiveDeltas;
[mean_deltaFS, nDeltasFS] = meanOfPositivePerNeuron(deltaWindowFSGrid);

deltaWindowFirstStepGrid   = padCellGrid(deltaWindowFirstStep, 2, nRecMax);
deltaWindowFSFirstStepGrid = padCellGrid(deltaWindowFSFirstStep, 2, nRecMax);
[mean_deltaFirstStep, ~]   = meanOfPositivePerNeuron(deltaWindowFirstStepGrid);
[mean_deltaFSFirstStep, nDeltasFS] = meanOfPositivePerNeuron(deltaWindowFSFirstStepGrid);

pooledDelt   = cell(1,2);
pooledDeltFS = cell(1,2);
pooledDeltGroup = cell(1,2);
pooledDeltNFS   = cell(1,2);

for c = 1:2
    nRecActual = numel(group{c});
    [pooledDelt{c}, pooledDeltFS{c}, pooledDeltGroup{c}, pooledDeltNFS{c}] = ...
        poolPairedAcrossRecordings(mean_deltaFirstStep(c,1:nRecActual), mean_deltaFSFirstStep(c,1:nRecActual), ...
        groupFirstStep{c}, NumFirstStepFiltered{c}, conditionNames{c});

    plotPairedGroupScatter(pooledDelt{c}, pooledDeltFS{c}, pooledDeltGroup{c}, pooledDeltNFS{c}, ...
        groupColors, pairedXLabelsDelt, 'Mean delta', [0 90], ...
        sprintf('%s: Mean Delt vs Mean DeltFS', conditionNames{c}));

    if runStatistics
        statsSummary = addPairedStats(statsSummary, 'Mean Delt vs Mean DeltFS', ...
            pooledDelt{c}, pooledDeltFS{c}, pooledDeltGroup{c}, conditionNames{c});
    end
end

%% ============================================================
% FIRST-BEST vs SECOND-BEST EVENT COMPARISONS
%
% Best/second-best is defined by PSTH_onset_score_by_behavior minus
% PSTH_onset_threshold_by_behavior. Three variants of this analysis are
% built from the same per-row extractor (extractBestSecondBestRow):
%
%  1) pairResults          - second-best restricted to the other event of
%                             the SAME limb (Rswing<->Rstance, Lswing<->Lstance)
%  2) firstSecondResults   - second-best = highest-margin OTHER significant
%                             event, regardless of limb
%  3) deltaResults         - same as (2) but also carries the paired
%                             Mean_deltaWindowAllSig delta, used for the
%                             reliability-delta vs delta-window-delta
%                             correlation analysis
%
% NOTE ON THE SOURCE DATA (kept faithful to the original script, flagged
% rather than silently changed): (1) and (2) read reliability values from
% PSTH_onset_score_by_behavior, even though the surrounding comments call
% this "reliability". Only (3) reads reliabilityRatioAllSig, which is
% presumably what was intended for reliability everywhere. Verify which
% behaviour is correct before trusting (1)/(2) numerically.
%
% NOTE ON A BUG THIS REFACTOR FIXES: in the original script, (1), (2) and
% (3) reused the SAME variable names (conditionResult, recordingResult,
% ...) in three separate loops. By the time the final summary table for
% (2) ("firstSecondResults") was built, those shared variables had
% already been overwritten by (3)'s loop - and with unnormalised Behavior
% strings instead of "Catwalk"/"Ladder", so the later filtering by
% condition would not have matched anything. Giving each variant its own
% table (as done here) avoids that clobbering.
% ============================================================

pairResults = buildBestSecondBestTable(T, 'PSTH_onset_score_by_behavior', true, '');
firstSecondResults = buildBestSecondBestTable(T, 'PSTH_onset_score_by_behavior', false, '');
deltaResults = buildBestSecondBestTable(T, 'reliabilityRatioAllSig', false, 'Mean_deltaWindowAllSig');
deltaResults = renamevars(deltaResults, ...
    {'Delta','FirstBestExtra','SecondBestExtra','DeltaExtra'}, ...
    {'DeltaReliability','FirstBestMeanDeltaWindow','SecondBestMeanDeltaWindow','DeltaMeanDeltaWindow'});

conditions = ["Catwalk","Ladder"];

%% ---- (1) within-limb pairs: summary + plots ----
pairs = ["Rswing -> Rstance","Rstance -> Rswing","Lswing -> Lstance","Lstance -> Lswing"];

fprintf('\n============================================\n');
fprintf('FIRST-BEST vs SECOND-BEST RELIABILITY (within-limb pairs)\n');
fprintf('============================================\n');
for ci = 1:numel(conditions)
    fprintf('\n%s\n--------------------------------------------\n', conditions(ci));
    for pi = 1:numel(pairs)
        d = pairResults.Delta(pairResults.Condition == conditions(ci) & pairResults.Pair == pairs(pi));
        if isempty(d)
            fprintf('%-22s n = 0\n', pairs(pi));
        else
            fprintf('%-22s n = %3d   median delta = %.4f   mean delta = %.4f\n', ...
                pairs(pi), numel(d), median(d), mean(d));
        end
    end
end

for ci = 1:numel(conditions)
    dataByCat = cell(1,numel(pairs));
    for pi = 1:numel(pairs)
        dataByCat{pi} = pairResults.Delta(pairResults.Condition == conditions(ci) & pairResults.Pair == pairs(pi));
    end
    plotJitteredCategories(pairs, dataByCat, ...
        sprintf('%s: First-best vs second-best reliability', conditions(ci)), ...
        'First-best reliability - second-best reliability');
end

writetable(pairResults, 'first_vs_second_best_reliability_results.csv');
save('first_vs_second_best_reliability_results.mat', 'pairResults');
fprintf('\nResults saved:\n  first_vs_second_best_reliability_results.csv\n  first_vs_second_best_reliability_results.mat\n');

%% ---- (2) second-best = highest other significant event: summary + plots ----
firstBestCategories = ["Rswing","Rstance","Lswing","Lstance"];

fprintf('\n============================================\n');
fprintf('FIRST-BEST vs SECOND-BEST RELIABILITY\n');
fprintf('Second-best = highest other significant event\n');
fprintf('============================================\n');
for ci = 1:numel(conditions)
    fprintf('\n%s\n--------------------------------------------\n', conditions(ci));
    for ei = 1:numel(firstBestCategories)
        d = firstSecondResults.Delta(firstSecondResults.Condition == conditions(ci) & firstSecondResults.FirstBestEvent == firstBestCategories(ei));
        if isempty(d)
            fprintf('%-10s n = 0\n', firstBestCategories(ei));
        else
            fprintf('%-10s n = %3d   median = %.4f   mean = %.4f\n', ...
                firstBestCategories(ei), numel(d), median(d), mean(d));
        end
    end
end

for ci = 1:numel(conditions)
    dataByCat = cell(1,numel(firstBestCategories));
    for ei = 1:numel(firstBestCategories)
        dataByCat{ei} = firstSecondResults.Delta(firstSecondResults.Condition == conditions(ci) & firstSecondResults.FirstBestEvent == firstBestCategories(ei));
    end
    plotJitteredCategories(firstBestCategories, dataByCat, ...
        sprintf('%s: Reliability difference between first- and second-best', conditions(ci)), ...
        'Reliability: first-best - second-best');
end

%% ---- (3) reliability delta vs mean-delta-window delta: summary, correlation, plots ----
valid = isfinite(deltaResults.DeltaReliability) & isfinite(deltaResults.DeltaMeanDeltaWindow);
deltaResults = deltaResults(valid,:);

fprintf('\n====================================================\n');
fprintf('DELTA RELIABILITY vs DELTA MEAN DELTA WINDOW\n');
fprintf('Best/second-best determined by score - threshold\n');
fprintf('All conditions/groups pooled\n');
fprintf('====================================================\n');
for ei = 1:numel(firstBestCategories)
    idx = deltaResults.FirstBestEvent == firstBestCategories(ei);
    x = deltaResults.DeltaReliability(idx);
    y = deltaResults.DeltaMeanDeltaWindow(idx);
    fprintf('\n%s\nn = %d\n', firstBestCategories(ei), numel(x));
    if ~isempty(x)
        fprintf('Median delta reliability = %.4f\n', median(x));
        fprintf('Median delta mean delta window = %.4f\n', median(y));
    end
end

for ci = 1:numel(conditions)
    condition = conditions(ci);
    dataCond = deltaResults(deltaResults.Condition == condition, :);

    x = dataCond.DeltaReliability;
    y = dataCond.DeltaMeanDeltaWindow;
    valid = isfinite(x) & isfinite(y);
    x = x(valid); y = y(valid);

    if runStatistics && numel(x) >= 2
        [rPearson,pPearson]   = corr(x, y, 'Type','Pearson',  'Rows','complete');
        [rSpearman,pSpearman] = corr(x, y, 'Type','Spearman', 'Rows','complete');
    else
        rPearson = NaN; pPearson = NaN;
        rSpearman = NaN; pSpearman = NaN;
    end

    fprintf('\n====================================================\n%s\n====================================================\n', condition);
    fprintf('Total neurons = %d\n', numel(x));
    if runStatistics
        fprintf('Pearson  r = %.4f, p = %.4g\n', rPearson, pPearson);
        fprintf('Spearman r = %.4f, p = %.4g\n', rSpearman, pSpearman);
    else
        fprintf('Correlation tests skipped for this configuration.\n');
    end

    figure('Color','w');
    hold on;
    for ei = 1:numel(firstBestCategories)
        idx = dataCond.FirstBestEvent == firstBestCategories(ei);
        xCat = dataCond.DeltaReliability(idx);
        yCat = dataCond.DeltaMeanDeltaWindow(idx);
        validCat = isfinite(xCat) & isfinite(yCat);
        xCat = xCat(validCat); yCat = yCat(validCat);
        if isempty(xCat), continue, end
        scatter(xCat, yCat, 35, 'filled', 'MarkerFaceAlpha',0.55, ...
            'DisplayName', sprintf('%s (n=%d)', firstBestCategories(ei), numel(xCat)));
    end

    xline(0,'k--','LineWidth',1);
    yline(0,'k--','LineWidth',1);

    if numel(x) >= 2
        pFit = polyfit(x,y,1);
        xFit = linspace(min(x),max(x),200);
        yFit = polyval(pFit,xFit);
        plot(xFit, yFit, 'k-', 'LineWidth',2, 'DisplayName','Linear fit');
    end

    xlabel('Delta reliability: first-best - second-best');
    ylabel('Delta mean delta window: first-best - second-best');
    % NOTE: the original sprintf here passed a second format string as if
    % it were a %s argument, so "Pearson r = ..." never actually got
    % filled in and was printed as a literal newline-prefixed string
    % fragment inside the title. Fixed by using a single format string.
    if runStatistics
        title(sprintf('%s: reliability delta vs mean delta-window delta\nPearson r = %.3f, p = %.3g', ...
            condition, rPearson, pPearson));
    else
        title(sprintf('%s: reliability delta vs mean delta-window delta', condition));
    end
    legend('Location','best');
    box off;
    set(gca,'FontSize',11);
end

writetable(deltaResults, 'delta_reliability_vs_delta_meanDeltaWindow.csv');
save('delta_reliability_vs_delta_meanDeltaWindow.mat', 'deltaResults', 'rPearson', 'pPearson', 'rSpearman', 'pSpearman');

%% ============================================================
% Save statistics table as a figure
% Must run AFTER every addStat()/addStandardComparisons()/addPairedStats()
% call above, or later rows will be missing from the exported PNG/FIG
% (they'd still exist in the statsSummary variable, just not in the
% rendered snapshot).
% ============================================================
if runStatistics
    statsFig = figure('Color','w', 'Name','Statistics Summary', 'NumberTitle','off', 'Position',[100 100 1500 700]);
    uitable(statsFig, 'Data', table2cell(statsSummary), ...
        'ColumnName', statsSummary.Properties.VariableNames, ...
        'Units','normalized', 'Position',[0 0 1 1], 'FontSize',10);

    exportgraphics(statsFig, fullfile(pwd, 'stats_summary.png'), 'Resolution',300);
    savefig(statsFig, fullfile(pwd, 'stats_summary.fig'));
end


%% ============================================================
% LOCAL DATA-ACCESS HELPERS
% ============================================================
function x = rowContent(v)
    % Return a table-cell value without changing its underlying contents.
    while iscell(v) && numel(v) == 1
        v = v{1};
    end
    x = v;
end

function x = numericScalar(v)
    v = rowContent(v);
    if isempty(v)
        x = NaN;
    elseif isnumeric(v) || islogical(v)
        x = double(v(1));
    elseif isstring(v) || ischar(v) || iscategorical(v)
        x = str2double(string(v(1)));
    else
        x = NaN;
    end
end

function x = numericVector(v)
    v = rowContent(v);
    if isempty(v)
        x = [];
    elseif isnumeric(v) || islogical(v)
        x = double(v(:));
    elseif isstring(v) || ischar(v) || iscategorical(v)
        x = str2double(string(v(:)));
    else
        x = [];
    end
end

function code = eventGroupCode(v)
    v = rowContent(v);
    if isempty(v)
        code = NaN;
        return
    end
    if isnumeric(v) || islogical(v)
        q = double(v(1));
        if q >= 1 && q <= 4, code = q; else, code = NaN; end
        return
    end
    s = lower(strtrim(string(v)));
    if contains(s,'right') && contains(s,'swing')
        code = 1;
    elseif contains(s,'right') && contains(s,'stance')
        code = 2;
    elseif contains(s,'left') && contains(s,'swing')
        code = 3;
    elseif contains(s,'left') && contains(s,'stance')
        code = 4;
    else
        code = NaN;
    end
end

function code = conditionGroupCode(v)
    v = rowContent(v);
    if isempty(v)
        code = NaN;
        return
    end
    if isnumeric(v) || islogical(v)
        q = double(v(1));
        if q == 1 || q == 2, code = q; else, code = NaN; end
        return
    end
    s = lower(strtrim(string(v)));
    if contains(s,'catwalk') || contains(s,'runway')
        code = 1;
    elseif contains(s,'ladder')
        code = 2;
    else
        code = NaN;
    end
end

function s = normalizeBehaviorString(v)
    v = rowContent(v);
    if isstring(v) || ischar(v) || iscategorical(v)
        s = lower(strtrim(string(v)));
    else
        s = "";
    end
end

function recIdx = recordingIndexForCondition(recordingKeys, recKey)
    recKey = string(rowContent(recKey));
    hit = find(recordingKeys == recKey, 1, 'first');
    if isempty(hit)
        recIdx = numel(recordingKeys) + 1;
    else
        recIdx = hit;
    end
end

%% ============================================================
% LOCAL POOLING HELPERS
% (replace the ~6 near-identical hand-written pooling loops in the
% original script)
% ============================================================
function [pooledData, pooledGroup] = poolAcrossRecordings(dataByRec, groupByRec, label)
    pooledData = [];
    pooledGroup = [];
    if numel(dataByRec) ~= numel(groupByRec)
        warning('%s: data has %d recordings but group has %d - using the shorter of the two.', ...
            label, numel(dataByRec), numel(groupByRec));
    end
    nRec = min(numel(dataByRec), numel(groupByRec));
    for i = 1:nRec
        d = dataByRec{i}(:);
        g = groupByRec{i}(:);
        if numel(d) ~= numel(g)
            warning('%s rec %d: data (%d) and group (%d) length mismatch - truncating to shorter.', ...
                label, i, numel(d), numel(g));
            n = min(numel(d), numel(g));
            d = d(1:n); g = g(1:n);
        end
        pooledData = [pooledData; d]; %#ok<AGROW>
        pooledGroup = [pooledGroup; g]; %#ok<AGROW>
    end
end

function [pooledA, pooledB, pooledGroup, pooledExtra] = poolPairedAcrossRecordings(aByRec, bByRec, groupByRec, extraByRec, label)
    pooledA = []; pooledB = []; pooledGroup = []; pooledExtra = [];
    hasExtra = ~isempty(extraByRec);
    nRec = min([numel(aByRec) numel(bByRec) numel(groupByRec)]);
    if hasExtra
        nRec = min(nRec, numel(extraByRec));
    end
    if nRec < numel(aByRec) || nRec < numel(bByRec) || nRec < numel(groupByRec) || (hasExtra && nRec < numel(extraByRec))
        warning('%s: recording-count mismatch across inputs - using the shortest (%d recordings).', label, nRec);
    end
    for i = 1:nRec
        aVec = aByRec{i}(:);
        bVec = bByRec{i}(:);
        gVec = groupByRec{i}(:);
        if hasExtra
            eVec = extraByRec{i}(:);
        else
            eVec = zeros(size(aVec));
        end
        n = min([numel(aVec) numel(bVec) numel(gVec) numel(eVec)]);
        if numel(aVec)~=n || numel(bVec)~=n || numel(gVec)~=n || (hasExtra && numel(eVec)~=n)
            warning('%s rec %d: length mismatch - truncating to shorter.', label, i);
        end
        pooledA = [pooledA; aVec(1:n)]; %#ok<AGROW>
        pooledB = [pooledB; bVec(1:n)]; %#ok<AGROW>
        pooledGroup = [pooledGroup; gVec(1:n)]; %#ok<AGROW>
        pooledExtra = [pooledExtra; eVec(1:n)]; %#ok<AGROW>
    end
    % A paired measure needs both endpoints valid.
    validPair = ~isnan(pooledA) & ~isnan(pooledB);
    pooledA = pooledA(validPair);
    pooledB = pooledB(validPair);
    pooledGroup = pooledGroup(validPair);
    pooledExtra = pooledExtra(validPair);
end

function outCell = padCellGrid(srcCell, nCond, nRec)
    % srcCell{c}{rec} -> outCell{c,rec}, padding missing/short recordings
    % with [] so downstream code can index a fixed nCond x nRec grid.
    outCell = cell(nCond, nRec);
    for c = 1:nCond
        for rec = 1:nRec
            if rec <= numel(srcCell{c}) && ~isempty(srcCell{c}{rec})
                outCell{c,rec} = srcCell{c}{rec};
            else
                outCell{c,rec} = [];
            end
        end
    end
end

function outCell = filterNestedCellByMask(srcCell, maskCell)
    outCell = srcCell;
    for c = 1:numel(srcCell)
        for rec = 1:numel(srcCell{c})
            values = srcCell{c}{rec};
            mask = maskCell{c}{rec};
            if isempty(values), continue, end
            outCell{c}{rec} = values(logical(mask));
        end
    end
end

function [meanCell, countCell] = meanOfPositivePerNeuron(deltaGrid)
    % deltaGrid{c,rec} is a cell array of per-neuron delta vectors (or []).
    % For each neuron, keeps only positive, non-NaN deltas and returns
    % their mean and count. Used for both mean_positive_delta and
    % mean_deltaFS (previously duplicated as separate loops).
    [nCond, nRec] = size(deltaGrid);
    meanCell  = cell(nCond, nRec);
    countCell = cell(nCond, nRec);
    for c = 1:nCond
        for rec = 1:nRec
            neuronDeltas = deltaGrid{c,rec};
            if isempty(neuronDeltas)
                meanCell{c,rec}  = [];
                countCell{c,rec} = [];
                continue
            end
            nNeurons = numel(neuronDeltas);
            meanCell{c,rec}  = NaN(nNeurons,1);
            countCell{c,rec} = zeros(nNeurons,1);
            for ls = 1:nNeurons
                v = neuronDeltas{ls};
                if isempty(v), continue, end
                v = v(:);
                v = v(~isnan(v));
                %v = v(v > 0);
                if ~isempty(v)
                    meanCell{c,rec}(ls)  = mean(v);
                    countCell{c,rec}(ls) = numel(v);
                end
            end
        end
    end
end

%% ============================================================
% LOCAL PLOTTING HELPERS
% ============================================================
function statsSummary = plotPooledFSReliability(statsSummary, jitterAmt, medianW, reliabilityRatioFSAll, ...
    groupAll, numFirstStepAll, minNumFirstStepsPooledFS, runStatistics)
    [catFSAll, catFSGroups] = poolAcrossRecordings(reliabilityRatioFSAll{1}, ...
        groupAll{1}, 'Catwalk pooled FS summary');
    [ladFSAll, ladFSGroups] = poolAcrossRecordings(reliabilityRatioFSAll{2}, ...
        groupAll{2}, 'Ladder pooled FS summary');
    [catFirstSteps, ~] = poolAcrossRecordings(numFirstStepAll{1}, ...
        groupAll{1}, 'Catwalk pooled first-step counts');
    [ladFirstSteps, ~] = poolAcrossRecordings(numFirstStepAll{2}, ...
        groupAll{2}, 'Ladder pooled first-step counts');

    pooledFS = [catFSAll; ladFSAll];
    pooledFirstSteps = [catFirstSteps; ladFirstSteps];
    pooledGroups = [catFSGroups; ladFSGroups];
    sideMasks = {ismember(pooledGroups, [1 2]), ismember(pooledGroups, [3 4])};
    conditionNames = {'Right (Catwalk + Ladder)','Left (Catwalk + Ladder)'};
    conditionColors = [0.0000 0.4510 0.7020; 0.8510 0.4000 0.0000];
    valuesByCondition = cell(1,2);
    unfilteredFSBySide = cell(1,2);
    unfilteredStepsBySide = cell(1,2);
    for c = 1:2
        unfilteredFSBySide{c} = pooledFS(sideMasks{c});
        unfilteredStepsBySide{c} = pooledFirstSteps(sideMasks{c});
        keep = isfinite(unfilteredFSBySide{c}) & isfinite(unfilteredStepsBySide{c}) & ...
            unfilteredStepsBySide{c} >= minNumFirstStepsPooledFS;
        valuesByCondition{c} = unfilteredFSBySide{c}(keep);
    end

    if runStatistics
        statsSummary = addStat(statsSummary, 'Reliability first step (%)', ...
            'Pooled: Right vs Left', valuesByCondition{1}, 'Right', ...
            valuesByCondition{2}, 'Left', 'both');
    end

    figure('Color','w', 'Name','Pooled first-step reliability');

    % Pooled distributions, without separating swing and stance.
    hold on;
    for c = 1:2
        values = valuesByCondition{c};
        values = values(isfinite(values));
        xPos = c;
        if ~isempty(values)
            boxplot(values, 'Positions',xPos, 'Widths',0.28, ...
                'Colors',conditionColors(c,:), 'Symbol','');
        end
        scatter(xPos + (rand(numel(values),1)-0.5)*2*jitterAmt, values, 30, ...
            conditionColors(c,:), 'filled', 'MarkerFaceAlpha',0.70);
        if ~isempty(values)
            meanValue = mean(values);
            if numel(values) > 1
                semValue = std(values) / sqrt(numel(values));
            else
                semValue = 0;
            end
            errorbar(xPos, meanValue, semValue, 'ko', 'MarkerFaceColor','w', ...
                'LineWidth',1.5, 'CapSize',8);
        end
    end
    xlim([0.5 2.5]);
    ylim([0 100]);
    xticks(1:2);
    xticklabels(conditionNames);
    ylabel('Reliability first step (%)');
    title(sprintf('Pooled first-step reliability (NumFirstStep >= %d)', ...
        minNumFirstStepsPooledFS));
    box off;
    set(gca,'TickDir','out');

    % Proportion of valid pooled neurons with exactly zero versus positive FS.
    zeroCounts = zeros(1,2);
    positiveCounts = zeros(1,2);
    invalidCounts = zeros(1,2);
    for c = 1:2
        values = valuesByCondition{c};
        valid = isfinite(values) & (values >= 0);
        zeroCounts(c) = sum(valid & values == 0);
        positiveCounts(c) = sum(valid & values > 0);
        invalidCounts(c) = sum(~valid);
        denominator = zeroCounts(c) + positiveCounts(c);
        if denominator > 0
            fprintf('%s pooled reliability FS: %.1f%% zero (n=%d/%d), %.1f%% > 0 (n=%d/%d).\n', ...
                conditionNames{c}, 100*zeroCounts(c)/denominator, zeroCounts(c), denominator, ...
                100*positiveCounts(c)/denominator, positiveCounts(c), denominator);
        else
            fprintf('%s pooled reliability FS: no valid zero/nonzero values.\n', conditionNames{c});
        end
        if invalidCounts(c) > 0
            fprintf('%s pooled reliability FS: %d NaN/negative value(s) excluded from proportions.\n', ...
                conditionNames{c}, invalidCounts(c));
        end
    end

end

function plotGroupedViolins(catwalk, catwalkGroup, ladder, ladderGroup, groupColors, ...
        catPos, ladPos, bw, jitterAmt, violinW, medianW, yRange, yLimits, ylabelStr)
    % Replaces the three near-identical "violins + dots + medians"
    % blocks (reliability, reliability FS, mean positive delta).
    figure;
    hold on;

    for g = 1:4
        idx = catwalkGroup == g & ~isnan(catwalk);
        if sum(idx) > 2
            f = ksdensity(catwalk(idx), yRange, 'Bandwidth', bw);
            if max(f) > 0, f = f/max(f)*violinW; end
            patch([catPos(g)-f fliplr(catPos(g)+f)], [yRange fliplr(yRange)], groupColors(g,:), ...
                'FaceAlpha',0.30, 'EdgeColor',groupColors(g,:), 'LineWidth',1.2);
        end
        scatter(catPos(g) + (rand(sum(idx),1)-0.5)*2*jitterAmt, catwalk(idx), 30, groupColors(g,:), ...
            'filled', 'MarkerFaceAlpha',0.7);

        idx = ladderGroup == g & ~isnan(ladder);
        if sum(idx) > 2
            f = ksdensity(ladder(idx), yRange, 'Bandwidth', bw);
            if max(f) > 0, f = f/max(f)*violinW; end
            patch([ladPos(g)-f fliplr(ladPos(g)+f)], [yRange fliplr(yRange)], groupColors(g,:), ...
                'FaceAlpha',0.30, 'EdgeColor',groupColors(g,:), 'LineWidth',1.2);
        end
        scatter(ladPos(g) + (rand(sum(idx),1)-0.5)*2*jitterAmt, ladder(idx), 30, groupColors(g,:), ...
            'filled', 'MarkerFaceAlpha',0.7);
    end

    for g = 1:4
        idx = catwalkGroup == g & ~isnan(catwalk);
        if any(idx)
            med = median(catwalk(idx));
            plot([catPos(g)-medianW catPos(g)+medianW], [med med], 'k', 'LineWidth', 2.5);
        end
        idx = ladderGroup == g & ~isnan(ladder);
        if any(idx)
            med = median(ladder(idx));
            plot([ladPos(g)-medianW ladPos(g)+medianW], [med med], 'k', 'LineWidth', 2.5);
        end
    end

    xlim([0.65 2.35]);
    ylim(yLimits);
    xticks([1 2]);
    xticklabels({'Catwalk','Ladder'});
    ylabel(ylabelStr);
    box off;
    set(gca,'TickDir','out');
    legend({'Right swing','Right stance','Left swing','Left stance'}, 'Location','best');
end

function plotPairedGroupScatter(pooledA, pooledB, pooledGroup, pooledSize, groupColors, xLabels, yLabelStr, yLimits, titleStr)
    % Replaces the two near-identical paired-scatter-with-size-legend
    % blocks (reliability vs reliability-FS, mean delta vs mean delta-FS).
    % pooledSize scales the marker size on the "B" (FS) side; the "A" side
    % always uses a fixed marker size, matching the original figures.
    sizeMin = 15; sizeMax = 150;
    jitterPair = 0.025;
    lineColor = [0.6 0.6 0.6]; lineAlpha = 0.35;
    fixedSizeA = 40;

    xRightA = 1.0; xRightB = 1.7;
    xLeftA  = 2.8; xLeftB  = 3.5;
    groupOffset = containers.Map([1 2 3 4], {-0.08, 0.08, -0.08, 0.08});
    groupBaseA  = containers.Map([1 2 3 4], {xRightA, xRightA, xLeftA, xLeftA});
    groupBaseB  = containers.Map([1 2 3 4], {xRightB, xRightB, xLeftB, xLeftB});

    hasSize = ~isempty(pooledSize);
    if hasSize
        sMin = min(pooledSize); sMax = max(pooledSize);
        if sMax == sMin
            dotSizes = repmat((sizeMin+sizeMax)/2, size(pooledSize));
        else
            dotSizes = sizeMin + (pooledSize - sMin) / (sMax - sMin) * (sizeMax - sizeMin);
        end
    else
        dotSizes = repmat(fixedSizeA, size(pooledA));
    end

    nNeurons = numel(pooledA);
    figure;
    hold on;
    xJit = (rand(nNeurons,1)-0.5)*2*jitterPair;

    for n = 1:nNeurons
        g = pooledGroup(n);
        xA = groupBaseA(g) + groupOffset(g) + xJit(n);
        xB = groupBaseB(g) + groupOffset(g) + xJit(n);
        plot([xA xB], [pooledA(n) pooledB(n)], '-', 'Color', [lineColor lineAlpha], 'LineWidth', 0.75);
    end

    for g = 1:4
        idx = pooledGroup == g;
        if any(idx)
            xA = groupBaseA(g) + groupOffset(g) + xJit(idx);
            xB = groupBaseB(g) + groupOffset(g) + xJit(idx);
            scatter(xA, pooledA(idx), fixedSizeA, groupColors(g,:), 'filled', ...
                'MarkerFaceAlpha', 0.7, 'MarkerEdgeColor', 'none');
            scatter(xB, pooledB(idx), dotSizes(idx), groupColors(g,:), 'filled', ...
                'MarkerFaceAlpha', 0.7, 'MarkerEdgeColor', groupColors(g,:), 'LineWidth', 1);
        end
    end

    for g = 1:4
        idx = pooledGroup == g;
        if any(idx)
            xA = groupBaseA(g) + groupOffset(g);
            xB = groupBaseB(g) + groupOffset(g);
            plot(xA + [-0.05 0.05], [median(pooledA(idx)) median(pooledA(idx))], 'k', 'LineWidth', 2.5);
            plot(xB + [-0.05 0.05], [median(pooledB(idx)) median(pooledB(idx))], 'k', 'LineWidth', 2.5);
        end
    end

    xlim([0.5 4.0]);
    ylim(yLimits);
    xticks([xRightA xRightB xLeftA xLeftB]);
    xticklabels(xLabels);
    ylabel(yLabelStr);
    title(sprintf('%s (n = %d neurons, dot size = NumFirstStep)', titleStr, nNeurons));
    box off;
    set(gca,'TickDir','out');
    legend({'Right swing','Right stance','Left swing','Left stance'}, 'Location','best');

    if hasSize && sMax > sMin
        legendVals = unique(round(linspace(sMin, sMax, 4)), 'stable');
        legendSizes = sizeMin + (legendVals - sMin) / max(sMax - sMin, eps) * (sizeMax - sizeMin);

        axSize = axes('Position',[0.80 0.65 0.15 0.25]);
        hold(axSize,'on');
        nLeg = numel(legendVals);
        yPos = linspace(0.8, 0.2, nLeg);
        for k = 1:nLeg
            scatter(axSize, 0.3, yPos(k), legendSizes(k), [0.3 0.3 0.3], 'filled');
            text(axSize, 0.6, yPos(k), num2str(legendVals(k)), 'VerticalAlignment','middle', 'FontSize', 9);
        end
        title(axSize, 'NumFirstStep', 'FontSize', 9, 'FontWeight','normal');
        xlim(axSize, [0 1.5]);
        ylim(axSize, [0 1]);
        axis(axSize, 'off');
    end
end

function plotCombinedPairedReliability(pooledA, pooledB, pooledSide, pooledSize, sideColors, xLabels, yLabelStr, yLimits)
    % Combined Catwalk/Ladder view with one NumFirstStep scale for both.
    sizeMin = 15;
    sizeMax = 150;
    jitterPair = 0.08;
    fixedSizeA = 40;
    lineColor = [0.6 0.6 0.6];
    lineAlpha = 0.35;

    if isempty(pooledSize)
        dotSizes = repmat(fixedSizeA, size(pooledA));
        sizeValues = [];
    else
        sizeValues = pooledSize;
        sMin = min(sizeValues);
        sMax = max(sizeValues);
        if sMax == sMin
            dotSizes = repmat((sizeMin + sizeMax) / 2, size(sizeValues));
        else
            dotSizes = sizeMin + (sizeValues - sMin) / (sMax - sMin) * (sizeMax - sizeMin);
        end
    end

    xA = [1.0 2.8];
    xB = [1.7 3.5];
    xJit = (rand(numel(pooledA),1) - 0.5) * 2 * jitterPair;

    figure('Color','w', 'Name','Combined reliability vs reliability first step');
    hold on;

    for n = 1:numel(pooledA)
        side = pooledSide(n);
        plot([xA(side) xB(side)] + xJit(n), [pooledA(n) pooledB(n)], '-', ...
            'Color', [lineColor lineAlpha], 'LineWidth', 0.75);
    end

    for side = 1:2
        idx = pooledSide == side;
        if any(idx)
            scatter(xA(side) + xJit(idx), pooledA(idx), fixedSizeA, sideColors(side,:), ...
                'filled', 'MarkerFaceAlpha', 0.7, 'MarkerEdgeColor', 'none');
            scatter(xB(side) + xJit(idx), pooledB(idx), dotSizes(idx), sideColors(side,:), ...
                'filled', 'MarkerFaceAlpha', 0.7, 'MarkerEdgeColor', sideColors(side,:), 'LineWidth', 1);

            plot(xA(side) + [-0.05 0.05], [median(pooledA(idx)) median(pooledA(idx))], ...
                'k', 'LineWidth', 2.5);
            plot(xB(side) + [-0.05 0.05], [median(pooledB(idx)) median(pooledB(idx))], ...
                'k', 'LineWidth', 2.5);
        end
    end

    xlim([0.5 4.0]);
    ylim(yLimits);
    xticks([xA(1) xB(1) xA(2) xB(2)]);
    xticklabels(xLabels);
    ylabel(yLabelStr);
    title(sprintf('Catwalk + Ladder: Reliability vs Reliability FS (n = %d neurons)', numel(pooledA)));
    box off;
    set(gca, 'TickDir', 'out');
    legend({'Right','Left'}, 'Location','best');

    if ~isempty(sizeValues) && max(sizeValues) > min(sizeValues)
        legendVals = unique(round(linspace(min(sizeValues), max(sizeValues), 4)), 'stable');
        legendSizes = sizeMin + (legendVals - min(sizeValues)) / ...
            max(max(sizeValues) - min(sizeValues), eps) * (sizeMax - sizeMin);
        axSize = axes('Position',[0.80 0.65 0.15 0.25]);
        hold(axSize, 'on');
        yPos = linspace(0.8, 0.2, numel(legendVals));
        for k = 1:numel(legendVals)
            scatter(axSize, 0.3, yPos(k), legendSizes(k), [0.3 0.3 0.3], 'filled');
            text(axSize, 0.6, yPos(k), num2str(legendVals(k)), ...
                'VerticalAlignment', 'middle', 'FontSize', 9);
        end
        title(axSize, 'NumFirstStep', 'FontSize', 9, 'FontWeight', 'normal');
        xlim(axSize, [0 1.5]);
        ylim(axSize, [0 1]);
        axis(axSize, 'off');
    end
end

function plotJitteredCategories(catLabels, dataByCat, titleStr, ylabelStr)
    % Replaces the repeated "jittered scatter + median bar + n label per
    % category" plotting pattern used across the first-best/second-best
    % delta plots.
    figure('Color','w');
    hold on;
    for i = 1:numel(catLabels)
        d = dataByCat{i};
        if isempty(d), continue, end
        jitterX = (rand(size(d)) - 0.5) * 0.25;
        scatter(i + jitterX, d, 26, 'filled', 'MarkerFaceAlpha',0.45);
        medD = median(d);
        plot([i-0.25 i+0.25], [medD medD], 'k-', 'LineWidth', 3);
        yr = max([d;0]) - min([d;0]);
        if yr == 0, yr = 0.1; end
        text(i, max(d) + 0.05*yr, sprintf('n=%d',numel(d)), 'HorizontalAlignment','center', 'FontSize',10);
    end
    yline(0,'k--','LineWidth',1.2);
    xlim([0.5 numel(catLabels)+0.5]);
    xticks(1:numel(catLabels));
    xticklabels(catLabels);
    xtickangle(30);
    ylabel(ylabelStr);
    title(titleStr);
    box off;
    set(gca,'FontSize',11);
end

function plotEquivalenceFigure(diffVals, delta_reliability, md, ciTOST, titleStr)
    n = numel(diffVals);
    jitterY = 0.08 * randn(n,1);

    figure('Color','w','Position',[100 100 700 500]);
    hold on;
    scatter(diffVals, jitterY, 70, 'filled', 'MarkerFaceAlpha', 0.7);
    xline(0, 'k-', 'LineWidth', 1.5);
    xline(-delta_reliability, '--', 'LineWidth', 2);
    xline(delta_reliability, '--', 'LineWidth', 2);
    errorbar(md, 0.35, md - ciTOST(1), ciTOST(2) - md, 'horizontal', ...
        'LineStyle', 'none', 'LineWidth', 3, 'Marker', 'diamond', ...
        'MarkerSize', 10, 'MarkerFaceColor', 'k', 'Color', 'k');
    xlabel('Reliability - Reliability First Step');
    yticks([]);
    title(titleStr);
    grid on;
    box off;
    ylim([-0.5 0.7]);
    hold off;
end

%% ============================================================
% LOCAL STATISTICS HELPERS
% ============================================================
function statsSummary = addStat(statsSummary, metric, comparison, x, xLabel, y, yLabel, tail) %#ok<INUSD>
    % Runs the same normality-gated test used throughout this script
    % (Lilliefors -> unpaired t-test if both groups pass, Wilcoxon
    % rank-sum otherwise) and appends one row to the running summary.
    %
    %   tail - 'right' for a one-tailed test (x > y), 'both' otherwise.
    %
    % A group with < 4 valid values can't be tested for normality, so it
    % is treated as non-normal (falls through to the rank-sum test).
    x = x(:); x = x(~isnan(x));
    y = y(:); y = y(~isnan(y));

    normalX = numel(x) >= 4 && ~lillietest(x);
    normalY = numel(y) >= 4 && ~lillietest(y);
    isNormal = normalX && normalY;

    if isNormal
        if strcmp(tail,'right')
            [~,p,~,stats] = ttest2(x,y,'Tail','right');
        else
            [~,p,~,stats] = ttest2(x,y);
        end
        testName = 'Unpaired t-test'; statName = 't';
    else
        if strcmp(tail,'right')
            [p,~,stats] = ranksum(x,y,'tail','right');
        else
            [p,~,stats] = ranksum(x,y);
        end
        testName = 'Wilcoxon rank-sum'; statName = 'z';
    end

    % Column names are fixed (Median_X/Median_Y) rather than built from
    % xLabel/yLabel, because those change from call to call
    % ('Right'/'Left' vs 'Catwalk'/'Ladder') - dynamic names would give
    % each row a different variable set and break vertical concatenation.
    newRow = table({metric}, {comparison}, {testName}, {statName}, p, p < 0.05, median(x), median(y), ...
        'VariableNames', {'Metric','Comparison','Test','StatName','p','Significant','Median_X','Median_Y'});

    statsSummary = [statsSummary; newRow];
end

function statsSummary = addStandardComparisons(statsSummary, metric, catwalk, catwalkGroup, ladder, ladderGroup)
    % The five comparisons repeated identically for reliability,
    % reliability-FS, and mean-positive-delta:
    %   Catwalk Right vs Left, Ladder Right vs Left,
    %   Right leg Catwalk vs Ladder,
    %   Catwalk swing vs stance, Ladder swing vs stance.
    rightCat = catwalk(ismember(catwalkGroup,[1 2])); rightCat = rightCat(~isnan(rightCat));
    leftCat  = catwalk(ismember(catwalkGroup,[3 4])); leftCat  = leftCat(~isnan(leftCat));
    rightLad = ladder(ismember(ladderGroup,[1 2]));   rightLad = rightLad(~isnan(rightLad));
    leftLad  = ladder(ismember(ladderGroup,[3 4]));   leftLad  = leftLad(~isnan(leftLad));

    statsSummary = addStat(statsSummary, metric, 'Catwalk: Right vs Left', rightCat, 'Right', leftCat, 'Left', 'right');
    statsSummary = addStat(statsSummary, metric, 'Ladder: Right vs Left', rightLad, 'Right', leftLad, 'Left', 'right');
    statsSummary = addStat(statsSummary, metric, 'Right leg: Catwalk vs Ladder', rightCat, 'Catwalk', rightLad, 'Ladder', 'both');

    swingCat  = catwalk(catwalkGroup==1); swingCat  = swingCat(~isnan(swingCat));
    stanceCat = catwalk(catwalkGroup==2); stanceCat = stanceCat(~isnan(stanceCat));
    swingLad  = ladder(ladderGroup==1);   swingLad  = swingLad(~isnan(swingLad));
    stanceLad = ladder(ladderGroup==2);   stanceLad = stanceLad(~isnan(stanceLad));

    statsSummary = addStat(statsSummary, metric, 'Catwalk: Right swing vs Right stance', swingCat, 'Swing', stanceCat, 'Stance', 'both');
    statsSummary = addStat(statsSummary, metric, 'Ladder: Right swing vs Right stance', swingLad, 'Swing', stanceLad, 'Stance', 'both');
end

function statsSummary = addPairedStats(statsSummary, metric, pooledA, pooledB, pooledGroup, conditionLabel)
    % Paired t-test / Wilcoxon signed-rank on the differences, gated by a
    % Lilliefors normality test on the differences themselves (the
    % correct assumption for a paired test - x and y can each be
    % non-normal while x - y is normal, or vice versa).
    for side = 1:2
        if side == 1
            idx = ismember(pooledGroup, [1 2]); sideName = 'Right';
        else
            idx = ismember(pooledGroup, [3 4]); sideName = 'Left';
        end

        x = pooledA(idx);
        y = pooledB(idx);
        if numel(x) < 1
            warning('%s %s: no valid paired neurons for %s - skipping.', conditionLabel, sideName, metric);
            continue
        end

        diffs = x - y;
        normalDiff = numel(diffs) >= 4 && ~lillietest(diffs);

        if normalDiff
            [~, p, ~, ~] = ttest(x, y);
            testName = 'Paired t-test'; statName = 't';
        else
            [p, ~, ~] = signrank(x, y);
            testName = 'Wilcoxon signed-rank'; statName = 'signedrank';
        end

        newRow = table({metric}, {sprintf('%s %s: %s', conditionLabel, sideName, metric)}, ...
            {testName}, {statName}, p, p < 0.05, median(x), median(y), ...
            'VariableNames', statsSummary.Properties.VariableNames);
        statsSummary = [statsSummary; newRow];
    end
end

%% ============================================================
% FIRST-BEST vs SECOND-BEST HELPERS
% ============================================================
function row = extractBestSecondBestRow(T, r, relVarName, requireWithinLimbPair, extraVarName)
    % Parses one table row into a first-best/second-best comparison, or
    % returns [] if the row doesn't qualify. Shared by all three
    % first-best/second-best analyses in this script (see the note in the
    % main body about relVarName and requireWithinLimbPair).
    row = [];
    eventNames = {'Rswing','Rstance','Lswing','Lstance'};

    behStr = normalizeBehaviorString(T.Behavior(r));
    if contains(behStr,"catwalk") || contains(behStr,"runway")
        condition = "Catwalk";
    elseif contains(behStr,"ladder")
        condition = "Ladder";
    else
        return
    end

    sig = rowContent(T.PSTH_onset_sig_by_behavior(r));
    if isempty(sig), return, end
    sig = double(sig(:)');
    if numel(sig) ~= 4, return, end

    score     = rowContent(T.PSTH_onset_score_by_behavior(r));
    threshold = rowContent(T.PSTH_onset_threshold_by_behavior(r));
    if isempty(score) || isempty(threshold), return, end
    score = double(score(:)');
    threshold = double(threshold(:)');
    if numel(score) ~= 4 || numel(threshold) ~= 4, return, end
    scoreMargin = score - threshold;

    rel = rowContent(T.(relVarName)(r));
    if isempty(rel), return, end
    rel = double(rel(:)');
    if numel(rel) ~= 4, return, end

    hasExtra = ~isempty(extraVarName);
    if hasExtra
        extraVals = rowContent(T.(extraVarName)(r));
        if isempty(extraVals), return, end
        extraVals = double(extraVals(:)');
        if numel(extraVals) ~= 4, return, end
    end

    sigEvents = find(sig == 1);
    if numel(sigEvents) < 2, return, end

    marginsSig = scoreMargin(sigEvents);
    [sortedMargins, sortIdx] = sort(marginsSig, 'descend');
    firstEvent = sigEvents(sortIdx(1));

    if requireWithinLimbPair
        secondEvent = sigEvents(sortIdx(2));
        firstScoreMargin  = sortedMargins(1);
        secondScoreMargin = sortedMargins(2);
        isRightPair = (firstEvent==1 && secondEvent==2) || (firstEvent==2 && secondEvent==1);
        isLeftPair  = (firstEvent==3 && secondEvent==4) || (firstEvent==4 && secondEvent==3);
        if ~(isRightPair || isLeftPair), return, end
    else
        otherEvents = sigEvents(sigEvents ~= firstEvent);
        otherMargins = scoreMargin(otherEvents);
        [~, secondIdx] = max(otherMargins);
        secondEvent = otherEvents(secondIdx);
        firstScoreMargin  = scoreMargin(firstEvent);
        secondScoreMargin = scoreMargin(secondEvent);
    end

    row.Condition = condition;
    row.Recording = string(rowContent(T.Recording(r)));
    row.FirstBestEvent  = string(eventNames{firstEvent});
    row.SecondBestEvent = string(eventNames{secondEvent});
    row.FirstBestScoreMargin  = firstScoreMargin;
    row.SecondBestScoreMargin = secondScoreMargin;
    row.FirstBestReliability  = rel(firstEvent);
    row.SecondBestReliability = rel(secondEvent);
    row.Delta = rel(firstEvent) - rel(secondEvent);

    if requireWithinLimbPair
        row.Pair = string(eventNames{firstEvent}) + " -> " + string(eventNames{secondEvent});
    end

    if hasExtra
        row.FirstBestExtra  = extraVals(firstEvent);
        row.SecondBestExtra = extraVals(secondEvent);
        row.DeltaExtra = extraVals(firstEvent) - extraVals(secondEvent);
    end
end

function resultsTable = buildBestSecondBestTable(T, relVarName, requireWithinLimbPair, extraVarName)
    rows = struct([]);
    for r = 1:height(T)
        row = extractBestSecondBestRow(T, r, relVarName, requireWithinLimbPair, extraVarName);
        if isempty(row)
            continue
        end
        if isempty(rows)
            rows = row;
        else
            rows(end+1) = row; %#ok<AGROW>
        end
    end
    if isempty(rows)
        resultsTable = table();
    else
        resultsTable = struct2table(rows);
    end
end

%% ============================================================
% EQUIVALENCE / BAYES HELPERS
% ============================================================
function [pTOST, ciTOST, isEquivalent, meanDiff] = pairedTOST(x, y, delta, alpha)
    % TOST pour donnees appariees (x - y), teste l'equivalence a +/-delta.
    % delta : marge d'equivalence, dans les memes unites que x/y.
    % alpha : niveau (0.05 par defaut -> utilise un IC a 90%).
    if nargin < 4, alpha = 0.05; end

    d = x(:) - y(:);
    d = d(~isnan(d));
    n = numel(d);

    if n < 2
        pTOST = NaN; ciTOST = [NaN NaN]; isEquivalent = false; meanDiff = NaN;
        return
    end

    meanDiff = mean(d);
    se = std(d) / sqrt(n);
    df = n - 1;

    tL = (meanDiff - (-delta)) / se;
    pL = 1 - tcdf(tL, df);

    tU = (meanDiff - delta) / se;
    pU = tcdf(tU, df);

    pTOST = max(pL, pU);
    isEquivalent = pTOST < alpha;

    tcrit = tinv(1 - alpha, df);
    ciTOST = [meanDiff - tcrit*se, meanDiff + tcrit*se];
end

function BF10 = bf_ttest_paired(x, y, r)
    % Facteur de Bayes JZS pour t-test apparie (sur les differences x-y).
    % r : echelle du prior de Cauchy sur la taille d'effet (0.707 = defaut).
    if nargin < 3, r = sqrt(2)/2; end

    d = x(:) - y(:);
    d = d(~isnan(d));
    n = numel(d);
    df = n - 1;

    meanDiff = mean(d);
    se = std(d) / sqrt(n);
    t = meanDiff / se;

    f = @(g) (1 + n.*g).^(-0.5) .* ...
             (1 + t.^2 ./ ((1 + n.*g).*df)).^(-(df+1)/2) .* ...
             (r.^2/2).^0.5 ./ gamma(0.5) .* g.^(-1.5) .* exp(-r.^2 ./ (2.*g));

    numerInt = integral(f, 0, Inf);
    denomVal = (1 + t.^2/df).^(-(df+1)/2);

    BF10 = numerInt / denomVal;
end
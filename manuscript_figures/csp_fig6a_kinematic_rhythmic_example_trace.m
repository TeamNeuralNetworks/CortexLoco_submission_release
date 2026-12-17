%% CSP_FIG6A_KINEMATIC_RHYTHMIC_EXAMPLE_TRACE (formerly script33_kinematic_rhythmic_example_trace.m) -- A clean, regularly-alternating joint-angle example across several consecutive steps
%
% WHY THIS NEEDS A NEW SEARCH (no existing script/criterion does this)
%   Step segmentation itself is purely kinematic: local_step_units(ds) (an
%   unexported local function inside source_code/analysis_pls/csp_pls_design.m)
%   turns each dataset's own swing/stance onsets into one "step" per interval,
%   identical for every neuron and every behaviour -- reproduced verbatim
%   below as local_step_units. But nothing in this repo scores step-to-step
%   CADENCE REGULARITY: script14/14b/14c (the existing "rhythm example"
%   screens) rank candidates by PLS fit quality (n_steps, ev, p_value), not by
%   how visually regular the stepping itself is, and say so explicitly in
%   their own headers ("no numeric proxy for [regularity] exists ... choice
%   made BY EYE"). This script adds that one missing criterion: coefficient
%   of variation (CV = std/mean) of consecutive step durations, within a
%   physically-contiguous window (same contiguity check
%   csp_kinematic_step_trace.m's own local_best_window uses: every sample
%   between the window's first and last step belongs to one of the window's
%   own step ids, i.e. no gap/segment-boundary is straddled).
%
% METHOD
%   For every dataset, every physically-contiguous window of N consecutive
%   steps (N = 8 down to 5, preferring more steps), compute:
%     - mean step duration (ms) -- kept only if in a locomotion-plausible
%       range (300-700ms/step, per script14's own judgement of what "looks
%       like" real stepping vs. an artefactual multi-second gap)
%     - CV of step duration across the window (lower = more regular)
%     - right hip/knee/ankle angle range across the window (kept only if
%       all three show at least 10 degrees of visible modulation, so the
%       winning window isn't accidentally a flat stretch)
%   The lowest-CV window, among the longest N that has any qualifying
%   candidate at all, wins.
%
% DATA SOURCE: raw per-dataset kinematics via csp_load_dataset/csp_behaviour
% (no run folder, no Ref_table -- this is independent of which analysis run
% is newest).
%
% OUTPUT (figures/)
%   fig6a_kinematic_rhythmic_example_trace.pdf/.png
%       Right hip/knee/ankle angle (deg) vs time (s), winning window, step
%       boundaries marked.
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end
style = csp_figure_style();

datasetParams = csp_params_dataset();
datasetIds = csp_resolve_datasets('all');
minDegRange = 10;
plausibleMsPerStep = [300, 700];
candidateNSteps = 8:-1:5;

%% ===================================================================
%% scan every dataset for the lowest-CV physically-contiguous window, longest N first
%% ===================================================================
best = struct('score', Inf, 'nSteps', 0);
fprintf('=== scanning %d datasets for a regular-cadence rhythmic window ===\n', numel(datasetIds));
for d = 1:numel(datasetIds)
    datasetId = datasetIds{d};
    ds = csp_load_dataset(datasetId, 'params', datasetParams);
    [stepId, intervals] = local_step_units(ds);
    nStepsTotal = numel(intervals);
    if nStepsTotal < min(candidateNSteps); continue; end

    beh = csp_behaviour(datasetId, {'right_hip_*[angle]', 'right_knee_*[angle]', 'right_ankle_*[angle]'});

    for nSteps = candidateNSteps
        for s = 1:(nStepsTotal - nSteps + 1)
            candidateSteps = s:(s + nSteps - 1);
            rawFirst = find(stepId == candidateSteps(1), 1, 'first');
            rawLast = find(stepId == candidateSteps(end), 1, 'last');
            if isempty(rawFirst) || isempty(rawLast); continue; end
            rawRange = rawFirst:rawLast;
            windowStepId = stepId(rawRange);
            actual = unique(windowStepId);
            actual = actual(actual > 0);
            if ~isequal(actual(:)', candidateSteps) || any(windowStepId == 0)
                continue   % gap, segment boundary, or any non-step sample inside the span
            end

            stepDurationsMs = 1000 * intervals(candidateSteps) / ds.sr;
            meanMs = mean(stepDurationsMs);
            if meanMs < plausibleMsPerStep(1) || meanMs > plausibleMsPerStep(2)
                continue
            end
            cv = std(stepDurationsMs) / meanMs;

            windowRange = rawFirst:rawLast;
            degRanges = max(beh.targets(windowRange, :), [], 1) - min(beh.targets(windowRange, :), [], 1);
            if any(degRanges < minDegRange)
                continue
            end

            % prefer more steps (strict priority), then lowest CV within that step count
            qualifies = nSteps > best.nSteps || (nSteps == best.nSteps && cv < best.score);
            if qualifies
                best.score = cv;
                best.nSteps = nSteps;
                best.datasetId = datasetId;
                best.rawFirst = rawFirst;
                best.rawLast = rawLast;
                best.meanMs = meanMs;
                best.cv = cv;
                best.degRanges = degRanges;
            end
        end
    end
end

if ~isfield(best, 'datasetId')
    error('csp_fig6a_kinematic_rhythmic_example_trace:noWindowFound', ...
        'No physically-contiguous, plausible-cadence window found in any dataset.');
end

fprintf('\nWinner: %s, %d steps, %.0fms/step (CV=%.1f%%), hip/knee/ankle range = %s deg\n', ...
    best.datasetId, best.nSteps, best.meanMs, 100*best.cv, mat2str(round(best.degRanges, 1)));

%% ===================================================================
%% re-extract the winning window's traces, and R swing/R stance onset times, in seconds
%% ===================================================================
ds = csp_load_dataset(best.datasetId, 'params', datasetParams);
beh = csp_behaviour(best.datasetId, {'right_hip_*[angle]', 'right_knee_*[angle]', 'right_ankle_*[angle]'});

rows = best.rawFirst:best.rawLast;
t = ds.time(rows) - ds.time(rows(1));
hip = beh.targets(rows, 1);
knee = beh.targets(rows, 2);
ankle = beh.targets(rows, 3);

%% R swing/R stance onset times within the window (not just step boundaries --
%% the step-id scheme above only anchors on ONE event per step; the figure now
%% shows the actual swing and stance onsets themselves, as the PI asked).
swingCol = find(strcmpi(ds.event_names, 'R swing'), 1);
stanceCol = find(strcmpi(ds.event_names, 'R stance'), 1);
swingOnsetRows = rows(ds.event_matrix(rows, swingCol) > 0);
stanceOnsetRows = rows(ds.event_matrix(rows, stanceCol) > 0);
swingOnsetTimes = ds.time(swingOnsetRows) - ds.time(rows(1));
stanceOnsetTimes = ds.time(stanceOnsetRows) - ds.time(rows(1));

%% ===================================================================
%% FIGURE 33a: hip/knee/ankle vs time, step boundaries marked
%% ===================================================================
colors = [
    0.5294 0.8863 0.9255   % hip   (right hip colour from the project's 6-channel palette)
    0.0000 0.7255 0.8510   % knee
    0.0000 0.4510 0.7020   % ankle
    ];

fig = csp_new_figure(style, 'Kinematic rhythmic example', 'double', 0.55);
ax = axes(fig);
ax.Position = [0.09 0.13 0.88 0.68];   % leave headroom above for the 5-entry legend
hold(ax, 'on');
yTop = max([hip; knee; ankle]) * 1.1;

%% shade the swing phase (swing onset -> the next stance onset), leave stance unshaded
for i = 1:numel(swingOnsetTimes)
    nextStance = stanceOnsetTimes(stanceOnsetTimes > swingOnsetTimes(i));
    phaseEnd = t(end);
    if ~isempty(nextStance); phaseEnd = min(phaseEnd, nextStance(1)); end
    patch(ax, [swingOnsetTimes(i), phaseEnd, phaseEnd, swingOnsetTimes(i)], [0, 0, yTop, yTop], ...
        [0.93 0.93 0.93], 'EdgeColor', 'none');
end
hHip = plot(ax, t, hip, 'Color', colors(1, :), 'LineWidth', 1.8);
hKnee = plot(ax, t, knee, 'Color', colors(2, :), 'LineWidth', 1.8);
hAnkle = plot(ax, t, ankle, 'Color', colors(3, :), 'LineWidth', 1.8);
hSwing = gobjects(numel(swingOnsetTimes), 1);
for i = 1:numel(swingOnsetTimes)
    hSwing(i) = xline(ax, swingOnsetTimes(i), '-', 'Color', [0.35 0.35 0.35], 'LineWidth', 1.0);
end
hStance = gobjects(numel(stanceOnsetTimes), 1);
for i = 1:numel(stanceOnsetTimes)
    hStance(i) = xline(ax, stanceOnsetTimes(i), '--', 'Color', [0.35 0.35 0.35], 'LineWidth', 1.0);
end
uistack([hHip, hKnee, hAnkle], 'top');
xlim(ax, [t(1), t(end)]);
ylim(ax, [0, yTop]);
xlabel(ax, 'Time (s)', 'FontSize', style.font_size);
ylabel(ax, 'Joint angle (deg)', 'FontSize', style.font_size);
legHandles = [hHip, hKnee, hAnkle];
legLabels = {'Hip', 'Knee', 'Ankle'};
if ~isempty(hSwing); legHandles(end+1) = hSwing(1); legLabels{end+1} = 'R swing onset'; end
if ~isempty(hStance); legHandles(end+1) = hStance(1); legLabels{end+1} = 'R stance onset'; end
legend(legHandles, legLabels, 'Location', 'northoutside', ...
    'Orientation', 'horizontal', 'Box', 'off', 'FontSize', style.font_size - 2);
title(ax, sprintf('%s -- %d steps, %.0fms/step', strrep(best.datasetId, '_', '\_'), best.nSteps, best.meanMs), ...
    'FontSize', style.title_font_size - 2);
box(ax, 'off');
hold(ax, 'off');

outPathPdf = fullfile(figDir, 'fig6a_kinematic_rhythmic_example_trace.pdf');
exportgraphics(fig, outPathPdf, 'ContentType', 'vector');
fprintf('Saved: %s\n', outPathPdf);
outPathPng = fullfile(figDir, 'fig6a_kinematic_rhythmic_example_trace.png');
exportgraphics(fig, outPathPng, 'Resolution', 200);
fprintf('Saved: %s\n', outPathPng);
close(fig);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_STEP_UNITS Per-sample step id and per-step duration (samples), purely from
%% swing/stance onsets -- verbatim reproduction of source_code/analysis_pls/csp_pls_design.m's
%% own unexported local_step_units, since this script needs it independent of any PLS design.
function [stepId, intervals] = local_step_units(ds)
    names = lower(string(ds.event_names));
    priority = [find(contains(names, "r swing")), ...
        find(contains(names, "l swing")), find(contains(names, "swing")), ...
        find(contains(names, "stance"))];
    priority = unique(priority, 'stable');
    stepId = zeros(size(ds.segment_id));
    intervals = zeros(0, 1);
    nextStep = 0;
    segments = unique(ds.segment_id(ds.segment_id > 0), 'stable');
    for s = segments(:)'
        anchors = [];
        for c = priority(:)'
            candidate = find(ds.segment_id == s & ds.event_matrix(:, c) > 0);
            if numel(candidate) >= 2
                anchors = candidate;
                break
            end
        end
        for k = 1:numel(anchors)-1
            nextStep = nextStep + 1;
            stepId(anchors(k):anchors(k+1)-1) = nextStep;
            intervals(end+1, 1) = anchors(k+1) - anchors(k); %#ok<AGROW>
        end
    end
    intervals = intervals(isfinite(intervals) & intervals > 0);
end

%% CSP_EDFIG6B_JOINTS_BY_TRACKING (formerly script47_kin_pairs_channel_pie_by_track.m) -- PLS2-kinematics (neuron x angle) PAIRS: joint-angle distribution of track+ vs track- pairs, as pies
%
% DEFINITIONS
%   pair        every PLS2-kinematics significant (neuron, angle channel) pair
%               of the production kinematics run (129 runway, 130 ladder).
%   track+      p < 0.05 AND r > 0 for the real-vs-predicted step amplitude of
%               THAT pair (same rule as csp_fig6f_kinematic_ev_vs_lag / Fig. 6e top panel).
%   joint       hip / knee / ankle, left and right pooled (as in the text tests).
%
% DATA SOURCE (READ, NOT REFIT)
%   <runsRoot>/20260928_115738_kinematics_n2000/tables/kinematic_step_amplitude_pairs.tsv
%   (same run as csp_fig6f_kinematic_ev_vs_lag; settings_profile = legacy_cleanup_v2).
%
% OUTPUTS (figures/)
%   edfig6ba_kin_pairs_channel_pie_by_track.png/.pdf
%   edfig6b_kin_pairs_channel_counts.tsv   pair counts per task x track x channel (durable)
%   edfig6b_kin_pairs_joint_tests.tsv      joint-level Fisher tests, per task
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
p = csp_paths();
pairsTsv = fullfile(p.runsRoot, '20260928_115738_kinematics_n2000', 'tables', 'kinematic_step_amplitude_pairs.tsv');
if ~isfile(pairsTsv)
    error('csp_edfig6b_joints_by_tracking:noPairsTable', 'Not found: %s', pairsTsv);
end
pairT = readtable(pairsTsv, 'FileType', 'text', 'Delimiter', '\t');

%% flag track+ pairs and parse the channel name ("right_hip [angle]" -> "right hip")
pairT.track = pairT.p_value < 0.05 & pairT.r > 0;
pairT.channel = strrep(regexprep(string(pairT.behaviour), '\s*\[angle\]$', ''), '_', ' ');
labels = {'right ankle', 'right knee', 'right hip', 'left ankle', 'left knee', 'left hip'};
colors = [0.0000 0.4510 0.7020; 0.0000 0.7255 0.8510; 0.5294 0.8863 0.9255; ...
    0.8510 0.4000 0.0000; 0.9922 0.6863 0.4196; 0.9647 0.8667 0.7804];   % same as script32
tasks = {'runway', 'ladder'};
taskTitles = {'Runway', 'Ladder'};
if ~all(ismember(pairT.channel, labels))
    error('csp_edfig6b_joints_by_tracking:unknownChannel', 'Unexpected channel names in the pairs table.');
end

%% count pairs per task x track x channel
records = {};
for t = 1:numel(tasks)
    for s = [true false]
        inCell = strcmp(pairT.condition, tasks{t}) & pairT.track == s;
        for c = 1:6
            records(end+1, :) = {tasks{t}, ternary(s, 'track+', 'track-'), labels{c}, nnz(inCell & pairT.channel == labels{c})}; %#ok<AGROW>
        end
    end
end
countT = cell2table(records, 'VariableNames', {'condition', 'track', 'channel', 'n_pairs'});
writetable(countT, fullfile(figDir, 'edfig6b_kin_pairs_channel_counts.tsv'), 'FileType', 'text', 'Delimiter', '\t');

%% joint-level Fisher tests (left + right pooled), track+ vs track- pairs, per task
joints = {'hip', 'knee', 'ankle'};
testRecords = {};
for t = 1:numel(tasks)
    inTask = strcmp(pairT.condition, tasks{t});
    for j = 1:numel(joints)
        isJoint = contains(pairT.channel, joints{j});
        a = nnz(inTask & isJoint & pairT.track);   b = nnz(inTask & ~isJoint & pairT.track);
        c = nnz(inTask & isJoint & ~pairT.track);  d = nnz(inTask & ~isJoint & ~pairT.track);
        [~, pF] = fishertest([a b; c d]);
        fprintf('%s %-5s: track+ %d/%d (%.1f%%) vs track- %d/%d (%.1f%%), Fisher p=%.3g\n', tasks{t}, joints{j}, ...
            a, a + b, 100 * a / (a + b), c, c + d, 100 * c / (c + d), pF);
        testRecords(end+1, :) = {tasks{t}, joints{j}, a, a + b, c, c + d, pF}; %#ok<AGROW>
    end
end
testT = cell2table(testRecords, 'VariableNames', {'condition', 'joint', 'n_trackplus', 'N_trackplus', 'n_trackminus', 'N_trackminus', 'p_fisher'});
writetable(testT, fullfile(figDir, 'edfig6b_kin_pairs_joint_tests.tsv'), 'FileType', 'text', 'Delimiter', '\t');

%% draw 4 pies: {Runway, Ladder} x {track+, track-}
style = csp_figure_style();
fig = csp_new_figure(style, 'PLS2-kinematics pairs by tracking status', 'double', 1.0);
tl = tiledlayout(fig, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
statuses = [true false];
statusNames = {'track+', 'track-'};
for s = 1:2
    for t = 1:numel(tasks)
        ax = nexttile(tl, (s - 1) * numel(tasks) + t);
        inCell = strcmp(pairT.condition, tasks{t}) & pairT.track == statuses(s);
        counts = arrayfun(@(c) nnz(inCell & pairT.channel == labels{c}), 1:6);
        h = csp_round_pie(ax, counts, labels, 'font_scale', 0.85);
        for c = 1:6
            h(2*c-1).FaceColor = colors(c, :);
        end
        title(ax, sprintf('%s, %s pairs (n=%d)', taskTitles{t}, statusNames{s}, sum(counts)), 'FontSize', style.title_font_size);
    end
end
sgtitle(tl, 'PLS2-kinematics (neuron x angle) pairs, split by amplitude-tracking status', 'FontSize', style.title_font_size);
exportgraphics(fig, fullfile(figDir, 'edfig6ba_kin_pairs_channel_pie_by_track.png'), 'Resolution', 300, 'BackgroundColor', 'white');
exportgraphics(fig, fullfile(figDir, 'edfig6ba_kin_pairs_channel_pie_by_track.pdf'), 'BackgroundColor', 'white', 'ContentType', 'vector');
close(fig);

%% LOCAL FUNCTIONS

%% TERNARY Return a when cond is true, else b.
function out = ternary(cond, a, b)
    if cond
        out = a;
    else
        out = b;
    end
end

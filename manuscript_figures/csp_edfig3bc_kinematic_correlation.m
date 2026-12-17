%% CSP_EDFIG3BC_KINEMATIC_CORRELATION (formerly Kinematics_vs_ephys_Elock.m, branch cleanup_v2) -- Neural correlation with kinematic position and velocity, Ext. Data Fig. 3b,c
%
% Per neuron, the Pearson correlation between its firing and the kinematic
% position (KinCorrPos_r/_p) and velocity (KinCorrVel_r/_p) in the event-locking
% window, read from the frozen reference table (no refit). Neurons with no
% valid correlation (NaN) are left out. Runway = 'Catwalk' rows.
%
% OUTPUTS (written next to this script, in figures/)
%   edfig3b_kinematic_correlation_per_neuron.pdf/.png
%       r per neuron (all and p < alpha), runway and ladder, position and
%       velocity, with the r distributions on the right.
%   edfig3c_position_vs_velocity_correlation.pdf/.png
%       Position r against velocity r, per task.
%   edfig3bc_kinematic_correlation_summary.tsv
%       n valid, n significant, mean and median r per task and measure.
%
% Author: Charlotte Bichara

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

alpha = 0.05;
behaviourNames = {'Catwalk', 'Ladder'};
taskLabels = {'Runway', 'Ladder'};
No_SS_Cluster_ID_Table = csp_load_reference_table('eventlock_psth_table_4eventsPAPER2.mat');

%% collect the correlations of each task
posR = cell(1, 2); posP = cell(1, 2);
velR = cell(1, 2); velP = cell(1, 2);
for b = 1:2
    rows = strcmpi(string(No_SS_Cluster_ID_Table.Behavior), behaviourNames{b});
    posR{b} = No_SS_Cluster_ID_Table.KinCorrPos_r(rows);
    posP{b} = No_SS_Cluster_ID_Table.KinCorrPos_p(rows);
    velR{b} = No_SS_Cluster_ID_Table.KinCorrVel_r(rows);
    velP{b} = No_SS_Cluster_ID_Table.KinCorrVel_p(rows);
end

%% figure 3b: r per neuron and r distributions
fig1 = figure('Color', 'w', 'Position', [100 100 1500 850]);
sgtitle('Neural encoding of locomotor kinematics', 'FontSize', 18, 'FontWeight', 'bold');
measures = {'Position', 'Velocity'};
rAll = {posR, velR};
pAll = {posP, velP};
for m = 1:2
    for b = 1:2
        subplot(2, 3, (m - 1) * 3 + b);
        local_neuron_panel(rAll{m}{b}, pAll{m}{b}, alpha, sprintf('%s - %s', taskLabels{b}, measures{m}));
    end
    subplot(2, 3, (m - 1) * 3 + 3);
    local_distribution_panel(rAll{m}, taskLabels, sprintf('%s correlation', measures{m}));
end

%% figure 3c: position r against velocity r
fig2 = figure('Color', 'w', 'Position', [200 150 1200 550]);
sgtitle('Position versus velocity encoding', 'FontSize', 18, 'FontWeight', 'bold');
for b = 1:2
    subplot(1, 2, b);
    hold on
    valid = ~isnan(posR{b}) & ~isnan(velR{b});
    scatter(posR{b}(valid), velR{b}(valid), 60, 'filled');
    xline(0, 'k-', 'LineWidth', 0.8); yline(0, 'k-', 'LineWidth', 0.8);
    xline(0.3, 'k--', 'LineWidth', 0.7); yline(0.3, 'k--', 'LineWidth', 0.7);
    xlabel('Position Pearson r'); ylabel('Velocity Pearson r');
    title(taskLabels{b});
    xlim([-1 1]); ylim([-1 1]);
    axis square
    box off
end

%% summary table and printout
rows = struct('task', {}, 'measure', {}, 'n_valid', {}, 'n_significant', {}, 'mean_r', {}, 'median_r', {});
for m = 1:2
    for b = 1:2
        r = rAll{m}{b};
        p = pAll{m}{b};
        valid = ~isnan(r);
        rows(end + 1) = struct('task', taskLabels{b}, 'measure', measures{m}, ... %#ok<SAGROW>
            'n_valid', nnz(valid), 'n_significant', nnz(p(valid) < alpha), ...
            'mean_r', mean(r(valid)), 'median_r', median(r(valid)));
    end
end
summaryT = struct2table(rows);
disp(summaryT);
writetable(summaryT, fullfile(figDir, 'edfig3bc_kinematic_correlation_summary.tsv'), 'FileType', 'text', 'Delimiter', '\t');

%% save the figures
exportgraphics(fig1, fullfile(figDir, 'edfig3b_kinematic_correlation_per_neuron.pdf'), 'ContentType', 'vector');
exportgraphics(fig1, fullfile(figDir, 'edfig3b_kinematic_correlation_per_neuron.png'), 'Resolution', 200);
exportgraphics(fig2, fullfile(figDir, 'edfig3c_position_vs_velocity_correlation.pdf'), 'ContentType', 'vector');
exportgraphics(fig2, fullfile(figDir, 'edfig3c_position_vs_velocity_correlation.png'), 'Resolution', 200);
fprintf('Saved: %s\n', fullfile(figDir, 'edfig3b_kinematic_correlation_per_neuron.pdf'));
fprintf('Saved: %s\n', fullfile(figDir, 'edfig3c_position_vs_velocity_correlation.pdf'));
close(fig1); close(fig2);

%% LOCAL FUNCTIONS

%% LOCAL_NEURON_PANEL Pearson r of every neuron with valid r, significant ones drawn larger.
function local_neuron_panel(r, p, alpha, panelTitle)
    hold on
    valid = ~isnan(r);
    rValid = r(valid);
    pValid = p(valid);
    neuron = 1:numel(rValid);
    scatter(neuron, rValid, 45, 'filled');
    sig = pValid < alpha;
    scatter(neuron(sig), rValid(sig), 75, 'filled');
    yline(0, 'k-', 'LineWidth', 0.8);
    yline(0.3, 'k--', 'LineWidth', 0.7);
    yline(-0.3, 'k--', 'LineWidth', 0.7);
    xlabel('Neuron'); ylabel('Pearson r');
    title(panelTitle);
    ylim([-1 1]);
    xlim([0 max(1, numel(rValid) + 1)]);
    box off
end

%% LOCAL_DISTRIBUTION_PANEL Probability histograms of r, runway and ladder.
function local_distribution_panel(rByTask, taskLabels, panelTitle)
    hold on
    for b = 1:2
        r = rByTask{b};
        histogram(r(~isnan(r)), 'BinEdges', -1:0.1:1, 'Normalization', 'probability', ...
            'DisplayName', taskLabels{b});
    end
    xline(0, 'k-', 'LineWidth', 0.8);
    xlabel('Pearson r'); ylabel('Proportion of neurons');
    title(panelTitle);
    xlim([-1 1]);
    legend('Location', 'best');
    box off
end

%Analysis_Phase_Lock


% recordingLoco = [1,8,0,16,18,19,21,23,24]; % 14 == 0 untill TTL issue solved
% recordingLadder= [0,10,15,16,18,20,21,23,0];
% recordingObstacle = [1,8,19,22,23,24];

% Source files
recordingLoco = [1,8,16,18,19,21,23]; % 14 == 0 untill TTL issue solved
recordingLadder= [0,10,16,18,20,21,23]; % 15 == 0 untill TTL issue solved
recordingObstacle = [1,8,0,0,19,22,23]; % 14 removed TTL issue

analyse_ladder=1;
zthresh = 1.96;
%load('No_SS_Cluster_ID_Table.mat')
load('matrixes_FR_and_Null_iter1_onNOStepsSelection_DTW.mat')

behaviors = {'Catwalk', 'Ladder'};

concat_matrix_cat =[];
concat_matrix_ladder =[];
concat_matrix_obstacle =[];
opto_cat =[];
opto_ladder =[];
opto_obstacle =[];

time_locked_cat=[];
time_locked_skilled=[];

Z_matrix =[];
rec_nb_cat = [];
rec_nb_lad = [];
rec_nb_obs = [];
%load('matrixes_FR_and_Null_iter1_onSavedStepsSelection_DTW.mat')
for j = 1:2%3
    if j == 1
        MapsBin_all_rec_catwalk_iter = Maps_all_rec_catwalk_iter;
        Null_dist = nullDistributions_cat_iter;
        Matrix = MapsBin_all_rec_catwalk_iter;
        recording =  recordingLoco;
        paired_cat =[];
    elseif j == 2
        
        recordingskilled = recordingLadder;
        MapsBin_all_rec_skilled_iter = Maps_all_rec_ladder_iter;
        Null_dist = nullDistributions_lad_iter;
        Matrix = MapsBin_all_rec_skilled_iter;
        recording =  recordingskilled;

    end


    % Preallocate result
    Z_matrix = [];
    meanMatrices = cell(1, length(Matrix{1}));
    
    for rec = 1:length(Matrix{1})
       if j == 2 && rec == 1
            continue
        end
        lines = find(No_SS_Cluster_ID_Table.Recording == recording(rec) & strcmp(No_SS_Cluster_ID_Table.Behavior, behaviors{j}));
        
        % Initialize a temporary cell to collect matrices from all iterations for this recording
        tempMatrices = cell(1, length(Matrix));
        null_dist_matrix = cell(1, length(Matrix));

        for iter = 1:length(Matrix)
            tempMatrices{iter} = Matrix{iter}{rec};          % [nClu x nBins]
            null_dist_matrix{iter} = Null_dist{iter}{rec};   % 1 x nClu cell of [nShuffles x nBins]
        end


        % Stack across iterations
        allMatrices = cat(3, tempMatrices{:});               % [nClu x nBins x nIter]
        meanMatrices{rec} = mean(allMatrices, 3);            % [nClu x nBins]
        [nClu, nBins] = size(meanMatrices{rec});

        % Initialize Z matrix for this recording
        Z = zeros(nClu, nBins);


        % Compute minmax per cluster
        for clu = 1:nClu
            % Gather all nulls for this cluster

            row = meanMatrices{rec}(clu, :);
            %Z(clu, :) = row;%(row - min(row)) / (max(row) - min(row));

            % Compute Z-score per cluster

            % Gather all nulls for this cluster
            allNulls = cell2mat(cellfun(@(x) x{clu}, null_dist_matrix, 'UniformOutput', false)');

            null_mean = mean(allNulls, 1);               % [1 x nBins]
            null_std  = std(allNulls, [], 1);            % [1 x nBins]
            Z(clu, :) = (meanMatrices{rec}(clu, :) - null_mean) ./ null_std;
        end
       
        % T = size(Z,2);
        % T2 = floor(T/2)*2;            % ensure even
        % Z = Z(:,1:T2);
        % Z = squeeze(mean(reshape(Z, size(Z,1), 2, []), 2));
        Z_matrix{rec} = Z;

        
        if j == 1
            concat_matrix_cat = [concat_matrix_cat; Z_matrix{rec}];
            opto_cat = [opto_cat; No_SS_Cluster_ID_Table.optotagging(find(No_SS_Cluster_ID_Table.Recording == recording(rec) & strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk')))];
            rec_nb_cat = [rec_nb_cat; recording(rec)*ones(length(lines),1)];
        elseif j == 2
            concat_matrix_ladder = [concat_matrix_ladder; Z_matrix{rec}];
            opto_ladder = [opto_ladder; No_SS_Cluster_ID_Table.optotagging(find(No_SS_Cluster_ID_Table.Recording == recording(rec) & strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder')))];
            rec_nb_lad = [rec_nb_lad; recording(rec)*ones(length(lines),1)];
        end

    end    
end

%%
fig1 = figure;
hold on

all_peak =[];
Zsmooth = 5;

mean_all_step= load('mean_all_step_per_task_warped.mat');
[~,transition_cat]=max(resample(mean_all_step.mean_all_step_per_task{1}, 1, 2));
[~,transition_lad]=max(resample(mean_all_step.mean_all_step_per_task{2}, 1, 2));
[~,transition_obs]=max(resample(mean_all_step.mean_all_step_per_task{3}, 1, 2));

n = [1,2];

for behav = n
    if behav == 1
        concat_matrix = concat_matrix_cat;
        opto = opto_cat;
        transition = transition_cat;
        prefPhase = No_SS_Cluster_ID_Table.prefPhaseP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk')));
    elseif behav == 2
        concat_matrix = concat_matrix_ladder;
        opto = opto_ladder;
        transition = transition_lad;
        prefPhase = No_SS_Cluster_ID_Table.prefPhaseP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder')));
    end

    
    transition = transition/2;

    [peakZ, peak_indices] = max(concat_matrix, [], 2);
    for i = 1:length(peak_indices)
        if isnan(peakZ(i)) | (peakZ(i)>-zthresh & peakZ(i)<zthresh)
            peak_indices(i)=0;
        end
    end

    [~, sorted_order] = sort(peak_indices,'ascend');

    concat_matrix_ordered = concat_matrix(sorted_order, :); % Reorder activity matrix
    
    %smooth no border effect
    Sconcat_matrix_ordered=[];
    halfWin = floor(Zsmooth/2);
    Z_padded = [concat_matrix_ordered(:,end-halfWin+1:end), concat_matrix_ordered, concat_matrix_ordered(:,1:halfWin)];
    for i = 1:size(concat_matrix_ordered,1)
        Sconcat_matrix_ordered(i,:) = smooth(Z_padded(i,:),Zsmooth);
    end
    Sconcat_matrix_ordered = Sconcat_matrix_ordered(:,halfWin+1:end-halfWin);
    
    figure(fig1)
    subplot(1,length(n),behav)
    imagesc(Sconcat_matrix_ordered)
    hold on
    yy = 1:length(peak_indices);

    if behav == 1
        colorbar
    end

    scatter(peak_indices(sorted_order), yy,2, 'filled', 'r')
    hold on
    
    apply_z_colormap(4, 1.96);
    
    xline(transition,'r','LineWidth',2)

    title(behaviors{behav})


    all_peak = [all_peak; peak_indices];

end

%%   comparison of approaches


recordingLoco = [1,8,16,18,19,21,23]; % 14 == 0 untill TTL issue solved
recordingLadder= [0,10,16,18,20,21,23]; % 15 == 0 untill TTL issue solved

for condition = 1:2
    load('matrixes_FR_and_Null_iter1_onNOStepsSelection_DTW.mat')
    if condition == 1
        recording=recordingLoco;
        Maps_FR_DTW = Maps_all_rec_catwalk_iter{1};
        WGO = 'Catwalk';
    elseif condition == 2
        recording = recordingLadder;
        Maps_FR_DTW = Maps_all_rec_ladder_iter{1};
        WGO = 'Ladder';
    end
    
    for rec = 1:length(Maps_FR_DTW)
        if isempty(Maps_FR_DTW{rec})
            continue
        end
        for clu = 1:size(Maps_FR_DTW{rec},1)
            lines = find(No_SS_Cluster_ID_Table.Recording == recording(rec) & strcmp(No_SS_Cluster_ID_Table.Behavior, WGO));
            line = lines(clu);
            
            mean_vec = Maps_FR_DTW{rec}(clu, :);
        
            % real peak
            
            win_added = round(length(mean_vec)/12); % 1/6 du pas (1/12 de chaque coté du pic)
            [~,peak_PL] = max(mean_vec);
            if peak_PL <= win_added
                win_peak = 1:peak_PL+win_added;
            elseif length(mean_vec)- peak_PL < win_added
                win_peak = peak_PL-win_added:size(mean_vec,2);
            else
                win_peak = peak_PL-win_added:peak_PL+win_added;
            end
            
            idx_peak = win_peak;
            Peak_FR=mean_vec(idx_peak);

            Xs = sort(mean_vec);                 % sort ascending
            BL_thirdLow = mean(Xs(1:floor(numel(mean_vec)/3)));       % mean of smallest third
            baseline = BL_thirdLow; 
            
            %real peak
            No_SS_Cluster_ID_Table.real_peak_periodNoSS(line) = mean(Peak_FR);
            No_SS_Cluster_ID_Table.Baseline_FRNoSS(line) = baseline;
        end
    end
end

%

fig1 = figure;
fig_bar = figure;
fig2 = figure;

con = 1:2;

thresh = 50; %
idx_StrideMod=[];idx_Phase_locked=[];idx_event_locked=[];
for condition = con
    if condition == 1
        WGO = 'Catwalk';
    elseif condition == 2
        WGO = 'Ladder';
    end
    figure(fig1)
    idx_sel = find(strcmp(No_SS_Cluster_ID_Table.Behavior, WGO));% & No_SS_Cluster_ID_Table.optotagging);
    idx_opto = No_SS_Cluster_ID_Table.optotagging==1 & strcmp(No_SS_Cluster_ID_Table.Behavior, WGO) & No_SS_Cluster_ID_Table.numSPK_allsteps>20;
    peak = No_SS_Cluster_ID_Table.real_peak_periodNoSS(idx_sel);
    BL = No_SS_Cluster_ID_Table.Baseline_FRNoSS(idx_sel);
  
    Stat_MI = (1 - (BL./peak))*100;

    % enleve les <20spk pour les opto séparément
    peak_opto = No_SS_Cluster_ID_Table.real_peak_periodNoSS(idx_opto);
    BL_opto = No_SS_Cluster_ID_Table.Baseline_FRNoSS(idx_opto);
    Stat_MI_opto = (1 - (BL_opto./peak_opto))*100;
    MI_opto(condition) = sum(Stat_MI_opto >= 50, 'omitnan');

    %jitter = -0.2 + 0.4 * rand;
    subplot(1,2,1)
    hold on
    scatter(condition*ones(length(Stat_MI),1),Stat_MI,'filled','jitter','on')

    subplot(1,2,2)
    hold on
    bar(condition,numel(find(Stat_MI> thresh)));

    idx_StrideMod{condition} = find(Stat_MI> thresh & No_SS_Cluster_ID_Table.numSPK_allsteps(idx_sel)>20);

    Phaselock_metricP = No_SS_Cluster_ID_Table.Phaselock_metricP(idx_sel);
    idx_Phase_locked{condition} = find(Phaselock_metricP<0.05 & No_SS_Cluster_ID_Table.numSPK_allsteps(idx_sel) >= 20);
    Amp_mod_phase_lock{condition} = No_SS_Cluster_ID_Table.Zscore_phase_lock(idx_sel);

    idx_valid = cellfun(@(x) any(x == 1), No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior);
    idx_event_locked{condition} = find(idx_valid(idx_sel) & No_SS_Cluster_ID_Table.numSPK_allsteps(idx_sel) >= 20);
   
    num_SM = numel(idx_StrideMod{condition});
    num_PL = numel(idx_Phase_locked{condition});
    num_tot = numel(idx_sel);
    
    figure(fig_bar)
    hold on
    bar([condition],[100*num_SM/num_tot],'BarWidth',0.2)
    bar([condition+0.5],[100*num_PL/num_tot],'BarWidth',0.2)
    hold off

    figure(fig2)
    hold on

    y = Amp_mod_phase_lock{condition}(idx_Phase_locked{condition});

    bar(condition, nanmean(y), 'BarWidth', 0.2);
    errorbar(condition, nanmean(y), nanstd(y)/sqrt(length(y)), ...
             'k', 'LineStyle', 'none');
    scatter(condition*ones(length(y),1), y, 'filled', 'jitter','on');

    hold off
end

figure(fig1)
subplot(1,2,1)
xlim([0 3])
xticks([1,2])
xticklabels(behaviors)
yline(thresh)
ylim([0 100])
ylabel('MI (%)')

subplot(1,2,2)
xlim([0 3])
xticks([1,2])
xticklabels(behaviors)
ylabel('# neurons')
title(sprintf('Neurons > %d', thresh))


figure(fig_bar)
xticks([1,1.5,2,2.5])
xticklabels({'Stride Catwalk','Phase Catwalk','Stride Ladder','Phase Ladder'})
ylabel('# neurons')
title(sprintf('Phase locked %'))
ylim([1 100])

figure(fig2)
xticks([1,2])
xticklabels({'Catwalk','Ladder'})
ylabel('Phase-locked metric')
title(sprintf('Phase locking amp %'))

kstest((Amp_mod_phase_lock{2}(idx_Phase_locked{2}) - mean(Amp_mod_phase_lock{2}(idx_Phase_locked{2}))) / std(Amp_mod_phase_lock{2}(idx_Phase_locked{2})))
[a,b]=ttest2(Amp_mod_phase_lock{1}(idx_Phase_locked{1}),Amp_mod_phase_lock{2}(idx_Phase_locked{2}))

%% --- Compute all 7 regions ---
% ============================================================
% Venn Diagram - circles proportional to set size
% ============================================================

for condition = 1
    if condition == 1
        WGO = 'Catwalk';
    elseif condition == 2
        WGO = 'Ladder';
    end% --- Compute all 7 regions ---

    
    A = idx_StrideMod{condition};
    B = idx_Phase_locked{condition};
    C = idx_event_locked{condition};
    
    AB  = intersect(A, B);
    AC  = intersect(A, C);
    BC  = intersect(B, C);
    ABC = intersect(AB, C);
    
    A_only  = setdiff(A, union(B, C));
    B_only  = setdiff(B, union(A, C));
    C_only  = setdiff(C, union(A, B));
    AB_only = setdiff(AB, C);
    AC_only = setdiff(AC, B);
    BC_only = setdiff(BC, A);
    
    % --- Print summary ---
    fprintf('\n=== Venn Diagram Summary ===\n');
    fprintf('A only (StrideMod):    [%s]  n=%d\n', num2str(A_only),  numel(A_only));
    fprintf('B only (Phase_locked): [%s]  n=%d\n', num2str(B_only),  numel(B_only));
    fprintf('C only (event_locked): [%s]  n=%d\n', num2str(C_only),  numel(C_only));
    fprintf('A ∩ B only:            [%s]  n=%d\n', num2str(AB_only), numel(AB_only));
    fprintf('A ∩ C only:            [%s]  n=%d\n', num2str(AC_only), numel(AC_only));
    fprintf('B ∩ C only:            [%s]  n=%d\n', num2str(BC_only), numel(BC_only));
    fprintf('A ∩ B ∩ C (all three): [%s]  n=%d\n', num2str(ABC),     numel(ABC));
    
    % --- Build zone area vector Z for venn() ---
    % Z = [z1, z2, z3, z12, z13, z23, z123]
    % where zones are EXCLUSIVE counts (no double-counting)
    Z = [
        numel(A_only),   ...   % A only
        numel(B_only),   ...   % B only
        numel(C_only),   ...   % C only
        numel(AB_only),  ...   % A∩B only (not C)
        numel(AC_only),  ...   % A∩C only (not B)
        numel(BC_only),  ...   % B∩C only (not A)
        numel(ABC)       ...   % A∩B∩C
    ];
    %Z(Z < 2) = 0;
    % --- Plot with venn() ---
    figure('Color', 'w', 'Position', [100 100 700 580]);
    axis equal; axis off; hold on;
    disp('Z vector:');
    disp(Z);
    
    disp('Sum Z:');
    disp(sum(Z));
    
    disp('Pairwise consistency checks:');
    fprintf('A only + AB only + AC only + ABC = %d\n', ...
        Z(1) + Z(4) + Z(5) + Z(7));
    
    fprintf('B only + AB only + BC only + ABC = %d\n', ...
        Z(2) + Z(4) + Z(6) + Z(7));
    
    fprintf('C only + AC only + BC only + ABC = %d\n', ...
        Z(3) + Z(5) + Z(6) + Z(7));
    [H, S] = venn(Z, ...
        'FaceColor', {[0.6 0.5 0.95], [0.3 0.8 0.65], [0.98 0.72 0.25]}, ...
        'FaceAlpha', {0.45, 0.45, 0.45}, ...
        'EdgeColor', {[0.4 0.3 0.75], [0.1 0.6 0.45], [0.75 0.5 0.1]}, ...
        'LineWidth', 2);
    
    % --- Label each zone at its centroid ---
    zone_counts = [numel(A_only), numel(B_only), numel(C_only), ...
                   numel(AB_only), numel(AC_only), numel(BC_only), numel(ABC)];
    zone_labels = {'A only','B only','C only','A∩B','A∩C','B∩C','A∩B∩C'};
    
    for i = 1:7
        if zone_counts(i) > 0
            text(S.ZoneCentroid(i,1), S.ZoneCentroid(i,2), ...
                sprintf('%s\nn=%d', zone_labels{i}, zone_counts(i)), ...
                'HorizontalAlignment', 'center', ...
                'FontSize', 9, 'Color', [0.1 0.1 0.1]);
        end
    end
    
    % --- Circle labels outside ---
    circle_names = {'idx\_StrideMod', 'idx\_Phase\_locked', 'idx\_event\_locked'};
    offsets = [-1, 1.3;  1, 1.3;  0, -1.3];  % direction multipliers per circle
    
    for i = 1:3
        cx = S.Position(i,1);
        cy = S.Position(i,2);
        r  = S.Radius(i);
        tx = cx + offsets(i,1) * r * 0.9;
        ty = cy + offsets(i,2) * r * 0.7;
        % text(tx, ty, sprintf('%s\n(n=%d)', circle_names{i}, numel([A;B;C]{i})), ...
        %     'HorizontalAlignment', 'center', ...
        %     'FontWeight', 'bold', 'FontSize', 10);
    end
    XX = sprintf('Venn Diagram: Stride / Phase-locked / Event-locked indices : %s', behaviors{condition});
    title(XX, ...
        'FontSize', 13, 'FontWeight', 'bold');
end

%%

Paired_rec = intersect(recordingLadder,recordingLoco);


%AB_only_cat : paired rec 18,18,23 clu ID 56,66,63 line 60,64,109
%AB_only_lad : paired rec 18,18,23 clu ID 56,66,63 line 151,155,208


%AC_only_cat : paired rec 18,18,18,23 clu ID 52,62,72,37 line 58,63,65,105
%AC_only_cat : paired rec 18,18,18,23 clu ID 52,62,72,37 line 149,154,156,204 


% 58,149,63,154,65,156,105,204 


%Analysis_Phase_Lock

% recordingLoco = [1,8,0,16,18,19,21,23,24]; % 14 == 0 untill TTL issue solved
% recordingLadder= [0,10,15,16,18,20,21,23,0];
% recordingObstacle = [1,8,19,22,23,24];

% Source files
recordingLoco = [1,8,16,18,19,21,23]; % 14 == 0 untill TTL issue solved
recordingLadder= [0,10,16,18,20,21,23]; % 15 == 0 untill TTL issue solved
recordingObstacle = [1,8,0,0,19,22,23]; % 14 removed TTL issue


paired_analysis =0;
zthresh = 1.96;
%load('No_SS_Cluster_ID_Table.mat')

behav = {'Catwalk', 'Ladder', 'Obstacle'};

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
%load('Phase_lock_matrixes_ladder_27_iter_stepsSel_FR_with_DTWn8noFilter.mat')
for j = 1:2%3
    if j == 1
        MapsBin_all_rec_catwalk_iter = Maps_all_rec_catwalk_iter;
        Matrix = MapsBin_all_rec_catwalk_iter(1);
        recording =  recordingLoco;
        paired_cat =[];
    elseif j == 2
        
        recordingskilled = recordingLadder;
        MapsBin_all_rec_skilled_iter = Maps_all_rec_ladder_iter;
        Matrix = MapsBin_all_rec_skilled_iter(1);
        recording =  recordingskilled;

    end


    % Preallocate result
    Z_matrix = cell(1, length(Matrix{1}));
    meanMatrices = cell(1, length(Matrix{1}));
    % if j == 2
    %     Matrix{1}(:, 1)=[];
    % end

    for rec = 1:length(Matrix{1})
       % if recording(rec) == 0
       %      continue
       %  end
        lines = find(No_SS_Cluster_ID_Table.Recording == recording(rec) & strcmp(No_SS_Cluster_ID_Table.Behavior, behav{j}));
        
        % Initialize a temporary cell to collect matrices from all iterations for this recording
        tempMatrices = cell(1, length(Matrix));

        for iter = 1:length(Matrix)
            tempMatrices{iter} = Matrix{iter}{rec};          % [nClu x nBins]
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
            Z(clu, :) = row;%(row - min(row)) / (max(row) - min(row));
        end
       
        T = size(Z,2);
        T2 = floor(T/2)*2;            % ensure even
        Z = Z(:,1:T2);
        %Z = squeeze(mean(reshape(Z, size(Z,1), 2, []), 2));
        Z_matrix{rec} = Z;

        [peakR, peak_indicesRec] = max(Z_matrix{rec}, [], 2);

        if j == 1
            concat_matrix_cat = [concat_matrix_cat; Z_matrix{rec}];
            opto_cat = [opto_cat; No_SS_Cluster_ID_Table.optotagging(find(No_SS_Cluster_ID_Table.Recording == recording(rec) & strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk')))];
            rec_nb_cat = [rec_nb_cat; recording(rec)*ones(length(lines),1)];
            % time_locked_cat = [time_locked_cat; No_SS_Cluster_ID_Table.time_to_event(lines)~=0];
        elseif j == 2
            concat_matrix_ladder = [concat_matrix_ladder; Z_matrix{rec}];
            opto_ladder = [opto_ladder; No_SS_Cluster_ID_Table.optotagging(find(No_SS_Cluster_ID_Table.Recording == recording(rec) & strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder')))];
            rec_nb_lad = [rec_nb_lad; recording(rec)*ones(length(lines),1)];
            % time_locked_skilled = [time_locked_skilled; No_SS_Cluster_ID_Table.time_to_event(lines)~=0];
        end

    end    
end
%%


% Paired rec
valuesToReplace = intersect(recordingLadder,recordingLoco);
paired_cat_L = ismember(rec_nb_cat, valuesToReplace);
paired_lad = ismember(rec_nb_lad, valuesToReplace);


if paired_analysis == 1
    concat_matrix_ladder = concat_matrix_ladder(find(paired_lad==1),:);
    opto_ladder = opto_ladder(find(paired_lad==1));
    concat_matrix_cat = concat_matrix_cat(find(paired_cat_L==1),:);
    opto_cat = opto_cat(find(paired_cat_L==1));
    behav2 = {'Catwalk lad', 'Ladder'};
end

%%

fig1 = figure;
hold on
fig2 = figure;
hold on

Zsmooth = 10;

mean_all_step= load('mean_all_step_per_task_warped.mat');
[~,transition_cat]=max(resample(mean_all_step.mean_all_step_per_task{1}, 1, 2));
[~,transition_lad]=max(resample(mean_all_step.mean_all_step_per_task{2}, 1, 2));
[~,transition_obs]=max(resample(mean_all_step.mean_all_step_per_task{3}, 1, 2));



if paired_analysis == 1
    %n = [1,2,4];
    disp('warning, update line')
else
    n = [1,2];
    behaviors_used = n;              % [1,2] -> Catwalk, Ladder
    labels = behav(behaviors_used);  % {'Catwalk','Ladder'}

end

if exist("idx_StrideMod") & ~exist("idx_StrideMod_cat")
    idx_StrideMod_cat = idx_StrideMod{1};
    idx_StrideMod_lad = idx_StrideMod{2};
end

if paired_analysis == 0
    for behavior = n
        if behavior == 1
            valid_idx = find(No_SS_Cluster_ID_Table.Phaselock_metricP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk'))) < 0.05);
            concat_matrix = concat_matrix_cat;
            opto = opto_cat;
            transition = transition_cat;
            prefPhase = No_SS_Cluster_ID_Table.prefPhaseP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk')));
            if exist("idx_StrideMod")
                idx_StrideMod = idx_StrideMod_cat;
            end
        elseif behavior == 2
            valid_idx = find(No_SS_Cluster_ID_Table.Phaselock_metricP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder'))) < 0.05);
            concat_matrix = concat_matrix_ladder;
            opto = opto_ladder;
            transition = transition_lad;
            prefPhase = No_SS_Cluster_ID_Table.prefPhaseP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder')));
            if exist("idx_StrideMod")
                idx_StrideMod = idx_StrideMod_lad;
            end
        end

        % --- Groups ---
        if exist('idx_StrideMod', 'var') && ~isempty(idx_StrideMod)
            group1 = idx_StrideMod(:);
            group2 = setdiff(valid_idx(:), group1);
            group3 = setdiff((1:size(concat_matrix,1))', [group1; group2]);
        else
            group1 = [];
            group2 = valid_idx(:);
            group3 = setdiff((1:size(concat_matrix,1))', group2);
        end
        %transition = transition/2;

        [peakZ, peak_indices] = max(concat_matrix, [], 2);
        for i = 1:length(peak_indices)
            if peakZ(i) == 0
                peak_indices(i) = 0;
            end
        end

        prefPhase = prefPhase(valid_idx);

        peak_idx_1 = nan(length(prefPhase),1);
        peak_idx_2 = nan(length(prefPhase),1);

        T = size(concat_matrix,2);

        for i = 1:length(prefPhase)
            if isempty(prefPhase{i}) || all(isnan(prefPhase{i}))
                continue
            end
            phi1 = prefPhase{i}(1);
            if ~isnan(phi1)
                y1 = mod(phi1, 2*pi) / (2*pi);
                peak_idx_1(i) = y1 * T;
            end
            if numel(prefPhase{i}) > 1
                phi2 = prefPhase{i}(2);
                if ~isnan(phi2)
                    y2 = mod(phi2, 2*pi) / (2*pi);
                    peak_idx_2(i) = y2 * T;
                end
            end
        end

        % --- Sort each group independently, order: group3 / group2 / group1 ---
        [~, s3] = sort(peak_indices(group3), 'ascend');
        [~, s2] = sort(peak_indices(group2), 'ascend');
        
        if ~isempty(group1)
            [~, s1] = sort(peak_indices(group1), 'ascend');
            sorted_order = [group3(s3); group2(s2); group1(s1)];
        else
            sorted_order = [group3(s3); group2(s2)];
        end

        concat_matrix_ordered = concat_matrix(sorted_order, :);

        % --- Smooth with circular padding ---
        Sconcat_matrix_ordered = [];
        halfWin = floor(Zsmooth/2);
        Z_padded = [concat_matrix_ordered(:,end-halfWin+1:end), concat_matrix_ordered, concat_matrix_ordered(:,1:halfWin)];
        for i = 1:size(concat_matrix_ordered,1)
            Sconcat_matrix_ordered(i,:) = smooth(Z_padded(i,:), Zsmooth);
        end
        Sconcat_matrix_ordered = Sconcat_matrix_ordered(:, halfWin+1:end-halfWin);
        for i = 1:size(concat_matrix_ordered,1)
            row = Sconcat_matrix_ordered(i,:);
            Sconcat_matrix_ordered(i,:) = (row - min(row)) / (max(row) - min(row));
        end

        % --- Plot ---
        figure(fig1)
        subplot(1,length(n),behavior)
        imagesc(Sconcat_matrix_ordered)
        hold on

        grey_cmap = repmat(linspace(0.8, 0.2, 64)', 1, 3);   % dark to light greys
        colormap(gca, grey_cmap)

        if behavior == 1
            colorbar
            Col = [133,191,89]/255;
        else
            Col = [71,133,62]/255;
        end

        % --- Remap peak_idx_1 to new row positions ---
        inv_sorted = zeros(size(concat_matrix,1),1);
        inv_sorted(sorted_order) = 1:length(sorted_order);

        valid_rows_in_sorted = inv_sorted(valid_idx);
        has_phase = ~isnan(peak_idx_1);
        scatter(peak_idx_1(has_phase), valid_rows_in_sorted(has_phase), ...
                'MarkerFaceColor', Col, 'MarkerEdgeColor', 'k')

        scatter(peak_indices(sorted_order), 1:length(sorted_order), ...
        'MarkerFaceColor', 'r', 'MarkerEdgeColor', 'k')

        % --- Group divider lines ---
        yl1 = yline(length(group3) + 0.5, 'w--', 'LineWidth', 1.5);
        if ~isempty(group1)
            yl2 = yline(length(group3) + length(group2) + 0.5, 'w--', 'LineWidth', 1.5);
        end

        xline(transition, 'r', 'LineWidth', 2)
        if length(n) == 2
            title(behav{behavior})
        else
            title(behav2{behavior})
        end

    end


    % --- Collect group sizes per behavior ---
    group_sizes = nan(length(n), 5); % cols = [total, valid, stridemod, total_CSN, valid_CSN]
    
    for behavior = n
        if behavior == 1
            total = size(concat_matrix_cat, 1);
            valid = find(No_SS_Cluster_ID_Table.Phaselock_metricP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk'))) < 0.05);
            opto_this = opto_cat;
            if exist('idx_StrideMod_cat', 'var') && ~isempty(idx_StrideMod_cat)
                sm = true; sm_idx = idx_StrideMod_cat;
            else
                sm = false; sm_idx = [];
            end
        elseif behavior == 2
            total = size(concat_matrix_ladder, 1);
            valid = find(No_SS_Cluster_ID_Table.Phaselock_metricP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder'))) < 0.05);
            opto_this = opto_ladder;
            if exist('idx_StrideMod_lad', 'var') && ~isempty(idx_StrideMod_lad)
                sm = true; sm_idx = idx_StrideMod_lad;
            else
                sm = false; sm_idx = [];
            end
        end
    
        group_sizes(behavior, 1) = total;
        group_sizes(behavior, 2) = length(valid);
        if sm
            group_sizes(behavior, 3) = length(sm_idx);
        end
    
        % --- CSN (opto-tagged) counts ---
        csn_idx = find(opto_this);                         % rows that are CSN
        group_sizes(behavior, 4) = numel(csn_idx);          % total CSN
        group_sizes(behavior, 5) = numel(intersect(valid, csn_idx)); % phase-locked CSN
    end
    
    % --- Plot ---
    figure(fig2)
    
    % Panel 1: % phase-locked (valid_idx / total)
    subplot(1, 2, 1)
    pct_valid = 100 * group_sizes(behaviors_used, 2) ./ group_sizes(behaviors_used, 1);
    bar_colors = {[133,191,89]/255, [71,133,62]/255};
    b1 = bar(pct_valid, 'FaceColor', 'flat');
    for k = 1:length(behaviors_used)
        b1.CData(k,:) = bar_colors{k};
    end
    set(gca, 'XTickLabel', labels, 'XTick', 1:length(behaviors_used))
    ylabel('Phase-locked neurons (%)')
    title('% Phase-locked / total')
    box off
    
    % Chi-square test for phase-locked proportions
    p_valid = chisquare(group_sizes(behaviors_used(1), 2), group_sizes(behaviors_used(1), 1), ...
                        group_sizes(behaviors_used(2), 2), group_sizes(behaviors_used(2), 1));
    % Annotate
    ax1 = gca;
    yl = ylim(ax1);
    y_line = max(pct_valid) * 1.1;
    ylim(ax1, [yl(1), y_line * 1.15]);
    %line(ax1, [1 2], [y_line y_line], 'Color', 'k', 'LineWidth', 1.5);
    if p_valid < 0.001;      stars = '***';
    elseif p_valid < 0.01;   stars = '**';
    elseif p_valid < 0.05;   stars = '*';
    else;                    stars = 'ns';
    end
    text(ax1, 1.5, y_line + 0.03*diff(ylim(ax1)), stars, ...
        'HorizontalAlignment', 'center', 'FontSize', 10, 'FontWeight', 'bold');
    
    % Panel 2: % phase-locked amongst CSN
    subplot(1, 2, 2)
    pct_valid_CSN = 100 * group_sizes(behaviors_used, 5) ./ group_sizes(behaviors_used, 4);
    b2 = bar(pct_valid_CSN, 'FaceColor', 'flat');
    for k = 1:length(behaviors_used)
        b2.CData(k,:) = bar_colors{k};
    end
    set(gca, 'XTickLabel', labels, 'XTick', 1:length(behaviors_used))
    ylabel('Phase-locked CSN (%)')
    title('% Phase-locked / CSN')
    box off
    
    p_valid_CSN = chisquare(group_sizes(behaviors_used(1), 5), group_sizes(behaviors_used(1), 4), ...
                             group_sizes(behaviors_used(2), 5), group_sizes(behaviors_used(2), 4));
    ax2 = gca;
    yl2 = ylim(ax2);
    y_line2 = max(pct_valid_CSN) * 1.1;
    ylim(ax2, [yl2(1), y_line2 * 1.15]);
    %line(ax2, [1 2], [y_line2 y_line2], 'Color', 'k', 'LineWidth', 1.5);
    if p_valid_CSN < 0.001;      stars2 = '***';
    elseif p_valid_CSN < 0.01;   stars2 = '**';
    elseif p_valid_CSN < 0.05;   stars2 = '*';
    else;                        stars2 = 'ns';
    end
    text(ax2, 1.5, y_line2 + 0.03*diff(ylim(ax2)), stars2, ...
        'HorizontalAlignment', 'center', 'FontSize', 10, 'FontWeight', 'bold');
end
        
  


Smatrix_ordered_cat=[];
Smatrix_ordered_lad=[];
if paired_analysis == 1
    figure

    hold on
    is_cat = find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk'));
    is_lad = find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder'));

    is_paired_cat = paired_cat_L == 1;
    is_paired_lad = paired_lad == 1;

    Phaselock_metricP_cat = No_SS_Cluster_ID_Table.Phaselock_metricP(is_cat(is_paired_cat));
    Phaselock_metricP_lad = No_SS_Cluster_ID_Table.Phaselock_metricP(is_lad(is_paired_lad));
    rec_cat = No_SS_Cluster_ID_Table.Recording(find(No_SS_Cluster_ID_Table.Phaselock_metricP(is_cat(is_paired_cat))<0.05));
    rec_lad = No_SS_Cluster_ID_Table.Recording(find(No_SS_Cluster_ID_Table.Phaselock_metricP(is_lad(is_paired_lad))<0.05));
    cluID_cat = No_SS_Cluster_ID_Table.Cluster_ID(find(No_SS_Cluster_ID_Table.Phaselock_metricP(is_cat(is_paired_cat))<0.05));
    cluID_lad = No_SS_Cluster_ID_Table.Cluster_ID(find(No_SS_Cluster_ID_Table.Phaselock_metricP(is_lad(is_paired_lad))<0.05));

    matrix_cat_PL = concat_matrix_cat(find(Phaselock_metricP_cat<0.05 & Phaselock_metricP_lad<0.05),:);%concat_matrix_ladder;
    matrix_lad_PL = concat_matrix_ladder(find(Phaselock_metricP_cat<0.05 & Phaselock_metricP_lad<0.05),:);

    matrix_cat = concat_matrix_cat(find(Phaselock_metricP_cat>=0.05 | Phaselock_metricP_lad>=0.05),:);
    matrix_lad = concat_matrix_ladder(find(Phaselock_metricP_cat>=0.05 | Phaselock_metricP_lad>=0.05),:);


    matrix_full = [concat_matrix_cat, concat_matrix_ladder];
    X = size(concat_matrix_cat,2);


    % All non PLOCKED paired neurons

    [peakZ, peak_indices] = max(matrix_cat, [], 2);
    for i = 1:length(peak_indices)
        if isnan(peakZ(i))
            peak_indices(i)=0;
            disp('problemo')
        end
    end

    [~, sorted_order] = sort(peak_indices,'ascend'); % Sort neurons by peak timing
    matrix_ordered_cat = matrix_cat(sorted_order, :); % Reorder activity matrix
    matrix_ordered_lad = matrix_lad(sorted_order, :);

    %smooth no border effect
    Smatrix_ordered=[];
    halfWin = floor(Zsmooth/2);
    Z_padded_cat = [matrix_ordered_cat(:,end-halfWin+1:end), matrix_ordered_cat, matrix_ordered_cat(:,1:halfWin)];
    Z_padded_lad = [matrix_ordered_lad(:,end-halfWin+1:end), matrix_ordered_lad, matrix_ordered_lad(:,1:halfWin)];
    for iii = 1:size(matrix_ordered_cat,1)
        Smatrix_ordered_cat(iii,:) = smooth(Z_padded_cat(iii,:),Zsmooth);
        Smatrix_ordered_lad(iii,:) = smooth(Z_padded_lad(iii,:),Zsmooth);
    end
    Smatrix_ordered_cat2 = Smatrix_ordered_cat(:,halfWin+1:end-halfWin);
    Smatrix_ordered_lad2 = Smatrix_ordered_lad(:,halfWin+1:end-halfWin);

    for i = 1:size(Smatrix_ordered_cat2,1)
        row = Smatrix_ordered_cat2(i,:);
        Smatrix_ordered_cat2(i,:) = (row - min(row)) / (max(row) - min(row));
        row = Smatrix_ordered_lad2(i,:);
        Smatrix_ordered_lad2(i,:) = (row - min(row)) / (max(row) - min(row));
    end
    

    subplot(1,2,1)
    imagesc(Smatrix_ordered_cat2)
    title(behav{1})
    xline(transition_cat,'r','LineWidth',2)
    subplot(1,2,2)
    imagesc(Smatrix_ordered_lad2)
    xline(transition_lad,'r','LineWidth',2)
    title(behav{2})
    

     % Phase shift Ladder - Catwalk, using prefPhaseP (paired neurons, same selection as matrix_cat/matrix_lad)
    prefPhase_cat = No_SS_Cluster_ID_Table.prefPhaseP(is_cat(is_paired_cat));
    prefPhase_lad = No_SS_Cluster_ID_Table.prefPhaseP(is_lad(is_paired_lad));

    sel = find(~isnan(Phaselock_metricP_cat) & ~isnan(Phaselock_metricP_lad) & (Phaselock_metricP_cat>=0.05 | Phaselock_metricP_lad>=0.05));

    sig_phase_cat = prefPhase_cat(sel);
    sig_phase_lad = prefPhase_lad(sel);

    % strip NaN, take first valid phase per neuron
    sig_phase_cat = cellfun(@(x) x(~isnan(x)), sig_phase_cat, 'UniformOutput', false);
    sig_phase_cat = cellfun(@(x) x(1), sig_phase_cat);

    sig_phase_lad = cellfun(@(x) x(~isnan(x)), sig_phase_lad, 'UniformOutput', false);
    sig_phase_lad = cellfun(@(x) x(1), sig_phase_lad);

    % circular phase shift, wrapped to [-pi, pi]
    phase_shift = angle(exp(1i*(sig_phase_lad - sig_phase_cat)));

    figure;
    ax = polaraxes;
    polarhistogram(ax, phase_shift, 25, 'FaceColor',[71,133,62]/255, 'FaceAlpha',0.7);
    ax.ThetaZeroLocation = 'right';
    ax.ThetaDir = 'counterclockwise';
    title('Phase shift: Ladder vs Catwalk (All paired neurons)');

    threshold = deg2rad(60);

    is_large_shift = abs(phase_shift) > threshold;
    percent_large = 100 * mean(is_large_shift);
    fprintf('Non phase locked : %.1f%% of neurons have a phase shift > %.0f°\n', percent_large,rad2deg(threshold));

    Smatrix_ordered_cat=[];
    Smatrix_ordered_lad=[];

    figure
    % Phase locked neurons :
    [peakZ, peak_indices] = max(matrix_cat_PL, [], 2);
    for i = 1:length(peak_indices)
        if isnan(peakZ(i))
            peak_indices(i)=0;
            disp('problemo')
        end
    end

    [~, sorted_order] = sort(peak_indices,'ascend'); % Sort neurons by peak timing
    matrix_ordered_cat = matrix_cat_PL(sorted_order, :); % Reorder activity matrix
    matrix_ordered_lad = matrix_lad_PL(sorted_order, :);

    %smooth no border effect
    Smatrix_ordered=[];
    halfWin = floor(Zsmooth/2);
    Z_padded_cat = [matrix_ordered_cat(:,end-halfWin+1:end), matrix_ordered_cat, matrix_ordered_cat(:,1:halfWin)];
    Z_padded_lad = [matrix_ordered_lad(:,end-halfWin+1:end), matrix_ordered_lad, matrix_ordered_lad(:,1:halfWin)];
    for iii = 1:size(matrix_ordered_cat,1)
        Smatrix_ordered_cat(iii,:) = smooth(Z_padded_cat(iii,:),Zsmooth);
        Smatrix_ordered_lad(iii,:) = smooth(Z_padded_lad(iii,:),Zsmooth);
    end
    Smatrix_ordered_cat2 = Smatrix_ordered_cat(:,halfWin+1:end-halfWin);
    Smatrix_ordered_lad2 = Smatrix_ordered_lad(:,halfWin+1:end-halfWin);

    for i = 1:size(Smatrix_ordered_cat2,1)
        row = Smatrix_ordered_cat2(i,:);
        Smatrix_ordered_cat2(i,:) = (row - min(row)) / (max(row) - min(row));
        row = Smatrix_ordered_lad2(i,:);
        Smatrix_ordered_lad2(i,:) = (row - min(row)) / (max(row) - min(row));
    end
    

    subplot(1,2,1)
    imagesc(Smatrix_ordered_cat2)
    title(behav{1})
    xline(transition_cat,'r','LineWidth',2)
    subplot(1,2,2)
    imagesc(Smatrix_ordered_lad2)
    xline(transition_lad,'r','LineWidth',2)
    title(behav{2})
    

     % Phase shift Ladder - Catwalk, using prefPhaseP (paired neurons, same selection as matrix_cat/matrix_lad)
    prefPhase_cat = No_SS_Cluster_ID_Table.prefPhaseP(is_cat(is_paired_cat));
    prefPhase_lad = No_SS_Cluster_ID_Table.prefPhaseP(is_lad(is_paired_lad));

    sel = find(Phaselock_metricP_cat<0.05 & Phaselock_metricP_lad<0.05);

    sig_phase_cat = prefPhase_cat(sel);
    sig_phase_lad = prefPhase_lad(sel);

    % strip NaN, take first valid phase per neuron
    sig_phase_cat = cellfun(@(x) x(~isnan(x)), sig_phase_cat, 'UniformOutput', false);
    sig_phase_cat = cellfun(@(x) x(1), sig_phase_cat);

    sig_phase_lad = cellfun(@(x) x(~isnan(x)), sig_phase_lad, 'UniformOutput', false);
    sig_phase_lad = cellfun(@(x) x(1), sig_phase_lad);

    % circular phase shift, wrapped to [-pi, pi]
    phase_shift = angle(exp(1i*(sig_phase_lad - sig_phase_cat)));

    figure;
    ax = polaraxes;
    polarhistogram(ax, phase_shift, 10, 'FaceColor',[71,133,62]/255, 'FaceAlpha',0.7);
    ax.ThetaZeroLocation = 'right';
    ax.ThetaDir = 'counterclockwise';
    title('Phase shift: Ladder vs Catwalk (phase locked paired neurons)');

    is_large_shift = abs(phase_shift) > threshold;
    percent_large = 100 * mean(is_large_shift);
    fprintf('Phase locked : %.1f%% of neurons have a phase shift > %.0f°\n', percent_large,rad2deg(threshold));

end




%% polar plot

for behavior = 1:2
    if behavior == 1

        prefPhase = No_SS_Cluster_ID_Table.prefPhaseP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk')));
        phaseLock = No_SS_Cluster_ID_Table.Phaselock_metric(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk')));
        depth = cell2mat(No_SS_Cluster_ID_Table.Coordinates(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk'))));
        depth = depth(:,1);
        valid_idx = find(No_SS_Cluster_ID_Table.Phaselock_metricP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk')))<0.05);
        % transition_* comes from max(resample(...,1,2)): index in the 2x
        % upsampled axis, hence /2 to get back to step-bins (same correction
        % as in the raster plots above)
        x = (transition_cat/2)/size(Maps_all_rec_catwalk_iter{1}{1},2);
        St_radians = x * 2 * pi;
    else
        prefPhase = No_SS_Cluster_ID_Table.prefPhaseP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder')));
        phaseLock = No_SS_Cluster_ID_Table.Phaselock_metric(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder')));
        depth = cell2mat(No_SS_Cluster_ID_Table.Coordinates(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder'))));
        depth = depth(:,1);
        valid_idx = find(No_SS_Cluster_ID_Table.Phaselock_metricP(find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder')))<0.05);
        x = (transition_lad/2)/size(Maps_all_rec_ladder_iter{1}{1},2);
        St_radians = x * 2 * pi;
       

    end

    
    sig_phases = prefPhase(valid_idx);
    sig_phases = cellfun(@(x) x(~isnan(x)), sig_phases, 'UniformOutput', false);
    sig_phases = cellfun(@(x) x(1), sig_phases);
    sig_R = phaseLock(valid_idx);
    sig_depth = depth(valid_idx);  % your depth data

    % keep phases per task for the circular comparison below
    if behavior == 1
        sig_phases_cat = sig_phases;
    else
        sig_phases_lad = sig_phases;
    end
    
    % Create polar scatter plot
    figure;
    ax = polaraxes;
    hold on;
    
    % Plot neurons
    polarscatter(ax, sig_phases, sig_R, 100, sig_depth, 'filled');
    
    % Plot radial line
    polarplot(ax, [St_radians, St_radians], [0, x], '-', 'LineWidth', 2, 'Color', 'b');
    
    % Customize
    colormap('jet');
    c = colorbar;
    c.Label.String = 'Depth (μm)';
    
    ax.ThetaZeroLocation = 'right';
    ax.ThetaDir = 'counterclockwise';
    rlim([0 1]);
    
    title('Preferred Phases of Activity');

end

%% Circular comparison of preferred phase distributions: Catwalk vs Ladder
% H0: preferred phases in both tasks are drawn from the same circular
% distribution. Mardia-Watson-Wheeler common-median test (non parametric,
% no unimodality assumption, adapted to possibly bimodal prefPhaseP).

[p_mww, med, P_mww] = circ_cmtest(sig_phases_cat, sig_phases_lad);

mu_cat = circ_mean(sig_phases_cat);  R_cat = circ_r(sig_phases_cat);
mu_lad = circ_mean(sig_phases_lad);  R_lad = circ_r(sig_phases_lad);

fprintf('\n--- Preferred phase comparison: Catwalk vs Ladder ---\n');
fprintf('Mardia-Watson-Wheeler: P = %.3f, p = %.4f (n_cat = %d, n_lad = %d)\n', ...
    P_mww, p_mww, numel(sig_phases_cat), numel(sig_phases_lad));
fprintf('Catwalk: mean phase = %.1f deg, R = %.2f | Ladder: mean phase = %.1f deg, R = %.2f\n', ...
    rad2deg(mod(mu_cat,2*pi)), R_cat, rad2deg(mod(mu_lad,2*pi)), R_lad);
if p_mww >= 0.05
    fprintf('-> H0 not rejected: no significant difference in phase distribution between tasks.\n');
else
    fprintf('-> H0 rejected: phase distributions differ between tasks.\n');
end


%%
edges = 0:1:size(concat_matrix_cat,2);
distrib_max_catwalk = histcounts(peak_indices_cat(find(peak_indices_cat>0)), edges, 'Normalization', 'probability');
edges2 = 0:1:size(concat_matrix_ladder,2);
distrib_max_ladder = histcounts(peak_indices_lad(find(peak_indices_lad>0)), edges2, 'Normalization', 'probability');
edges3 = 0:1:size(concat_matrix_obstacle,2);
distrib_max_obstacle = histcounts(peak_indices_obs(find(peak_indices_obs>0)), edges3, 'Normalization', 'probability');

C = linspecer(3);

for i = 1:3
    
    if i == 1
        hist_sel = distrib_max_catwalk;
        trans = transition_cat;
    elseif i == 2
        hist_sel = distrib_max_ladder;
        trans = transition_lad;
    elseif i == 3
        hist_sel = distrib_max_obstacle;
        trans = transition_obs;
    end

    figure;
    pax = polaraxes; % create polar axes explicitly
    hold(pax, 'on'); % hold on for polar axes
    windowSize = 10;
    halfWin = floor(windowSize/2);
    
    
    % Wrap data for circular smoothing
    hist_padded = [hist_sel(end-halfWin+1:end), hist_sel, hist_sel(1:halfWin)];
    % Smooth the padded version
    hist_smooth = smooth(hist_padded, windowSize)';
    % Remove padding
    hist_sel = hist_smooth(halfWin+1:end-halfWin);
    

    % Number of data points
    n = length(hist_sel);
    theta = linspace(0, 2*pi, n+1); 
    theta(end) = []; % remove extra point
    theta = mod(theta - theta(length(hist_sel)), 2*pi);

    % Plot the firing rate curve
    polarplot(pax, [theta theta(1)], [hist_sel hist_sel(1)], '-o', 'Color', C(i,:));

    % === Add rays after plotting both datasets ===
    rmax = max([hist_sel]); % maximum radius — could be from both datasets
    
    % Ray at angle 0
    polarplot(pax, [0 0], [0 rmax], 'k--', 'LineWidth', 1.2); 
    
    % Ray between bin 5 and 6
    mid_angle = theta(round(trans));
    polarplot(pax, [mid_angle mid_angle], [0 rmax], 'r--', 'LineWidth', 1.2); 
    
    XX = sprintf('Circular Plot of distribution of peaks: %s', behav{i});
    title(XX);

end






%% --- Collect all baseline FR values across all 3 conditions ---

idxCatPL  = find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Catwalk') & No_SS_Cluster_ID_Table.Phaselock_metricP < 0.05);
idxLadPL   = find(strcmp(No_SS_Cluster_ID_Table.Behavior, 'Ladder') & No_SS_Cluster_ID_Table.Phaselock_metricP < 0.05);

all_vals = [];

subset1 = No_SS_Cluster_ID_Table.peri_peak_BL(idxCatPL);
%subset1 = subset1(~isoutlier(subset1,'quartiles'));
all_vals = [all_vals; subset1];

subset2 = No_SS_Cluster_ID_Table.peri_peak_BL(idxLadPL);
%subset2 = subset2(~isoutlier(subset2,'quartiles'));
all_vals = [all_vals; subset2];


% Compute global edges (20 bins)
edges = min(all_vals):0.01:max(all_vals);


% fig1=figure;
% 
% fig2=figure;

colors = linspecer(2);

subplot(1,3,1)
for con = 1:2
    if con == 1
        M = subset1;
    elseif con == 2
        M = subset2;
    end

    
    frequencies_BL = M;

    % figure(fig1)
    hold on
    histogram(frequencies_BL, edges, ...
              'Normalization', 'probability', ...
              'FaceAlpha', 0.4, ...
              'EdgeColor', 'k', ...
              'FaceColor', colors(con,:));
    %set(gca, 'YScale', 'log')
    ylim([0 0.5]) 

    [f, x] = ecdf(frequencies_BL);

    % % figure(fig2)
    % hold on
    % plot(x, f, 'LineWidth', 2, 'Color', colors(con,:));
end

xlabel('Baseline firing rate (AU)')
ylabel('Probability')
legend({'Catwalk PL','Ladder PL'})


all_vals = [];

subset1 = No_SS_Cluster_ID_Table.peak_period(idxCatPL);
%subset1 = subset1(~isoutlier(subset1,'quartiles'));
all_vals = [all_vals; subset1];

subset2 = No_SS_Cluster_ID_Table.peak_period(idxLadPL);
%subset2 = subset2(~isoutlier(subset2,'quartiles'));
all_vals = [all_vals; subset2];


% Compute global edges (20 bins)
edges = min(all_vals):0.01:max(all_vals);


colors = linspecer(2);

subplot(1,3,2)
for con = 1:2
    if con == 1
        M = subset1;
    elseif con == 2
        M = subset2;
    end

    
    frequencies = M;

    % figure(fig1)
    hold on
    histogram(frequencies, edges, ...
              'Normalization', 'probability', ...
              'FaceAlpha', 0.4, ...
              'EdgeColor', 'k', ...
              'FaceColor', colors(con,:));
    %set(gca, 'YScale', 'log')
    ylim([0 0.5]) 

    [f, x] = ecdf(frequencies);

    % % figure(fig2)
    % hold on
    % plot(x, f, 'LineWidth', 2, 'Color', colors(con,:));
end

xlabel('Peak firing rate (AU)')
ylabel('Probability')
legend({'Catwalk PL','Ladder PL'})
sgtitle('FR distributions across conditions')

all_vals = [];

subset1 = No_SS_Cluster_ID_Table.peak_duration_perc(idxCatPL);
%subset1 = subset1(~isoutlier(subset1,'quartiles'));
all_vals = [all_vals; subset1];

subset2 = No_SS_Cluster_ID_Table.peak_duration_perc(idxLadPL);
%subset2 = subset2(~isoutlier(subset2,'quartiles'));
all_vals = [all_vals; subset2];


% Compute global edges (20 bins)
edges = min(all_vals):0.05:max(all_vals);


colors = linspecer(2);

subplot(1,3,3)
for con = 1:2
    if con == 1
        M = subset1;
    elseif con == 2
        M = subset2;
    end

    
    frequencies = M;

    % figure(fig1)
    hold on
    histogram(frequencies, edges, ...
              'Normalization', 'probability', ...
              'FaceAlpha', 0.4, ...
              'EdgeColor', 'k', ...
              'FaceColor', colors(con,:));
    %set(gca, 'YScale', 'log')
    ylim([0 0.5]) 

    [f, x] = ecdf(frequencies);

    % % figure(fig2)
    % hold on
    % plot(x, f, 'LineWidth', 2, 'Color', colors(con,:));
end

xlabel('Peak durations (AU)')
ylabel('Probability')
legend({'Catwalk PL','Ladder PL'})
sgtitle('Peak & BL across conditions')

figure
hold on
scatter(ones(length(subset1),1),subset1,'MarkerEdgeColor','b','MarkerFaceColor','b','Jitter','on')
scatter(2*ones(length(subset2),1),subset2,'MarkerEdgeColor','r','MarkerFaceColor','r','Jitter','on')
xlim([0,3])
xticks([1,2])
xticklabels({'Catwalk','Ladder'})
title('Peak duration')


 % Histogram delays of event lock

Selection = {'Non CSn','CSn','All'};

% Initialize arrays
numelSwing  = zeros(2,3);
numelStance = zeros(2,3);
numelTL     = zeros(2,3);
numelTot    = zeros(2,3);

eventTypes = {'R swing','R stance','L swing','L stance'};

for tag = 1:3

    spikeValid = No_SS_Cluster_ID_Table.numSPK_allsteps > 20;

    if tag == 1
        valid = No_SS_Cluster_ID_Table.optotagging == 0 & spikeValid;
    elseif tag == 2
        valid = No_SS_Cluster_ID_Table.optotagging == 1 & spikeValid;
    else
        valid = spikeValid;
    end

    figure
    tiledlayout(2,2)

    for con = 1:2

        if con == 1
            behaviorName = 'Catwalk';
        else
            behaviorName = 'Ladder';
        end

        % Event-locked neurons
        lines = find(strcmp(No_SS_Cluster_ID_Table.Behavior,behaviorName) & ...
                     valid & ...
                     cellfun(@(x) any(logical(x)), ...
                         No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior));

        % Total neurons in the same population used for this subplot.
        tot = find(strcmp(No_SS_Cluster_ID_Table.Behavior,behaviorName) & valid);

        % Extract variables
        eventLock_bin_all = No_SS_Cluster_ID_Table.TL_time_psth(lines);
        psth_score_all    = No_SS_Cluster_ID_Table.PSTH_onset_score_by_behavior(lines);
        psth_threshold_all = No_SS_Cluster_ID_Table.PSTH_onset_threshold_by_behavior(lines);
        psth_sig_all      = No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior(lines);

        eventLock_bin = [];
        lock_type = {};

        % Determine event type from max z-score difference
        for i = 1:length(lines)

            sigVec = logical(psth_sig_all{i});
            scoreVec = psth_score_all{i};
            thresholdVec = psth_threshold_all{i};
            timeVec = eventLock_bin_all{i}; % 1x4 vector
            
            % PSTH score minus threshold, restricted to significant events.
            dz = abs(scoreVec) - abs(thresholdVec);
            
            % Ignore non-significant events
            dz(sigVec==0) = -Inf;
            
            % Find strongest significant event
            [maxVal, idxMax] = max(dz);
            
            % Keep only if at least one event is significant
            if maxVal > -Inf
            
                eventLock_bin(end+1,1) = timeVec(idxMax);
                lock_type{end+1,1} = eventTypes{idxMax};
            
            end
        end

        BinWidth = 0.05;

        % Stance (R+L)
        idx_stance = strcmp(lock_type,'R stance') | ...
                     strcmp(lock_type,'L stance');

        stance_times = eventLock_bin(idx_stance);

        nexttile
        hold on

        histogram(stance_times/1000,...
            'FaceColor','b',...
            'BinWidth',BinWidth)

        xlabel('Event lock time (s)')
        ylabel('Count')
        title(sprintf('%s stance (n=%d)', behaviorName, numel(stance_times)))
        xline(0)
        xlim([-0.4 0.4])
        ylim([0 8])

        hold off

        % Swing (R+L)
        idx_swing = strcmp(lock_type,'R swing') | ...
                    strcmp(lock_type,'L swing');

        swing_times = eventLock_bin(idx_swing);

        nexttile
        hold on

        histogram(swing_times/1000,...
            'FaceColor','b',...
            'BinWidth',BinWidth)

        xlabel('Event lock time (s)')
        ylabel('Count')
        title(sprintf('%s swing (n=%d)', behaviorName, numel(swing_times)))
        xline(0)
        xlim([-0.4 0.4])
        ylim([0 8])

        hold off

        % Counts
        numelSwing(con,tag)  = numel(swing_times);
        numelStance(con,tag) = numel(stance_times);
        numelTL(con,tag)     = numel(swing_times) + numel(stance_times);
        numelTot(con,tag)    = numel(tot);

    end

    sgtitle(Selection{tag})

end

%  prop catwalk
pswing_cat = chisquare(numelSwing(1,1), numelTot(1,1),numelSwing(1,2),numelTot(1,2))
pstance_cat = chisquare(numelStance(1,1), numelTot(1,1),numelStance(1,2),numelTot(1,2))
pSwSt_cat = chisquare(numelTL(1,1), numelTot(1,1),numelTL(1,2),numelTot(1,2))

%  prop Ladder
pswing_lad = chisquare(numelSwing(2,1), numelTot(2,1),numelSwing(2,2),numelTot(2,2))
pstance_lad = chisquare(numelStance(2,1), numelTot(2,1),numelStance(2,2),numelTot(2,2))
pSwSt_lad = chisquare(numelTL(2,1), numelTot(2,1),numelTL(2,2),numelTot(2,2))

%  prop Ladder vs Catwalk
ii = 1;
pswing = chisquare(numelSwing(1,ii), numelTot(1,ii),numelSwing(2,ii),numelTot(2,ii))
pstance = chisquare(numelStance(1,ii), numelTot(1,ii),numelStance(2,ii),numelTot(2,ii))
pSwSt = chisquare(numelTL(1,ii), numelTot(1,ii),numelTL(2,ii),numelTot(2,ii))

%% NEW: Stacked proportion plot
fig1 = figure('Position', [100 100 900 400]);
%fig2 = figure;
for tag = 1:3
    figure(fig1)
    subplot(1,3,tag)

    
    % Calculate proportions
    swing_prop = numelSwing(:,tag) ./ numelTot(:,tag) * 100;
    stance_prop = numelStance(:,tag) ./ numelTot(:,tag) * 100;
    rest_prop = (numelTot(:,tag) - numelTL(:,tag)) ./ numelTot(:,tag) * 100;
    countData = [numelSwing(:,tag), numelStance(:,tag), ...
        numelTot(:,tag) - numelTL(:,tag)]';
    
    % Create stacked bar plot
    data = [swing_prop, stance_prop, rest_prop]';
    h = bar(1:2, data', 'stacked', 'BarWidth', 0.6);
    
    % Set colors
    h(1).FaceColor = [0.2 0.6 0.8];  % Blue for swing
    h(2).FaceColor = [0.8 0.4 0.2];  % Orange for stance
    h(3).FaceColor = [0.7 0.7 0.7];  % Gray for rest
    
    % Formatting
    set(gca, 'XTickLabel', {'Catwalk', 'Ladder'});
    ylabel('Proportion (%)');
    ylim([0 100]);
    title(sprintf('%s (N Catwalk=%d, Ladder=%d)', Selection{tag}, ...
        numelTot(1,tag), numelTot(2,tag)), ...
        'FontSize', 14, 'FontWeight', 'bold');
    legend({'Swing', 'Stance', 'Rest'}, 'Location', 'best');
    grid on;
    set(gca, 'FontSize', 11);
    
    % Add percentage labels on bars
    for i = 1:2  % Catwalk and Ladder
        y_pos = 0;
        for j = 1:3  % Swing, Stance, Rest
            if data(j,i) > 5  % Only show label if segment is large enough
                text(i, y_pos + data(j,i)/2, sprintf('n=%d (%.1f%%)', ...
                    countData(j,i), data(j,i)), ...
                    'HorizontalAlignment', 'center', 'FontSize', 9, 'FontWeight', 'bold');
            end
            y_pos = y_pos + data(j,i);
        end
    end
    
end

sgtitle('Proportion of Event-Locked Neurons: Swing/Stance/Rest', 'FontSize', 16, 'FontWeight', 'bold');

%% Chi-square comparison: Non CSn vs CSn for swing+stance proportion
fprintf('\n=== Comparing swing+stance proportion: Non CSn vs CSn ===\n');
fprintf('Catwalk: Non CSn = %d/%d (%.1f%%), CSn = %d/%d (%.1f%%)\n', ...
    numelTL(1,1), numelTot(1,1), numelTL(1,1)/numelTot(1,1)*100, ...
    numelTL(1,2), numelTot(1,2), numelTL(1,2)/numelTot(1,2)*100);
p_cat_nonCSn_vs_CSn = chisquare(numelTL(1,1), numelTot(1,1), numelTL(1,2), numelTot(1,2))

fprintf('Ladder: Non CSn = %d/%d (%.1f%%), CSn = %d/%d (%.1f%%)\n', ...
    numelTL(2,1), numelTot(2,1), numelTL(2,1)/numelTot(2,1)*100, ...
    numelTL(2,2), numelTot(2,2), numelTL(2,2)/numelTot(2,2)*100);
p_lad_nonCSn_vs_CSn = chisquare(numelTL(2,1), numelTot(2,1), numelTL(2,2), numelTot(2,2))


%% Chi-square comparison: Non CSn vs CSn for swing and stance separately
fprintf('\n=== Comparing swing and stance proportions: Non CSn vs CSn ===\n');

fprintf('\nCATWALK:\n');
fprintf('  Swing: Non CSn = %d/%d (%.1f%%), CSn = %d/%d (%.1f%%)\n', ...
    numelSwing(1,1), numelTot(1,1), numelSwing(1,1)/numelTot(1,1)*100, ...
    numelSwing(1,2), numelTot(1,2), numelSwing(1,2)/numelTot(1,2)*100);
p_cat_swing_nonCSn_vs_CSn = chisquare(numelSwing(1,1), numelTot(1,1), numelSwing(1,2), numelTot(1,2))

fprintf('  Stance: Non CSn = %d/%d (%.1f%%), CSn = %d/%d (%.1f%%)\n', ...
    numelStance(1,1), numelTot(1,1), numelStance(1,1)/numelTot(1,1)*100, ...
    numelStance(1,2), numelTot(1,2), numelStance(1,2)/numelTot(1,2)*100);
p_cat_stance_nonCSn_vs_CSn = chisquare(numelStance(1,1), numelTot(1,1), numelStance(1,2), numelTot(1,2))

fprintf('\nLADDER:\n');
fprintf('  Swing: Non CSn = %d/%d (%.1f%%), CSn = %d/%d (%.1f%%)\n', ...
    numelSwing(2,1), numelTot(2,1), numelSwing(2,1)/numelTot(2,1)*100, ...
    numelSwing(2,2), numelTot(2,2), numelSwing(2,2)/numelTot(2,2)*100);
p_lad_swing_nonCSn_vs_CSn = chisquare(numelSwing(2,1), numelTot(2,1), numelSwing(2,2), numelTot(2,2))

fprintf('  Stance: Non CSn = %d/%d (%.1f%%), CSn = %d/%d (%.1f%%)\n', ...
    numelStance(2,1), numelTot(2,1), numelStance(2,1)/numelTot(2,1)*100, ...
    numelStance(2,2), numelTot(2,2), numelStance(2,2)/numelTot(2,2)*100);
p_lad_stance_nonCSn_vs_CSn = chisquare(numelStance(2,1), numelTot(2,1), numelStance(2,2), numelTot(2,2))

%% Paired neurons
recordingLoco  = [1,8,16,18,19,21,23];
recordingLadder= [0,10,16,18,20,21,23];

paired_rec = find(ismember(recordingLoco, recordingLadder));
valid = No_SS_Cluster_ID_Table.Recording == recordingLoco(paired_rec(1)) | ...
        No_SS_Cluster_ID_Table.Recording == recordingLoco(paired_rec(2)) | ...
        No_SS_Cluster_ID_Table.Recording == recordingLoco(paired_rec(3)) | ...
        No_SS_Cluster_ID_Table.Recording == recordingLoco(paired_rec(4));

% Paired T-lock timing (R only, swing/stance, opto split)

lockTypes  = {'R stance','R swing'};
optoLabels = {'Opto OFF','Opto ON'};
eventTypes = {'R swing','R stance','L swing','L stance'};

% Helper: extract dominant event type per neuron using z-score logic
get_lock_type = @(lines) get_psth_lock_types( ...
    No_SS_Cluster_ID_Table, lines, eventTypes);

for tag = 1:2
    if tag == 1
        opto_valid = No_SS_Cluster_ID_Table.optotagging == 0;
    else
        opto_valid = No_SS_Cluster_ID_Table.optotagging == 1;
    end

    figure('Name', optoLabels{tag});
    tiledlayout(1,2,'TileSpacing','compact');

    for lt = 1:2
        lock_name = lockTypes{lt};

        % --- CATWALK: find neurons whose dominant event = lock_name ---
        idx_cat_all = find(strcmp(No_SS_Cluster_ID_Table.Behavior,'Catwalk') & ...
                           opto_valid & valid & ...
                           cellfun(@(x) any(logical(x)), ...
                               No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior));

        lock_types_cat = get_lock_type(idx_cat_all);
        idx_cat = idx_cat_all(strcmp(lock_types_cat, lock_name));

        recs       = No_SS_Cluster_ID_Table.Recording(idx_cat);
        Cluster_IDs = No_SS_Cluster_ID_Table.Cluster_ID(idx_cat);

        % What are those SU doing in Ladder
        for SU = 1:length(idx_cat)
            Line_lad(SU) = find(strcmp(No_SS_Cluster_ID_Table.Behavior,'Ladder') & ...
                                No_SS_Cluster_ID_Table.Recording  == recs(SU) & ...
                                No_SS_Cluster_ID_Table.Cluster_ID == Cluster_IDs(SU));

            lad_lock = get_lock_type(Line_lad(SU));
            fprintf('Unit doing %s in Catwalk does %s in Ladder\n', ...
                    lock_name, lad_lock{1});
        end

        % --- LADDER: find neurons whose dominant event = lock_name ---
        idx_lad_all = find(strcmp(No_SS_Cluster_ID_Table.Behavior,'Ladder') & ...
                           opto_valid & valid & ...
                           cellfun(@(x) any(logical(x)), ...
                               No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior));

        lock_types_lad = get_lock_type(idx_lad_all);
        idx_lad = idx_lad_all(strcmp(lock_types_lad, lock_name));

        recs       = No_SS_Cluster_ID_Table.Recording(idx_lad);
        Cluster_IDs = No_SS_Cluster_ID_Table.Cluster_ID(idx_lad);

        % What are those SU doing in Catwalk
        for SU = 1:length(idx_lad)
            Line_cat(SU) = find(strcmp(No_SS_Cluster_ID_Table.Behavior,'Catwalk') & ...
                                No_SS_Cluster_ID_Table.Recording  == recs(SU) & ...
                                No_SS_Cluster_ID_Table.Cluster_ID == Cluster_IDs(SU));

            cat_lock = get_lock_type(Line_cat(SU));
            fprintf('Unit doing %s in Ladder does %s in Catwalk\n', ...
                    lock_name, cat_lock{1});
        end
    end
end


%% Paired neurons Sankey plot with full legend (expanded categories)

paired_rec = find(ismember(recordingLoco, recordingLadder));
valid = No_SS_Cluster_ID_Table.Recording == recordingLoco(paired_rec(1)) | ...
        No_SS_Cluster_ID_Table.Recording == recordingLoco(paired_rec(2)) | ...
        No_SS_Cluster_ID_Table.Recording == recordingLoco(paired_rec(3)) | ...
        No_SS_Cluster_ID_Table.Recording == recordingLoco(paired_rec(4));

% Expanded categories
lockTypes  = {'R stance','R swing','L stance','L swing','none'};
optoLabels = {'Opto OFF','Opto ON','All (ON+OFF)'};
eventTypes = {'R swing','R stance','L swing','L stance'};

% Phase-lock categories
phaseTypes = {'Phase locked','Not phase locked'};
eventLockTypes = {'Event locked','Not event locked'};

% Panel colors
barcolors_cat = [1 0 0; 0 1 0; 1 0 1; 0 1 1; 0.5 0.5 0.5];
barcolors_lad = [0 0 1; 1 1 0; 0.5 0 0.5; 0 0.5 0.5; 0.7 0.7 0.7];

barcolors_cat_phase = [0.2 0.6 1.0; 0.8 0.8 0.8];
barcolors_lad_phase = [0.0 0.3 0.8; 0.6 0.6 0.6];

flowColor  = [0.7 0.7 0.7];
panelWidth = 25;
X = [0 1];

for tag = 2%:2

    if tag == 1
        opto_valid = No_SS_Cluster_ID_Table.optotagging == 0;
    elseif tag == 2
        opto_valid = No_SS_Cluster_ID_Table.optotagging == 1;
    else
        opto_valid = No_SS_Cluster_ID_Table.optotagging == 0 | ...
                     No_SS_Cluster_ID_Table.optotagging == 1;
    end

    idx_cat_all = find(strcmp(No_SS_Cluster_ID_Table.Behavior,'Catwalk') & opto_valid & valid);
    idx_lad_all = find(strcmp(No_SS_Cluster_ID_Table.Behavior,'Ladder')  & opto_valid & valid);

    % Get dominant event type for each neuron (or 'none' if not significant)
    lock_cat = get_dominant_lock(idx_cat_all, No_SS_Cluster_ID_Table, eventTypes);
    lock_lad = get_dominant_lock(idx_lad_all, No_SS_Cluster_ID_Table, eventTypes);

    % =========================
    % TL-type Sankey
    % =========================
    figure('Name', optoLabels{tag}, 'Color','w');
    hold on;

    nTypes = numel(lockTypes);
    flow   = zeros(nTypes, nTypes);

    for i = 1:nTypes
        cat_units = No_SS_Cluster_ID_Table.Cluster_ID(idx_cat_all(strcmp(lock_cat, lockTypes{i})));
        for j = 1:nTypes
            lad_units = No_SS_Cluster_ID_Table.Cluster_ID(idx_lad_all(strcmp(lock_lad, lockTypes{j})));
            flow(i,j) = numel(intersect(cat_units, lad_units));
        end
    end

    data1 = sum(flow,2)';
    data2 = sum(flow,1);
    ymax  = sankey_yheight(data1, data2);

    sankey_alluvialflow(data1, data2, flow, ...
        X(1), X(2), [], ymax, ...
        barcolors_cat, barcolors_lad, ...
        panelWidth, flowColor);

    set(gca,'XTick',X,'XTickLabel',{'Catwalk','Ladder'},'YGrid','on');
    ylabel('Number of units');
    title(sprintf('%s (Catwalk n=%d, Ladder n=%d)', optoLabels{tag}, ...
        numel(idx_cat_all), numel(idx_lad_all)));

    h = zeros(2*nTypes,1);
    for i = 1:nTypes
        h(i)        = patch(NaN,NaN,barcolors_cat(i,:));
        h(i+nTypes) = patch(NaN,NaN,barcolors_lad(i,:));
    end
    catCounts = sum(flow, 2)';
    ladCounts = sum(flow, 1);
    legendLabels = [arrayfun(@(k) sprintf('Catwalk %s (n=%d)', ...
        lockTypes{k}, catCounts(k)), 1:nTypes, 'UniformOutput', false), ...
        arrayfun(@(k) sprintf('Ladder %s (n=%d)', ...
        lockTypes{k}, ladCounts(k)), 1:nTypes, 'UniformOutput', false)];
    legend(h, legendLabels, 'Location','northeastoutside','FontSize',10);
    hold off;

    % =========================
    % Phase-lock Sankey (unchanged)
    % =========================
    figure('Name',[optoLabels{tag} ' - Phase lock'], 'Color','w');
    hold on;

    phase_cat = No_SS_Cluster_ID_Table.Phaselock_metricP(idx_cat_all) < 0.05;
    phase_lad = No_SS_Cluster_ID_Table.Phaselock_metricP(idx_lad_all) < 0.05;

    flow_phase = zeros(2,2);
    cat_PL  = No_SS_Cluster_ID_Table.Cluster_ID(idx_cat_all(phase_cat));
    lad_PL  = No_SS_Cluster_ID_Table.Cluster_ID(idx_lad_all(phase_lad));
    cat_NPL = No_SS_Cluster_ID_Table.Cluster_ID(idx_cat_all(~phase_cat));
    lad_NPL = No_SS_Cluster_ID_Table.Cluster_ID(idx_lad_all(~phase_lad));

    flow_phase(1,1) = numel(intersect(cat_PL,  lad_PL));
    flow_phase(1,2) = numel(intersect(cat_PL,  lad_NPL));
    flow_phase(2,1) = numel(intersect(cat_NPL, lad_PL));
    flow_phase(2,2) = numel(intersect(cat_NPL, lad_NPL));

    fprintf('\n--- %s : Phase-lock flow matrix ---\n', optoLabels{tag});
    fprintf('%20s -> %-20s : %d\n', 'Catwalk PhaseLocked', 'Ladder PhaseLocked', flow_phase(1,1));
    fprintf('%20s -> %-20s : %d\n', 'Catwalk PhaseLocked', 'Ladder NotLocked',   flow_phase(1,2));
    fprintf('%20s -> %-20s : %d\n', 'Catwalk NotLocked',   'Ladder PhaseLocked', flow_phase(2,1));
    fprintf('%20s -> %-20s : %d\n', 'Catwalk NotLocked',   'Ladder NotLocked',   flow_phase(2,2));

    data1 = sum(flow_phase,2)';
    data2 = sum(flow_phase,1);
    ymax  = sankey_yheight(data1, data2);

    sankey_alluvialflow(data1, data2, flow_phase, ...
        X(1), X(2), [], ymax, ...
        barcolors_cat_phase, barcolors_lad_phase, ...
        panelWidth, flowColor);

    set(gca,'XTick',X,'XTickLabel',{'Catwalk','Ladder'},'YGrid','on');
    ylabel('Number of units');
    title(sprintf('%s - Phase locking (Catwalk n=%d, Ladder n=%d)', ...
        optoLabels{tag}, numel(idx_cat_all), numel(idx_lad_all)));

    h = zeros(4,1);
    for i = 1:2
        h(i)   = patch(NaN,NaN,barcolors_cat_phase(i,:));
        h(i+2) = patch(NaN,NaN,barcolors_lad_phase(i,:));
    end
    legendLabels = {sprintf('Catwalk Phase locked (n=%d)', sum(phase_cat)), ...
        sprintf('Catwalk Not phase locked (n=%d)', sum(~phase_cat)), ...
        sprintf('Ladder Phase locked (n=%d)', sum(phase_lad)), ...
        sprintf('Ladder Not phase locked (n=%d)', sum(~phase_lad))};
    legend(h, legendLabels, 'Location','northeastoutside','FontSize',10);
    hold off;
    
    % =========================
    % Event-lock Sankey (binary, z-score based)
    % =========================
    figure('Name',[optoLabels{tag} ' - Event lock'], 'Color','w');
    hold on;

    % Event locked = has a dominant significant event (lock label ~= 'none')
    event_cat = ~strcmp(lock_cat, 'none');
    event_lad = ~strcmp(lock_lad, 'none');

    flow_event = zeros(2,2);
    cat_EL  = No_SS_Cluster_ID_Table.Cluster_ID(idx_cat_all(event_cat));
    lad_EL  = No_SS_Cluster_ID_Table.Cluster_ID(idx_lad_all(event_lad));
    cat_NEL = No_SS_Cluster_ID_Table.Cluster_ID(idx_cat_all(~event_cat));
    lad_NEL = No_SS_Cluster_ID_Table.Cluster_ID(idx_lad_all(~event_lad));

    flow_event(1,1) = numel(intersect(cat_EL,  lad_EL));
    flow_event(1,2) = numel(intersect(cat_EL,  lad_NEL));
    flow_event(2,1) = numel(intersect(cat_NEL, lad_EL));
    flow_event(2,2) = numel(intersect(cat_NEL, lad_NEL));

    data1 = sum(flow_event,2)';
    data2 = sum(flow_event,1);
    ymax  = sankey_yheight(data1, data2);

    sankey_alluvialflow(data1, data2, flow_event, ...
        X(1), X(2), [], ymax, ...
        barcolors_cat_phase, barcolors_lad_phase, ...
        panelWidth, flowColor);
    % After sankey_alluvialflow(...) call for event-lock plot
    fprintf('\n--- %s : Event-lock flow matrix ---\n', optoLabels{tag});
    fprintf('%20s -> %-20s : %d\n', 'Catwalk EventLocked', 'Ladder EventLocked', flow_event(1,1));
    fprintf('%20s -> %-20s : %d\n', 'Catwalk EventLocked', 'Ladder NotLocked',   flow_event(1,2));
    fprintf('%20s -> %-20s : %d\n', 'Catwalk NotLocked',   'Ladder EventLocked', flow_event(2,1));
    fprintf('%20s -> %-20s : %d\n', 'Catwalk NotLocked',   'Ladder NotLocked',   flow_event(2,2));
    

    set(gca,'XTick',X,'XTickLabel',{'Catwalk','Ladder'},'YGrid','on');
    ylabel('Number of units');
    title(sprintf('%s - Event locking (Catwalk n=%d, Ladder n=%d)', ...
        optoLabels{tag}, numel(idx_cat_all), numel(idx_lad_all)));

    h = zeros(4,1);
    for i = 1:2
        h(i)   = patch(NaN,NaN,barcolors_cat_phase(i,:));
        h(i+2) = patch(NaN,NaN,barcolors_lad_phase(i,:));
    end
    legendLabels = {sprintf('Catwalk Event locked (n=%d)', sum(event_cat)), ...
        sprintf('Catwalk Not event locked (n=%d)', sum(~event_cat)), ...
        sprintf('Ladder Event locked (n=%d)', sum(event_lad)), ...
        sprintf('Ladder Not event locked (n=%d)', sum(~event_lad))};
    legend(h, legendLabels, 'Location','northeastoutside','FontSize',10);
    hold off;

end


%% Helper functions

function lock_label = get_event_lock(sigVec, scoreVec, thresholdVec, eventTypes)
% Returns the PSTH dominant event type string, or 'none' if not significant
    dz = abs(scoreVec) - abs(thresholdVec);
    dz(sigVec == 0) = -Inf;
    [maxVal, idxMax] = max(dz);
    if maxVal > -Inf
        lock_label = eventTypes{idxMax};
    else
        lock_label = 'none';
    end
end

function lock_labels = get_psth_lock_types(T, lines, eventTypes)
% Return PSTH dominant event labels for the selected table rows.
    lock_labels = cell(numel(lines), 1);
    for k = 1:numel(lines)
        row = lines(k);
        lock_labels{k} = get_event_lock( ...
            logical(T.PSTH_onset_sig_by_behavior{row}), ...
            T.PSTH_onset_score_by_behavior{row}, ...
            T.PSTH_onset_threshold_by_behavior{row}, ...
            eventTypes);
    end
end

function lock_labels = get_dominant_lock(lines, T, eventTypes)
% Returns PSTH dominant event labels for a set of row indices.
    lock_labels = get_psth_lock_types(T, lines, eventTypes);
end

%% Paired neurons: temporal lag shift between Catwalk and Ladder
% Shift = Ladder lag - Catwalk lag
% Histograms are separated by the BEST event type in Catwalk

recordingLoco   = [1,8,16,18,19,21,23];
recordingLadder = [0,10,16,18,20,21,23];

paired_rec = find(ismember(recordingLoco, recordingLadder));

% Only recordings that have a Catwalk-Ladder pair
pairedRecordings = recordingLoco(paired_rec);

eventTypes = {'R swing','R stance','L swing','L stance'};

% Opto conditions
optoLabels = {'Opto OFF','Opto ON'};

for tag = 2

    if tag == 1
        opto_valid = No_SS_Cluster_ID_Table.optotagging == 0;
    elseif tag == 2
        opto_valid = No_SS_Cluster_ID_Table.optotagging == 1;
    elseif tag == 3
        opto_valid = No_SS_Cluster_ID_Table.optotagging == 1 | No_SS_Cluster_ID_Table.optotagging == 0;
    end

    % Store shifts separately for each event
    shiftsByEvent = cell(1,4);

    % ------------------------------------------------------------
    % Loop through paired recordings
    % ------------------------------------------------------------
    for r = 1:length(pairedRecordings)

        rec = pairedRecordings(r);

        % --------------------------------------------------------
        % CATWALK neurons
        % --------------------------------------------------------
        idx_cat = find( ...
            strcmp(No_SS_Cluster_ID_Table.Behavior,'Catwalk') & ...
            No_SS_Cluster_ID_Table.Recording == rec & ...
            opto_valid & ...
                           cellfun(@(x) any(logical(x)), ...
                               No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior) );

        % --------------------------------------------------------
        % Match every Catwalk neuron to the same Cluster_ID in Ladder
        % --------------------------------------------------------
        for i = 1:length(idx_cat)

            catLine = idx_cat(i);

            clusterID = No_SS_Cluster_ID_Table.Cluster_ID(catLine);

            ladLine = find( ...
                strcmp(No_SS_Cluster_ID_Table.Behavior,'Ladder') & ...
                No_SS_Cluster_ID_Table.Recording == rec & ...
                No_SS_Cluster_ID_Table.Cluster_ID == clusterID & ...
                opto_valid, 1);

            % No matching Ladder neuron
            if isempty(ladLine)
                continue
            end

            % ====================================================
            % CATWALK
            % ====================================================

            sigCat = logical(No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior{catLine});
            scoreCat = No_SS_Cluster_ID_Table.PSTH_onset_score_by_behavior{catLine};
            thresholdCat = No_SS_Cluster_ID_Table.PSTH_onset_threshold_by_behavior{catLine};
            zCat = abs(scoreCat) - abs(thresholdCat);

            % ----------------------------------------------------
            % Determine best event
            % ----------------------------------------------------
            sigIdxCat = find(sigCat);

            if isempty(sigIdxCat)
                continue
            end

            % zCat is assumed to contain the values corresponding
            % to the four events. Use the significant events only.
            %
            % If zCat is already ordered as the 4 event types:
            zCatSig = zCat(sigIdxCat);

            [~, bestLocal] = max(zCatSig);

            bestEvent = sigIdxCat(bestLocal);

            % ----------------------------------------------------
            % Get Catwalk lag for the best event
            % ----------------------------------------------------
            tCat = No_SS_Cluster_ID_Table.TL_time_psth{catLine};

            lagCat = tCat(bestEvent);


            % ====================================================
            % LADDER
            % ====================================================

            sigLad = logical(No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior{ladLine});
            scoreLad = No_SS_Cluster_ID_Table.PSTH_onset_score_by_behavior{ladLine};
            thresholdLad = No_SS_Cluster_ID_Table.PSTH_onset_threshold_by_behavior{ladLine};
            zLad = abs(scoreLad) - abs(thresholdLad);

            sigIdxLad = find(sigLad);

            if isempty(sigIdxLad)
                continue
            end

            zLadSig = zLad(sigIdxLad);

            [~, bestLocalLad] = max(zLadSig);

            bestEventLad = sigIdxLad(bestLocalLad);

            % ----------------------------------------------------
            % Get Ladder lag for its best event
            % ----------------------------------------------------
            tLad = No_SS_Cluster_ID_Table.TL_time_psth{ladLine};

            lagLad = tLad(bestEventLad);


            % ============================================================
            % TEMPORAL SHIFT + EVENT-TYPE CHANGE
            % ============================================================
            
            shift = lagLad - lagCat;
            
            % Store shift according to the Catwalk best event
            shiftsByEvent{bestEvent}(end+1) = shift;
            
            % ------------------------------------------------------------
            % Check whether the preferred event type changed
            % ------------------------------------------------------------
            if bestEvent == bestEventLad
                eventChange = 'SAME';
            else
                eventChange = 'CHANGED';
            end
            
            fprintf(['Rec %d | Cluster %d | ' ...
                     'Catwalk: %-8s (lag %.3f) -> ' ...
                     'Ladder: %-8s (lag %.3f) | ' ...
                     'Shift = %.3f | %s\n'], ...
                rec, clusterID, ...
                eventTypes{bestEvent}, lagCat, ...
                eventTypes{bestEventLad}, lagLad, ...
                shift, eventChange);

        end
    end


    % ============================================================
    % PLOT 4 HISTOGRAMS
    % ============================================================

    figure('Color','w','Position',[100 100 1200 800]);
    tiledlayout(2,2,'TileSpacing','compact','Padding','compact');

    for e = 1:4

        nexttile

        shifts = shiftsByEvent{e};

        if isempty(shifts)
            title(sprintf('%s\nNo paired neurons', eventTypes{e}));
            xlabel('Ladder - Catwalk lag');
            ylabel('Number of neurons');
            box off
            continue
        end

        histogram(shifts);

        xline(0,'k--','LineWidth',1.5);

        xlabel('Temporal shift: Ladder - Catwalk');
        ylabel('Number of neurons');

        title(sprintf('%s (n=%d)', eventTypes{e}, length(shifts)));

        box off

        % Print summary statistics
        fprintf('\n%s | %s\n', optoLabels{tag}, eventTypes{e});
        fprintf('  n = %d\n', length(shifts));
        fprintf('  mean shift   = %.3f\n', mean(shifts));
        fprintf('  median shift = %.3f\n', median(shifts));
        fprintf('  SD           = %.3f\n', std(shifts));

    end

    sgtitle(sprintf('Paired-neuron temporal shifts: %s', optoLabels{tag}));

end

%% Simplified overlap summary of event-locked neurons (PSTH significance)
% ============================================================
% For each behavior:
%   (1) Degree histogram: how many neurons are significant for
%       1, 2, 3, or 4 of {R swing, R stance, L swing, L stance}
%   (2) Pairwise co-occurrence heatmap: for every pair of events,
%       how many neurons are significant for both (diagonal =
%       total neurons significant for that event, regardless of
%       how many others they're also locked to)
% ============================================================

Behaviors  = {'Catwalk','Ladder'};
eventTypes = {'R swing','R stance','L swing','L stance'};

for condition = 1:2

    behaviorName = Behaviors{condition};

    spikeValid = No_SS_Cluster_ID_Table.numSPK_allsteps > 20;
    lines = find(strcmp(No_SS_Cluster_ID_Table.Behavior, behaviorName) & spikeValid);

    psth_sig_all = No_SS_Cluster_ID_Table.PSTH_onset_sig_by_behavior(lines);

    nNeurons  = numel(lines);
    memberMat = false(nNeurons, 4);
    for i = 1:nNeurons
        memberMat(i,:) = logical(psth_sig_all{i});
    end

    % Only keep neurons with at least one significant event
    hasAny    = any(memberMat, 2);
    memberMat = memberMat(hasAny, :);
    nEventLocked = size(memberMat, 1);

    % --- (1) Degree distribution as a percentage histogram ---
    degree = sum(memberMat, 2);   % how many events each neuron is sig for (1-4)
    degreeCounts = histcounts(degree, 0.5:1:4.5);
    degreePct = 100 * degreeCounts / max(nEventLocked,1);
    
    fprintf('\n=== %s ===\n', behaviorName);
    fprintf('Total event-locked neurons: %d\n', nEventLocked);
    for d = 1:4
        fprintf('  %d event(s): n=%d (%.1f%%)\n', ...
            d, degreeCounts(d), degreePct(d));
    end
    
    figure('Color','w','Position',[100 100 950 400]);
    
    subplot(1,2,1)
    
    b = bar(1:4, degreePct, 0.75);
    b.FaceColor = 'flat';
    b.CData = parula(4);
    xticks(1:4);
    xticklabels({'1 event', '2 events', '3 events', '4 events'});
    ylabel('% of event-locked neurons');
    ylim([0 max(100, max(degreePct) * 1.15)]);
    grid on
    title(sprintf('%s: events per neuron', behaviorName));

    % --- (2) Pairwise co-occurrence heatmap (as % of event-locked neurons) ---
    coMat = zeros(4,4);
    for a = 1:4
        for b = 1:4
            coMat(a,b) = sum(memberMat(:,a) & memberMat(:,b));
        end
    end
    coMatPct = 100 * coMat / max(nEventLocked,1);

    subplot(1,2,2)
    imagesc(coMatPct, [0 100]);
    colormap(subplot(1,2,2), flipud(gray));
    cb = colorbar;
    cb.Label.String = '% of event-locked neurons';
    set(gca, 'XTick', 1:4, 'XTickLabel', eventTypes, ...
             'YTick', 1:4, 'YTickLabel', eventTypes, ...
             'XTickLabelRotation', 30);
    axis square
    title(sprintf('%s: co-occurrence', behaviorName));
    for a = 1:4
        for b = 1:4
            text(b, a, sprintf('%.1f%%\n(n=%d)', coMatPct(a,b), coMat(a,b)), ...
                'HorizontalAlignment', 'center', ...
                'Color', 'r', 'FontWeight', 'bold', 'FontSize', 8);
        end
    end

end

%%

%% =========================================================
%  FIGURE C – Pie chart: best event (rank 1) in the PAPERKIN subset
% =========================================================
T4 = No_SS_Cluster_ID_Table;

% Use the PSTH significance mask and score-threshold difference everywhere.
figureC_sig_source = 'PSTH';
figureC_Decision_source = 'PSTH';

% keep_rows = T4.optotagging == 1;
% T4 = T4(keep_rows, :);

figureC_sig = 'PSTH_onset_sig_by_behavior';
figureC_Z_label = 'PSTH score-threshold difference';

% --- Extract PSTH significance and score-threshold difference from T4 ---
n = height(T4);   % number of neurons in the PAPERKIN subset
ncols_4 = 4;

colors = [
0.0  0.45 0.70;   % R swing  (col 1)
0.85 0.40 0.0;    % R stance (col 2)
0.0  0.60 0.30;   % L swing  (col 3)
0.55 0.0  0.75;   % L stance (col 4)
];
behavior_names_4 = {'R swing','R stance','L swing','L stance'};
row_titles  = {'Catwalk', 'Ladder'};
PSTH_sig_4 = false(n, ncols_4);
Z_4 = nan(n, ncols_4);

for i = 1:n
    zs = T4.PSTH_onset_sig_by_behavior{i};
    nc = min(numel(zs), ncols_4);
    PSTH_sig_4(i, 1:nc) = logical(zs(1:nc));

    z = abs(T4.PSTH_onset_score_by_behavior{i}) - ...
        abs(T4.PSTH_onset_threshold_by_behavior{i});
    nc_z = min(numel(z), ncols_4);
    Z_4(i, 1:nc_z) = z(1:nc_z);

    FR_mean(i) = mean(T4.FR_all{i});
end

figureC_sig_matrix = PSTH_sig_4;


catwalk_idx = find(strcmp(T4.Behavior, 'Catwalk'));
ladder_idx  = find(strcmp(T4.Behavior, 'Ladder'));
row_splits  = {catwalk_idx, ladder_idx};

figure('Name', sprintf('Figure C - best %s event (%s, PAPERKIN)', ...
    figureC_Z_label, figureC_sig), ...
    'Position', [100 600 1000 450])
tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact')

% Winning Z-score category for each neuron
best_event_all = nan(n,1);   % 1=R swing, 2=R stance, 3=L swing, 4=L stance

for ri = 1:2
    
    rows  = row_splits{ri};
    total = numel(rows);   % all neurons, including non-significant

    % Count best event among neurons with at least 1 sig event
    best_event_counts = zeros(1,4);

    for i = rows(:)'
    
        sig = figureC_sig_matrix(i,:);
        if ~any(sig)
            continue
        end

        Z = Z_4(i,:);
    
        % keep only significant events
        Z_masked = Z;
        Z_masked(~sig) = -Inf;
    
        % if only one sig, this simply picks it
        % if several sig, this picks the largest Z difference
        [~, best_Z] = max(Z_masked);
        best_event_all(i) = best_Z;
    
        best_event_counts(best_Z) = ...
            best_event_counts(best_Z) + 1;
    
    end

    n_no_sig = total - sum(best_event_counts);

    pie_vals = [best_event_counts, n_no_sig];
    pie_cols   = [colors; 0.75 0.75 0.75];          % grey for no-sig
    pie_labels = [behavior_names_4, {'No sig'}];

    nexttile
    h = pie(pie_vals);
    patch_idx = 1;
    for k = 1:numel(pie_vals)
        h(patch_idx).FaceColor = pie_cols(k, :);
        h(patch_idx).EdgeColor = 'w';
        patch_idx = patch_idx + 2;
    end

    legend_str = arrayfun(@(k) sprintf('%s  n=%d (%.1f%%)', ...
        pie_labels{k}, pie_vals(k), 100 * pie_vals(k) / total), ...
        1:numel(pie_vals), 'UniformOutput', false);
    legend(legend_str, 'Location', 'bestoutside', 'FontSize', 9)
    title(sprintf('%s — best %s event (N=%d neurons)', ...
        row_titles{ri}, figureC_Decision_source, total))

    if ri == 1
        pie_vals_cat = pie_vals;
    elseif ri == 2
        pie_vals_lad = pie_vals;
    end

end

sgtitle({ ...
    sprintf('Best event (rank 1) — Decision in %s', ...
        figureC_Decision_source); ...
    sprintf('Significance mask: %s', figureC_sig_source)})

obs = [pie_vals_cat;
       pie_vals_lad];

row_tot = sum(obs,2);
col_tot = sum(obs,1);
N = sum(obs(:));
expected = row_tot * col_tot / N;
chi2 = sum((obs-expected).^2 ./ expected,'all');
df = (size(obs,1)-1)*(size(obs,2)-1);
p = 1-chi2cdf(chi2,df);


for i = 1:5
    p_posthoc(i) = chisquare( ...
        pie_vals_cat(i), sum(pie_vals_cat), ...
        pie_vals_lad(i), sum(pie_vals_lad));
end
p_bonf = min(p_posthoc * 5, 1);
sig_bonf = p_bonf < 0.05;

% 2 chisquares corrected for paper
% Right stance
p_posthoc2(1) = chisquare( ...
    pie_vals_cat(2), sum(pie_vals_cat), ...
    pie_vals_lad(2), sum(pie_vals_lad));
% Right
p_posthoc2(2) = chisquare( ...
    sum(pie_vals_cat(1:2)), sum(pie_vals_cat), ...
    sum(pie_vals_lad(1:2)), sum(pie_vals_lad));
p_bonf2 = min(p_posthoc2 * 2, 1);


% test plannifié (pas besoin de post hoc)
n_cat = sum(pie_vals_cat(1:2));
n_lad = sum(pie_vals_lad(1:2));

p_limb = chisquare( ...
    n_cat, sum(pie_vals_cat), ...
    n_lad, sum(pie_vals_lad));


% =========================================================
%  FIGURE Cbis – FR mean according to winning Z-score event
% =========================================================

figure('Name', sprintf('Figure Cbis - firing rate by %s event', ...
    figureC_Z_label), ...
    'Position', [100 100 1000 450])

tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact')

for ri = 1:2

    rows = row_splits{ri};

    nexttile
    hold on

    % Plot each winning category
    for k = 1:4

        idx = rows(best_event_all(rows) == k);

        if isempty(idx)
            continue
        end

        % Horizontal jitter
        jitter = 0.12 * (rand(size(idx)) - 0.5);

        scatter( ...
            k + jitter, ...
            FR_mean(idx), ...
            35, ...
            colors(k,:), ...
            'filled', ...
            'MarkerFaceAlpha', 0.65, ...
            'MarkerEdgeColor', 'none');

    end

    % Formatting
    xlim([0.5 4.5])
    xticks(1:4)
    category_labels = arrayfun(@(k) sprintf('%s (n=%d)', ...
        behavior_names_4{k}, sum(best_event_all(rows) == k)), ...
        1:4, 'UniformOutput', false);
    xticklabels(category_labels)

    ylabel('Mean firing rate')
    xlabel(sprintf('Winning %s event', figureC_Z_label))

    title(sprintf('%s — FR by winning %s event (N=%d)', ...
        row_titles{ri}, figureC_Z_label, sum(~isnan(best_event_all(rows)))))

    box off
    set(gca, 'FontSize', 10)

end

sgtitle(sprintf('Mean firing rate according to best %s significant event', ...
    figureC_Z_label))

% Compare Catwalk and Ladder FR within each winning event category.
p_fr_by_event = nan(1, 4);
n_cat_by_event = zeros(1, 4);
n_lad_by_event = zeros(1, 4);
mean_fr_cat_by_event = nan(1, 4);
mean_fr_lad_by_event = nan(1, 4);

for k = 1:4
    cat_rows = catwalk_idx(best_event_all(catwalk_idx) == k);
    lad_rows = ladder_idx(best_event_all(ladder_idx) == k);

    fr_cat = FR_mean(cat_rows(:));
    fr_lad = FR_mean(lad_rows(:));
    fr_cat = fr_cat(~isnan(fr_cat));
    fr_lad = fr_lad(~isnan(fr_lad));

    n_cat_by_event(k) = numel(fr_cat);
    n_lad_by_event(k) = numel(fr_lad);
    mean_fr_cat_by_event(k) = mean(fr_cat, 'omitnan');
    mean_fr_lad_by_event(k) = mean(fr_lad, 'omitnan');

    if ~isempty(fr_cat) && ~isempty(fr_lad)
        p_fr_by_event(k) = ranksum(fr_cat, fr_lad);
    end
end

figureCbis_stats = table(behavior_names_4(:), n_cat_by_event(:), ...
    n_lad_by_event(:), mean_fr_cat_by_event(:), mean_fr_lad_by_event(:), ...
    p_fr_by_event(:), 'VariableNames', ...
    {'Event', 'N_Catwalk', 'N_Ladder', 'MeanFR_Catwalk', ...
    'MeanFR_Ladder', 'p_rankSum'});
disp('Figure Cbis: Catwalk versus Ladder FR statistics by winning event')
disp(figureCbis_stats)

% =========================================================
%  FIGURE Cter - Mean FR: Non-CSN versus CSN
% =========================================================
T_fr = No_SS_Cluster_ID_Table;
fr_groups = cell(2, 2);
fr_group_labels = {'Catwalk Non-CSN', 'Catwalk CSN', ...
    'Ladder Non-CSN', 'Ladder CSN'};
fr_group_colors = [0.20 0.60 0.80; 0.00 0.25 0.55; ...
    0.85 0.40 0.20; 0.55 0.15 0.05];

for behavior_idx = 1:2
    if behavior_idx == 1
        behavior_name = 'Catwalk';
    else
        behavior_name = 'Ladder';
    end

    behavior_rows = strcmp(T_fr.Behavior, behavior_name);
    fr_groups{behavior_idx, 1} = cellfun(@mean, ...
        T_fr.FR_all(behavior_rows & T_fr.optotagging == 0));
    fr_groups{behavior_idx, 2} = cellfun(@mean, ...
        T_fr.FR_all(behavior_rows & T_fr.optotagging == 1));

    fr_groups{behavior_idx, 1} = fr_groups{behavior_idx, 1}(:);
    fr_groups{behavior_idx, 2} = fr_groups{behavior_idx, 2}(:);
    fr_groups{behavior_idx, 1} = ...
        fr_groups{behavior_idx, 1}(~isnan(fr_groups{behavior_idx, 1}));
    fr_groups{behavior_idx, 2} = ...
        fr_groups{behavior_idx, 2}(~isnan(fr_groups{behavior_idx, 2}));
end

p_fr_noncsn_vs_csn = nan(1, 2);
for behavior_idx = 1:2
    p_fr_noncsn_vs_csn(behavior_idx) = ranksum( ...
        fr_groups{behavior_idx, 1}, fr_groups{behavior_idx, 2});
end

figure('Name', 'Figure Cter - mean FR Non-CSN versus CSN', ...
    'Position', [300 200 850 500])
hold on

all_fr = [fr_groups{1,1}; fr_groups{1,2}; ...
    fr_groups{2,1}; fr_groups{2,2}];
all_group_ids = [ones(numel(fr_groups{1,1}), 1); ...
    2 * ones(numel(fr_groups{1,2}), 1); ...
    3 * ones(numel(fr_groups{2,1}), 1); ...
    4 * ones(numel(fr_groups{2,2}), 1)];
boxplot(all_fr, all_group_ids, ...
    'Labels', fr_group_labels, ...
    'Symbol', '')

jitter = 0.12 * (rand(size(all_fr)) - 0.5);
for group_idx = 1:4
    group_values = all_fr(all_group_ids == group_idx);
    scatter(group_idx + jitter(all_group_ids == group_idx), ...
        group_values, 28, fr_group_colors(group_idx,:), 'filled', ...
        'MarkerFaceAlpha', 0.65)
    plot(group_idx, mean(group_values), 'kd', ...
        'MarkerFaceColor', 'k', 'MarkerSize', 7)
end

xlim([0.5 4.5])
ylabel('Mean firing rate')
title(sprintf(['Mean FR: Non-CSN versus CSN | Catwalk p = %.3g, ', ...
    'Ladder p = %.3g'], p_fr_noncsn_vs_csn(1), p_fr_noncsn_vs_csn(2)))
box off
hold off

%% =========================================================
%  FIGURE D – Lollipop plot: PSTH score-threshold difference per event
%  Dot size ∝ PSTH difference; only significant PSTH events shown
% =========================================================
T4 = No_SS_Cluster_ID_Table;
n  = height(T4);
ncols_4 = 4;

colors = [
    0.0  0.45 0.70;   % R swing
    0.85 0.40 0.0;    % R stance
    0.0  0.60 0.30;   % L swing
    0.55 0.0  0.75];  % L stance
behavior_names_4 = {'R swing','R stance','L swing','L stance'};
row_titles = {'Catwalk','Ladder'};

% --- rebuild PSTH significance + score-threshold matrices ---
PSTH_sig_4 = false(n, ncols_4);
Z_all    = nan(n, ncols_4);
for i = 1:n

    zs = T4.PSTH_onset_sig_by_behavior{i};
    nc = min(numel(zs), ncols_4);
    PSTH_sig_4(i,1:nc) = logical(zs(1:nc));

    zmat  = T4.PSTH_onset_score_by_behavior{i};
    zmat2 = T4.PSTH_onset_threshold_by_behavior{i};
    nc2 = min([numel(zmat), numel(zmat2), ncols_4]);
    Z_all(i,1:nc2) = abs(zmat(1:nc2)) - abs(zmat2(1:nc2));
end

catwalk_idx = find(strcmp(T4.Behavior, 'Catwalk'));
ladder_idx  = find(strcmp(T4.Behavior, 'Ladder'));
row_splits  = {catwalk_idx, ladder_idx};

% --- global size scaling so both panels are comparable ---
Zsig_global = Z_all(PSTH_sig_4);
Zsig_global = Zsig_global(~isnan(Zsig_global) & Zsig_global > 0);
zmin = min(Zsig_global);
zmax = max(Zsig_global);
minMarker = 15;    % marker area, points^2
maxMarker = 250;

figure('Position', [100 100 1400 600])
tiledlayout(1,2,'TileSpacing','compact','Padding','compact')

fig2=figure;

for ri = 1:2
    rows = row_splits{ri};
    has_sig = any(PSTH_sig_4(rows,:), 2);
    plot_rows = rows(has_sig);

    % order neurons by their strongest significant Z (nicer staircase look)
    best_Z = nan(numel(plot_rows),1);
    for k = 1:numel(plot_rows)
        zz = Z_all(plot_rows(k),:);
        zz(~PSTH_sig_4(plot_rows(k),:)) = -Inf;
        best_Z(k) = max(zz);
    end
    [~, ord] = sort(best_Z, 'descend');
    plot_rows = plot_rows(ord);
    n_neurons = numel(plot_rows);

    nexttile
    hold on
    for k = 1:n_neurons
        i = plot_rows(k);
        for ev = 1:ncols_4
            if PSTH_sig_4(i, ev) && ~isnan(Z_all(i,ev)) && Z_all(i,ev) > 0
                zval  = Z_all(i, ev);
                msize = minMarker + (zval - zmin) / (zmax - zmin) * (maxMarker - minMarker);
                % stem
                plot([k k], [0 ev], '-', 'Color', [colors(ev,:) 0.35], 'LineWidth', 1)
                % lollipop head
                scatter(k, ev, msize, colors(ev,:), 'filled', ...
                    'MarkerEdgeColor', 'k', 'LineWidth', 0.3)
            end
        end
    end
    yticks(1:ncols_4)
    category_labels = arrayfun(@(k) sprintf('%s (n=%d)', ...
        behavior_names_4{k}, sum(PSTH_sig_4(rows, k))), ...
        1:ncols_4, 'UniformOutput', false);
    yticklabels(category_labels)
    ylim([0.5 ncols_4+0.5])
    xlim([0 n_neurons+1])
    xlabel('Neurons (sorted by strongest significant PSTH difference)')
    title(sprintf('%s (N=%d sig. neurons)', row_titles{ri}, n_neurons))
    box on
    hold off
    

end
sgtitle('Significant PSTH score-threshold difference per neuron')
%% Peak-Lag Summary Across All Clusters for Best sig event
% -------------------------------------------------------------------------
% Standalone script
%
% Loads No_SS_Cluster_ID_Table and generates:
%   1. One peak-lag figure for each behavior
%   2. One peak-lag density figure for each behavior
%   3. Dispersion comparison between Ladder and Catwalk
%
% Optional filtering:
%   UseOptotaggedOnly = true  -> only T.optotagging == 1
%   UseOptotaggedOnly = false -> use all neurons
%
% Behaviors:
%   'Ladder' and 'Catwalk'
%
% Limb options:
%   'Right'
%   'Left'
%   'Both'
%
% Only significant lags are plotted.
% Clusters with no significant events are omitted.
% -------------------------------------------------------------------------


%% Parameters



Behaviors = {'Catwalk','Ladder'};

% ----------------------------------------------------------
% Optotagging filter
% ----------------------------------------------------------
% true  = analyze ONLY optotagged neurons (optotagging == 1)
% false = analyze ALL neurons
% ----------------------------------------------------------

UseOptotaggedOnly = false;


% ----------------------------------------------------------
% Select which limb(s) to display
% ----------------------------------------------------------
% Options:
%   'Right'
%   'Left'
%   'Both'
% ----------------------------------------------------------

LimbToPlot = 'Both';

% ----------------------------------------------------------
% Fixed event colors (match reference legend)
% Order: Right Swing, Right Stance, Left Swing, Left Stance
% ----------------------------------------------------------

EventColors = [ ...
      0 115 179;  ... % Right Swing
      0 185 217;  ... % Right Stance
    217 102   0;  ... % Left Swing
    253 175 107] / 255; % Left Stance


switch LimbToPlot

    case 'Right'

        eventIdx   = [1 2];
        EventNames = {'Right Swing','Right Stance'};
        Coll = EventColors(eventIdx,:);

    case 'Left'

        eventIdx   = [3 4];
        EventNames = {'Left Swing','Left Stance'};
        Coll = EventColors(eventIdx,:);

    case 'Both'

        eventIdx   = [1 2 3 4];
        EventNames = {'Right Swing','Right Stance',...
            'Left Swing','Left Stance'};
        Coll = EventColors(eventIdx,:);

    otherwise

        error('LimbToPlot must be ''Right'', ''Left'', or ''Both''.');

end


%% Apply optional optotagging filter

% Check that the variable exists before attempting to filter.

if ~ismember('optotagging', ...
        No_SS_Cluster_ID_Table.Properties.VariableNames)

    if UseOptotaggedOnly
        error(['UseOptotaggedOnly is true, but ', ...
            'No_SS_Cluster_ID_Table does not contain ', ...
            'the variable "optotagging".']);
    end

end


% Create the table that will actually be used for ALL analyses.

if UseOptotaggedOnly

    OptoIdx = No_SS_Cluster_ID_Table.optotagging == 1;

    AnalysisTable = No_SS_Cluster_ID_Table(OptoIdx,:);

    fprintf('\n====================================================\n');
    fprintf('OPTOTAGGED-ONLY ANALYSIS\n');
    fprintf('Using only neurons where optotagging == 1\n');
    fprintf('====================================================\n');
    fprintf('Total neurons/clusters: %d\n', ...
        height(No_SS_Cluster_ID_Table));
    fprintf('Optotagged neurons/clusters: %d\n', ...
        height(AnalysisTable));
    fprintf('====================================================\n\n');

else

    AnalysisTable = No_SS_Cluster_ID_Table;

    fprintf('\n====================================================\n');
    fprintf('ALL-NEURON ANALYSIS\n');
    fprintf('Using all neurons/clusters\n');
    fprintf('====================================================\n');
    fprintf('Total neurons/clusters: %d\n', ...
        height(AnalysisTable));
    fprintf('====================================================\n\n');

end


%% Plot each behavior separately

for ib = 1:numel(Behaviors)

    behavior = Behaviors{ib};

    idx = strcmp(AnalysisTable.Behavior,behavior);

    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end


    % Sort rows

    if ismember('Recording',T.Properties.VariableNames)

        T = sortrows(T,{'Recording','Cluster_ID'});

    else

        T = sortrows(T,'Cluster_ID');

    end


    figure('Color','w');
    hold on

    plotRow = 0;
    ylabels = {};


    %% ============================================================
    % First pass: calculate the best lag for every cluster
    % =============================================================

    BestLag = [];
    BestEvent = [];
    Labels = {};
    BestEventGlobal = [];

    for i = 1:height(T)

        lags = T.PSTH_onset_lag_ms_by_behavior{i};
        sig  = T.PSTH_onset_sig_by_behavior{i};

        if isempty(lags) || isempty(sig)
            continue
        end


        %% Keep selected events only

        lags = lags(eventIdx);
        sig  = logical(sig(eventIdx));


        %% Skip clusters with no significant events

        if ~any(sig)
            continue
        end


        %% Get Z-score matrix

        zmat = T.PSTH_onset_score_by_behavior{i};
        zmat2 = T.PSTH_onset_lag_ms_by_behavior{i};

        zmat = zmat(:,eventIdx);
        zmat2 = zmat2(:,eventIdx);


        %% Define best event

        Z = abs(zmat(:)) - abs(zmat2(:));%abs(zmat(1,:)) - abs(zmat(2,:));

        Z_masked = Z;

        Z_masked(~sig) = -Inf;


        %% Select best significant event

        [~, best_Z] = max(Z_masked);


        %% Get lag of selected event

        bestLag = lags(best_Z);


        %% Skip NaN lags

        if isnan(bestLag)
            continue
        end


        %% Store results

        BestLag(end+1,1)        = bestLag;
        BestEvent(end+1,1)      = best_Z;
        BestEventGlobal(end+1,1) = eventIdx(best_Z);


        %% Create label

        if ismember('Recording',T.Properties.VariableNames)

            Labels{end+1,1} = sprintf('R%d-C%d',...
                T.Recording(i),...
                T.Cluster_ID(i));

        else

            Labels{end+1,1} = sprintf('%d',...
                T.Cluster_ID(i));

        end

    end


    %% ============================================================
    % Sort by event type first, then by lag
    %
    % Swing  = bottom
    % Stance = top
    %
    % Within each group:
    % most negative lag -> most positive lag
    % ============================================================
    
    % Global event numbers:
    % 1 = Right Swing
    % 2 = Right Stance
    % 3 = Left Swing
    % 4 = Left Stance
    
    isSwing = ismember(BestEventGlobal,[1 3]);
    
    % Swing gets group 1
    % Stance gets group 2
    EventGroup = ones(size(BestEventGlobal));
    EventGroup(~isSwing) = 2;
    
    
    % Sort first by Swing/Stance,
    % then by lag
    
    [~,sortIdx] = sortrows(...
        [EventGroup(:), BestLag(:)],...
        [1 2]);
    
    
    BestLag         = BestLag(sortIdx);
    BestEvent       = BestEvent(sortIdx);
    BestEventGlobal = BestEventGlobal(sortIdx);
    Labels          = Labels(sortIdx);


    %% ============================================================
    % Plot sorted results
    % ============================================================

    plotRow = 0;

    for i = 1:numel(BestLag)

        plotRow = plotRow + 1;

        plot(BestLag(i),plotRow,'o',...
            'MarkerEdgeColor',Coll(BestEvent(i),:),...
            'MarkerFaceColor',Coll(BestEvent(i),:),...
            'MarkerSize',5,...
            'LineWidth',1);

    end


    %% Formatting

    xline(0,'k:','LineWidth',1);

    xlabel('Peak lag (ms)')
    ylabel('Recording - Cluster')

    if UseOptotaggedOnly title(sprintf('%s - Significant Peak Lags (%s limb) - Optotagged Only',... 
            behavior,LimbToPlot)) 
    else title(sprintf('%s - Significant Peak Lags (%s limb) - All Neurons',... 
            behavior,LimbToPlot)) 
    end

    ylim([0.5 plotRow+0.5])

    yticks(1:plotRow)

    yticklabels(Labels)
    xlim([-400 400])
    box on

    h = gobjects(length(eventIdx),1); 
    for e = 1:length(eventIdx) 
        h(e) = plot(NaN,NaN,'o',... 
            'MarkerEdgeColor',Coll(e,:),... 
            'MarkerFaceColor',Coll(e,:),... 
            'MarkerSize',5,... 
            'LineWidth',1); 
    end 
    legend(h,EventNames,'Location','southeast')

    %% Find boundary between Swing and Stance

    firstStance = find(ismember(BestEventGlobal,[2 4]),1,'first');
    
    if ~isempty(firstStance)
    
        yline(firstStance-0.5,'k-',...
            'LineWidth',1.5);
    
    end

end

%% Plot significant peak lags ordered by reliability ratio

figure;
tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
reliabilityAxes = gobjects(0,1);
reliabilitySummary = cell(numel(Behaviors),1);

for b = 1:numel(Behaviors)

    behavior = Behaviors{b};

    % ------------------------------------------------------------
    % Same table ordering as the original analysis
    % ------------------------------------------------------------
    idx = strcmp(AnalysisTable.Behavior,behavior);
    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end

    if ismember('Recording',T.Properties.VariableNames)
        T = sortrows(T,{'Recording','Cluster_ID'});
    else
        T = sortrows(T,'Cluster_ID');
    end

    % ------------------------------------------------------------
    % Find significant neurons and assign the best-event reliability
    % directly from the matching table row.
    % ------------------------------------------------------------
    sigData = struct( ...
        'Recording',{}, ...
        'Cluster_ID',{}, ...
        'BestLag',{}, ...
        'Event',{}, ...
        'Reliability',{});

    nSig = 0;

    for j = 1:height(T)

        sig = T.PSTH_onset_sig_by_behavior{j};

        if isempty(sig) || ~any(logical(sig(:)))
            continue
        end

        lags = T.PSTH_onset_lag_ms_by_behavior{j};
        sig  = logical(sig(eventIdx));

        if isempty(lags) || ~any(sig)
            continue
        end

        lags = lags(eventIdx);
        zmat  = T.PSTH_onset_score_by_behavior{j};
        zmat2 = T.PSTH_onset_threshold_by_behavior{j};

        zmat  = zmat(:,eventIdx);
        zmat2 = zmat2(:,eventIdx);

        Z = abs(zmat(:)) - abs(zmat2(:));
        Z(~sig) = -Inf;
        [~,best_Z] = max(Z);
        bestLag = lags(best_Z);

        if isnan(bestLag)
            continue
        end

        if iscell(T.reliabilityRatio_of_best)
            reliability = T.reliabilityRatio_of_best{j};
        else
            reliability = T.reliabilityRatio_of_best(j);
        end

        nSig = nSig + 1;
        sigData(nSig).Recording   = T.Recording(j);
        sigData(nSig).Cluster_ID  = T.Cluster_ID(j);
        sigData(nSig).BestLag     = bestLag;
        sigData(nSig).Event       = eventIdx(best_Z);
        sigData(nSig).Reliability = reliability(1);
    end

    % ------------------------------------------------------------
    % Sort selected significant neurons by reliability
    % ------------------------------------------------------------
    ax = nexttile;
    xlim(ax,[-400 400]);
    xline(ax,0,'k:','LineWidth',1);

    if isempty(sigData)
        reliabilitySummary{b} = sigData;
        title(ax,behavior);
        continue
    end

    Reliability = [sigData.Reliability]';

    [~,order] = sort(Reliability,'ascend');

    sigData = sigData(order);
    reliabilitySummary{b} = sigData;

    % ------------------------------------------------------------
    % Plot
    % ------------------------------------------------------------
    reliabilityAxes(end+1) = ax;
    hold on;

    for n = 1:numel(sigData)

        x = sigData(n).BestLag;
        y = sigData(n).Reliability;

        % Same event colors
        thisColor = EventColors(sigData(n).Event,:);

        plot(x,y,'.','Color',thisColor,'MarkerSize',18);
    end

    xlabel('Peak lag');
    ylabel('Reliability ratio (%)');
    title(behavior);

    ylim padded;
    box off;

end

reliabilityAxes = reliabilityAxes(isgraphics(reliabilityAxes,'axes'));
if numel(reliabilityAxes) > 1
    linkaxes(reliabilityAxes,'y');
end


%% Plot significant peak lags ordered by Delta FR

figure;
tiledlayout(1,2,'TileSpacing','compact','Padding','compact');
deltaAxes = gobjects(0,1);
deltaSummary = cell(numel(Behaviors),1);

for b = 1:numel(Behaviors)

    behavior = Behaviors{b};

    % ------------------------------------------------------------
    % Same table ordering as the original analysis
    % ------------------------------------------------------------
    idx = strcmp(AnalysisTable.Behavior,behavior);
    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end

    if ismember('Recording',T.Properties.VariableNames)
        T = sortrows(T,{'Recording','Cluster_ID'});
    else
        T = sortrows(T,'Cluster_ID');
    end

    % ------------------------------------------------------------
    % Find significant neurons and assign mean delta directly from the
    % matching table row.
    % ------------------------------------------------------------
    sigData = struct( ...
        'Recording',{}, ...
        'Cluster_ID',{}, ...
        'BestLag',{}, ...
        'Event',{}, ...
        'Delta',{});

    nSig = 0;

    for j = 1:height(T)

        sig = T.PSTH_onset_sig_by_behavior{j};

        if isempty(sig) || ~any(logical(sig(:)))
            continue
        end

        lags = T.PSTH_onset_lag_ms_by_behavior{j};
        sig  = logical(sig(eventIdx));

        if isempty(lags) || ~any(sig)
            continue
        end

        lags = lags(eventIdx);
        zmat  = T.PSTH_onset_score_by_behavior{j};
        zmat2 = T.PSTH_onset_threshold_by_behavior{j};

        zmat  = zmat(:,eventIdx);
        zmat2 = zmat2(:,eventIdx);

        Z = abs(zmat(:)) - abs(zmat2(:));
        Z(~sig) = -Inf;
        [~,best_Z] = max(Z);
        bestLag = lags(best_Z);

        if isnan(bestLag)
            continue
        end

        if iscell(T.deltaWindow_of_best)
            deltaNeuron = T.deltaWindow_of_best{j};
        else
            deltaNeuron = T.deltaWindow_of_best(j);
        end

        nSig = nSig + 1;
        sigData(nSig).Recording   = T.Recording(j);
        sigData(nSig).Cluster_ID  = T.Cluster_ID(j);
        sigData(nSig).BestLag     = bestLag;
        sigData(nSig).Event       = eventIdx(best_Z);
        sigData(nSig).Delta       = mean(deltaNeuron(:),'omitnan');
    end

    % ------------------------------------------------------------
    % Sort selected significant neurons by mean delta
    % ------------------------------------------------------------
    ax = nexttile;
    xlim(ax,[-400 400]);
    xline(ax,0,'k:','LineWidth',1);

    if isempty(sigData)
        deltaSummary{b} = sigData;
        title(ax,behavior);
        continue
    end

    Delta = [sigData.Delta]';

    [~,order] = sort(Delta,'ascend');

    sigData = sigData(order);
    deltaSummary{b} = sigData;

    % ------------------------------------------------------------
    % Plot
    % ------------------------------------------------------------
    deltaAxes(end+1) = ax;
    hold on;

    for n = 1:numel(sigData)

        x = sigData(n).BestLag;
        y = sigData(n).Delta;

        % Same event colors
        thisColor = EventColors(sigData(n).Event,:);

        plot(x,y,'.','Color',thisColor,'MarkerSize',18);
    end

    xlabel('Peak lag');
    ylabel('Mean Delta FR');
    title(behavior);

    ylim padded;
    box off;

end

deltaAxes = deltaAxes(isgraphics(deltaAxes,'axes'));
if numel(deltaAxes) > 1
    linkaxes(deltaAxes,'y');
end


%% Plot event-level reliability summaries separately

figure;
tiledlayout(1,2,'TileSpacing','compact','Padding','compact');

for b = 1:numel(Behaviors)

    ax = nexttile;
    xlim(ax,[-400 400]);
    xline(ax,0,'k:','LineWidth',1);
    sigData = reliabilitySummary{b};
    title(ax,Behaviors{b});

    if isempty(sigData)
        continue
    end

    plotSummaryPanel(ax,sigData,'Reliability',EventColors,eventIdx);
    xlabel(ax,'Peak lag');
    ylabel(ax,'Reliability ratio (%)');

end


%% Plot event-level Delta summaries separately

figure;
tiledlayout(1,2,'TileSpacing','compact','Padding','compact');

for b = 1:numel(Behaviors)

    ax = nexttile;
    xlim(ax,[-400 400]);
    xline(ax,0,'k:','LineWidth',1);
    sigData = deltaSummary{b};
    title(ax,Behaviors{b});

    if isempty(sigData)
        continue
    end

    plotSummaryPanel(ax,sigData,'Delta',EventColors,eventIdx);
    xlabel(ax,'Peak lag');
    ylabel(ax,'Mean Delta FR');

end

%% =======================================================================
% Density of significant peak lags
% Solid = Best Z-score event
% Dashed = Other significant events
% One figure per behavior (Ladder / Catwalk)
% =======================================================================


for ib = 1:numel(Behaviors)

    behavior = Behaviors{ib};

    idx = strcmp(AnalysisTable.Behavior,behavior);

    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end


    n = height(T);
    nEvents = numel(eventIdx);


    %% Extract lags and significance

    Lag = NaN(n,nEvents);
    Sig = false(n,nEvents);


    for i = 1:n

        lags = T.PSTH_onset_lag_ms_by_behavior{i};
        zs   = T.PSTH_onset_sig_by_behavior{i};

        if isempty(lags) || isempty(zs)
            continue
        end

        Lag(i,:) = lags(eventIdx);
        Sig(i,:) = logical(zs(eventIdx));

    end


    %% Determine best significant event

    BestEvent = NaN(n,1);


    for i = 1:n

        if ~any(Sig(i,:))
            continue
        end


        z = T.PSTH_onset_score_by_behavior{i};
        z2 = T.PSTH_onset_threshold_by_behavior{i};

        z = z(:,eventIdx);
        z2 = z2(:,eventIdx);

        Z = abs(z(:)) - abs(z2(:));%abs(zmat(1,:)) - abs(zmat(2,:));

        Z(~Sig(i,:)) = -Inf;

        [~,BestEvent(i)] = max(Z);

    end


    %% Masks

    isBest = false(n,nEvents);


    for i = 1:n

        if ~isnan(BestEvent(i))

            isBest(i,BestEvent(i)) = true;

        end

    end


    isOther = Sig & ~isBest;


    %% Common x-axis

    allLags = Lag(Sig);

    allLags = allLags(~isnan(allLags));


    if numel(allLags) < 2
        continue
    end


    x = -400:1:400;


    %% Plot

    figure('Color','w');
    hold on


    h = gobjects(2*nEvents,1);
    legendLabels = cell(2*nEvents,1);


    for k = 1:nEvents

        best = Lag(isBest(:,k),k);
        other = Lag(isOther(:,k),k);

        best = best(~isnan(best));
        other = other(~isnan(other));


        %% Other significant (dashed)

        if numel(other) > 1

            f = ksdensity(other,x,'Bandwidth',25);

            fprintf('Density integral = %.3f\n', ...
                sum(f)*(x(2)-x(1)));

            h(2*k-1) = plot(x,f,...
                '--',...
                'Color',Coll(k,:),...
                'LineWidth',2);

        else

            h(2*k-1) = plot(NaN,NaN,...
                '--',...
                'Color',Coll(k,:),...
                'LineWidth',2);

        end


        %% Best event (solid)

        if numel(best) > 1

            f = ksdensity(best,x,'Bandwidth',25);

            fprintf('Density integral = %.3f\n', ...
                sum(f)*(x(2)-x(1)));

            h(2*k) = plot(x,f,...
                '-',...
                'Color',Coll(k,:),...
                'LineWidth',2.5);

        else

            h(2*k) = plot(NaN,NaN,...
                '-',...
                'Color',Coll(k,:),...
                'LineWidth',2.5);

        end


        legendLabels{2*k-1} = sprintf('%s - Other sig (n=%d)',...
            EventNames{k},numel(other));

        legendLabels{2*k} = sprintf('%s - Best Z (n=%d)',...
            EventNames{k},numel(best));

    end


    %% Formatting

    xline(0,'k:','LineWidth',1);

    xlabel('Peak lag (ms)')
    ylabel('Density')


    if UseOptotaggedOnly

        title(sprintf('%s - Peak lag density (%s limb) - Optotagged Only',...
            behavior,LimbToPlot))

    else

        title(sprintf('%s - Peak lag density (%s limb) - All Neurons',...
            behavior,LimbToPlot))

    end


    legend(h,legendLabels,'Location','best')

    box on

end

%% =======================================================================
% Anticipatory analysis: peak lag relative to locked Right-limb event
%
% A neuron is "locked to a right limb gait event" if it is significant
% (PSTH_onset_sig_by_behavior) on at least one of the Right events (Swing/Stance).
% Its "locked" lag is taken from its single best significant Right event
% (same BestEvent logic used above, restricted to eventIdxRight).
% "Anticipatory" = peak lag occurs BEFORE the event (lag < 0).
% =======================================================================

eventIdxRight   = [1 2];              % Right Swing, Right Stance
EventNamesRight = {'Right Swing','Right Stance'};

fprintf('\n');
fprintf('====================================================\n');
fprintf('ANTICIPATORY ANALYSIS - RIGHT LIMB\n');
fprintf('====================================================\n');

for ib = 1:numel(Behaviors)

    behavior = Behaviors{ib};

    idx = strcmp(AnalysisTable.Behavior,behavior);

    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end

    n = height(T);
    nEvents = numel(eventIdxRight);

    Lag = NaN(n,nEvents);
    Sig = false(n,nEvents);

    for i = 1:n

        lags = T.PSTH_onset_lag_ms_by_behavior{i};
        zs   = T.PSTH_onset_sig_by_behavior{i};

        if isempty(lags) || isempty(zs)
            continue
        end

        Lag(i,:) = lags(eventIdxRight);
        Sig(i,:) = logical(zs(eventIdxRight));

    end


    %% Determine best significant Right event per neuron

    BestEvent = NaN(n,1);

    for i = 1:n

        if ~any(Sig(i,:))
            continue
        end

        z = T.PSTH_onset_score_by_behavior{i};
        z2 = T.PSTH_onset_threshold_by_behavior{i};

        z = z(:,eventIdx);
        z2 = z2(:,eventIdx);

        Z = abs(z(eventIdxRight)) - abs(z2(eventIdxRight));
        Z(~Sig(i,:)) = -Inf;

        [~,BestEvent(i)] = max(Z);

    end


    %% Locked lag = lag at each neuron's best Right event

    lockedIdx = ~isnan(BestEvent);

    nLocked = sum(lockedIdx);

    lockedRows = find(lockedIdx);

    bestLag = NaN(numel(lockedRows),1);

    for j = 1:numel(lockedRows)

        r = lockedRows(j);

        bestLag(j) = Lag(r,BestEvent(r));

    end


    %% Anticipatory = peak before the event (lag < 0)

    isAnticipatory = bestLag < 0;

    nAnticipatory = sum(isAnticipatory);

    pctAnticipatory = 100 * nAnticipatory / nLocked;

    interval_num = numel(find(bestLag >= -350 & bestLag <= -150));

    %% Report

    fprintf('\n--- %s ---\n',behavior);

    fprintf('Neurons locked to a Right gait event: n = %d\n',nLocked);

    fprintf('Anticipatory (peak before event): %.1f%% (n=%d/%d)\n',...
        pctAnticipatory,nAnticipatory,nLocked);

    fprintf('Anticipatory (between -350 & 150): %.1f%% (n=%d/%d)\n',...
        100*interval_num/nLocked,interval_num,nLocked);

end

%% =======================================================================
% Dispersion comparison: Ladder vs Catwalk
%
% Compares spread of "Best Z-score" peak lags between the two behaviors,
% separately for each event.
%
% Tests:
%   - Brown-Forsythe
%   - Fligner-Killeen
%   - IQR ratio and MAD ratio with bootstrap 95% CIs
%
% =======================================================================


%% Collect "Best event" lags per behavior, per event

BestLags = cell(numel(Behaviors),numel(eventIdx));


for ib = 1:numel(Behaviors)

    behavior = Behaviors{ib};

    idx = strcmp(AnalysisTable.Behavior,behavior);

    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end


    n = height(T);
    nEvents = numel(eventIdx);


    Lag = NaN(n,nEvents);
    Sig = false(n,nEvents);


    for i = 1:n

        lags = T.PSTH_onset_lag_ms_by_behavior{i};
        zs   = T.PSTH_onset_sig_by_behavior{i};

        if isempty(lags) || isempty(zs)
            continue
        end

        Lag(i,:) = lags(eventIdx);
        Sig(i,:) = logical(zs(eventIdx));

    end


    %% Determine best event

    BestEvent = NaN(n,1);


    for i = 1:n

        if ~any(Sig(i,:))
            continue
        end


        z = T.PSTH_onset_score_by_behavior{i};
        z2 = T.PSTH_onset_threshold_by_behavior{i};

        z = z(:,eventIdx);
        z2 = z2(:,eventIdx);

        Z = abs(z(:)) - abs(z2(:));
        Z(~Sig(i,:)) = -Inf;

        [~,BestEvent(i)] = max(Z);

        

    end


    %% Create best-event mask

    isBest = false(n,nEvents);


    for i = 1:n

        if ~isnan(BestEvent(i))

            isBest(i,BestEvent(i)) = true;

        end

    end


    %% Store best lags

    for k = 1:nEvents

        best = Lag(isBest(:,k),k);

        BestLags{ib,k} = best(~isnan(best));

    end

end


%% Run dispersion tests per event, comparing behaviors pairwise

fprintf('\n');
fprintf('====================================================\n');

if UseOptotaggedOnly
    fprintf('DISPERSION COMPARISON - OPTOTAGGED ONLY\n');
else
    fprintf('DISPERSION COMPARISON - ALL NEURONS\n');
end

fprintf('%s vs %s\n',Behaviors{1},Behaviors{2});
fprintf('====================================================\n');


nBoot = 2000;


for k = 1:numel(eventIdx)

    g1 = BestLags{1,k};
    g2 = BestLags{2,k};


    fprintf('\n--- %s ---\n',EventNames{k});

    fprintf('%s: n=%d | %s: n=%d\n',...
        Behaviors{1},numel(g1),...
        Behaviors{2},numel(g2));


    if numel(g1) < 4 || numel(g2) < 4

        fprintf(['Too few observations for reliable dispersion ',...
            'testing (need >=4/group). Skipping.\n']);

        continue

    end


    %% Brown-Forsythe
    % Levene test centered on the median

    allData  = [g1(:); g2(:)];

    allGroup = [ones(numel(g1),1); ...
        2*ones(numel(g2),1)];


    [p_bf, stats_bf] = vartestn(...
        allData,...
        allGroup,...
        'TestType','BrownForsythe',...
        'Display','off');


    fprintf('Brown-Forsythe:  F(%d,%d) = %.3f, p = %.4f\n',...
        stats_bf.df(1),...
        stats_bf.df(2),...
        stats_bf.fstat,...
        p_bf);


    %% Fligner-Killeen

    [p_fk, stat_fk] = flignerKilleenTest({g1,g2});


    fprintf('Fligner-Killeen: chi2(1) = %.3f, p = %.4f\n',...
        stat_fk,...
        p_fk);


    %% Effect sizes
    % IQR ratio and MAD ratio
    % Ladder / Catwalk

    iqrRatio = iqr(g1) / iqr(g2);

    madRatio = mad(g1,1) / mad(g2,1);


    %% Bootstrap confidence intervals

    ci_iqr = bootRatioCI(...
        g1,...
        g2,...
        @iqr,...
        nBoot);


    ci_mad = bootRatioCI(...
        g1,...
        g2,...
        @(x) mad(x,1),...
        nBoot);


    fprintf('IQR ratio (%s/%s):  %.3f  [95%% CI %.3f, %.3f]\n',...
        Behaviors{1},...
        Behaviors{2},...
        iqrRatio,...
        ci_iqr(1),...
        ci_iqr(2));


    fprintf('MAD ratio (%s/%s):  %.3f  [95%% CI %.3f, %.3f]\n',...
        Behaviors{1},...
        Behaviors{2},...
        madRatio,...
        ci_mad(1),...
        ci_mad(2));

end

%% Peak-Lag Summary Across All Clusters for all sig events



%% Plot each behavior separately

for ib = 1:numel(Behaviors)

    behavior = Behaviors{ib};

    idx = strcmp(AnalysisTable.Behavior,behavior);

    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end


    % Sort rows

    if ismember('Recording',T.Properties.VariableNames)

        T = sortrows(T,{'Recording','Cluster_ID'});

    else

        T = sortrows(T,'Cluster_ID');

    end


    figure('Color','w');
    hold on

    plotRow = 0;
    ylabels = {};


    %% Loop through clusters

    for i = 1:height(T)

        lags = T.PSTH_onset_lag_ms_by_behavior{i};
        sig  = T.PSTH_onset_sig_by_behavior{i};

        if isempty(lags) || isempty(sig)
            continue
        end


        % Keep selected events only

        lags = lags(eventIdx);
        sig  = logical(sig(eventIdx));


        % Remove non-significant events

        lags(~sig) = NaN;

        valid = ~isnan(lags);


        % Skip clusters with no significant events

        if ~any(valid)
            continue
        end


        plotRow = plotRow + 1;


        %% Label

        if ismember('Recording',T.Properties.VariableNames)

            ylabels{plotRow} = sprintf('R%d-C%d',...
                T.Recording(i),...
                T.Cluster_ID(i));

        else

            ylabels{plotRow} = sprintf('%d',...
                T.Cluster_ID(i));

        end


        %% Connector

        if nnz(valid) >= 2

            plot([min(lags(valid)) max(lags(valid))],...
                [plotRow plotRow],...
                '-',...
                'Color',[0.7 0.7 0.7],...
                'LineWidth',0.8);

        end


        %% Plot dots

        for e = 1:length(eventIdx)

            if valid(e)

                plot(lags(e),plotRow,'o',...
                    'MarkerEdgeColor',Coll(e,:),...
                    'MarkerFaceColor',Coll(e,:),...
                    'MarkerSize',5,...
                    'LineWidth',1);

            end

        end

    end


    %% Formatting

    xline(0,'k:','LineWidth',1);
    xlim([-400 400]);

    xlabel('Peak lag (ms)')
    ylabel('Recording - Cluster')

    if UseOptotaggedOnly

        title(sprintf('%s - Significant Peak Lags (%s limb) - Optotagged Only',...
            behavior,LimbToPlot))

    else

        title(sprintf('%s - Significant Peak Lags (%s limb) - All Neurons',...
            behavior,LimbToPlot))

    end

    xlim([-400 400])

    ylim([0.5 plotRow+0.5])

    yticks(1:plotRow)

    yticklabels(ylabels)

    box on


    %% Legend

    h = gobjects(length(eventIdx),1);

    for e = 1:length(eventIdx)

        h(e) = plot(NaN,NaN,'o',...
            'MarkerEdgeColor',Coll(e,:),...
            'MarkerFaceColor',Coll(e,:),...
            'MarkerSize',5,...
            'LineWidth',1);

    end

    legend(h,EventNames,'Location','southeast')

end


%% =======================================================================
% Density of significant peak lags
% Solid = Best Z-score event
% Dashed = Other significant events
% One figure per behavior (Ladder / Catwalk)
% =======================================================================


for ib = 1:numel(Behaviors)

    behavior = Behaviors{ib};

    idx = strcmp(AnalysisTable.Behavior,behavior);

    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end


    n = height(T);
    nEvents = numel(eventIdx);


    %% Extract lags and significance

    Lag = NaN(n,nEvents);
    Sig = false(n,nEvents);


    for i = 1:n

        lags = T.PSTH_onset_lag_ms_by_behavior{i};
        zs   = T.PSTH_onset_sig_by_behavior{i};

        if isempty(lags) || isempty(zs)
            continue
        end

        Lag(i,:) = lags(eventIdx);
        Sig(i,:) = logical(zs(eventIdx));

    end


    %% Determine best significant event

    BestEvent = NaN(n,1);


    for i = 1:n

        if ~any(Sig(i,:))
            continue
        end

        z = T.PSTH_onset_score_by_behavior{i};
        z2 = T.PSTH_onset_threshold_by_behavior{i};

        z = z(:,eventIdx);
        z2 = z2(:,eventIdx);

        z = abs(z(eventIdxRight)) - abs(z2(eventIdxRight));

        z(~Sig(i,:)) = -Inf;

        [~,BestEvent(i)] = max(z);

    end


    %% Locked lag = lag at each neuron's best Right event
    isBest = false(n,nEvents);


    for i = 1:n

        if ~isnan(BestEvent(i))

            isBest(i,BestEvent(i)) = true;

        end

    end


    isOther = Sig & ~isBest;


    %% Common x-axis

    allLags = Lag(Sig);

    allLags = allLags(~isnan(allLags));


    if numel(allLags) < 2
        continue
    end


    x = -400:1:400;


    %% Plot

    figure('Color','w');
    hold on


    h = gobjects(2*nEvents,1);
    legendLabels = cell(2*nEvents,1);


    for k = 1:nEvents

        best = Lag(isBest(:,k),k);
        other = Lag(isOther(:,k),k);

        best = best(~isnan(best));
        other = other(~isnan(other));


        %% Other significant (dashed)

        if numel(other) > 1

            f = ksdensity(other,x,'Bandwidth',25);

            fprintf('Density integral = %.3f\n', ...
                sum(f)*(x(2)-x(1)));

            h(2*k-1) = plot(x,f,...
                '--',...
                'Color',Coll(k,:),...
                'LineWidth',2);

        else

            h(2*k-1) = plot(NaN,NaN,...
                '--',...
                'Color',Coll(k,:),...
                'LineWidth',2);

        end


        %% Best event (solid)

        if numel(best) > 1

            f = ksdensity(best,x,'Bandwidth',25);

            fprintf('Density integral = %.3f\n', ...
                sum(f)*(x(2)-x(1)));

            h(2*k) = plot(x,f,...
                '-',...
                'Color',Coll(k,:),...
                'LineWidth',2.5);

        else

            h(2*k) = plot(NaN,NaN,...
                '-',...
                'Color',Coll(k,:),...
                'LineWidth',2.5);

        end


        legendLabels{2*k-1} = sprintf('%s - Other sig (n=%d)',...
            EventNames{k},numel(other));

        legendLabels{2*k} = sprintf('%s - Best Z (n=%d)',...
            EventNames{k},numel(best));

    end


    %% Formatting

    xline(0,'k:','LineWidth',1);
    xlim([-400 400]);

    xlabel('Peak lag (ms)')
    ylabel('Density')


    if UseOptotaggedOnly

        title(sprintf('%s - Peak lag density (%s limb) - Optotagged Only',...
            behavior,LimbToPlot))

    else

        title(sprintf('%s - Peak lag density (%s limb) - All Neurons',...
            behavior,LimbToPlot))

    end


    legend(h,legendLabels,'Location','best')

    box on

end

%% =======================================================================
% Anticipatory analysis: peak lag relative to locked Right-limb event
%
% A neuron is "locked to a right limb gait event" if it is significant
% (PSTH_onset_sig_by_behavior) on at least one of the Right events (Swing/Stance).
% Its "locked" lag is taken from its single best significant Right event
% (same BestEvent logic used above, restricted to eventIdxRight).
% "Anticipatory" = peak lag occurs BEFORE the event (lag < 0).
% =======================================================================

eventIdxRight   = [1 2];              % Right Swing, Right Stance
EventNamesRight = {'Right Swing','Right Stance'};

fprintf('\n');
fprintf('====================================================\n');
fprintf('ANTICIPATORY ANALYSIS - RIGHT LIMB\n');
fprintf('====================================================\n');

for ib = 1:numel(Behaviors)

    behavior = Behaviors{ib};

    idx = strcmp(AnalysisTable.Behavior,behavior);

    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end

    n = height(T);
    nEvents = numel(eventIdxRight);

    Lag = NaN(n,nEvents);
    Sig = false(n,nEvents);

    for i = 1:n

        lags = T.PSTH_onset_lag_ms_by_behavior{i};
        zs   = T.PSTH_onset_sig_by_behavior{i};

        if isempty(lags) || isempty(zs)
            continue
        end

        Lag(i,:) = lags(eventIdxRight);
        Sig(i,:) = logical(zs(eventIdxRight));

    end


    %% Determine best significant Right event per neuron

    BestEvent = NaN(n,1);

    for i = 1:n

        if ~any(Sig(i,:))
            continue
        end

        z = T.PSTH_onset_score_by_behavior{i};
        z2 = T.PSTH_onset_threshold_by_behavior{i};

        z = z(:,eventIdx);
        z2 = z2(:,eventIdx);

        z = abs(z(eventIdxRight)) - abs(z2(eventIdxRight));

        z(~Sig(i,:)) = -Inf;

        [~,BestEvent(i)] = max(z);

    end


    %% Locked lag = lag at each neuron's best Right event

    lockedIdx = ~isnan(BestEvent);

    nLocked = sum(lockedIdx);

    lockedRows = find(lockedIdx);

    bestLag = NaN(numel(lockedRows),1);

    for j = 1:numel(lockedRows)

        r = lockedRows(j);

        bestLag(j) = Lag(r,BestEvent(r));

    end


    %% Anticipatory = peak before the event (lag < 0)

    isAnticipatory = bestLag < 0;

    nAnticipatory = sum(isAnticipatory);

    pctAnticipatory = 100 * nAnticipatory / nLocked;

    interval_num = numel(find(bestLag >= -350 & bestLag <= -150));

    %% Report

    fprintf('\n--- %s ---\n',behavior);

    fprintf('Neurons locked to a Right gait event: n = %d\n',nLocked);

    fprintf('Anticipatory (peak before event): %.1f%% (n=%d/%d)\n',...
        pctAnticipatory,nAnticipatory,nLocked);

    fprintf('Anticipatory (between -350 & 150): %.1f%% (n=%d/%d)\n',...
        100*interval_num/nLocked,interval_num,nLocked);

end

%% =======================================================================
% Dispersion comparison: Ladder vs Catwalk
%
% Compares spread of "Best Z-score" peak lags between the two behaviors,
% separately for each event.
%
% Tests:
%   - Brown-Forsythe
%   - Fligner-Killeen
%   - IQR ratio and MAD ratio with bootstrap 95% CIs
%
% =======================================================================


%% Collect "Best event" lags per behavior, per event

BestLags = cell(numel(Behaviors),numel(eventIdx));


for ib = 1:numel(Behaviors)

    behavior = Behaviors{ib};

    idx = strcmp(AnalysisTable.Behavior,behavior);

    T = AnalysisTable(idx,:);

    if isempty(T)
        continue
    end


    n = height(T);
    nEvents = numel(eventIdx);


    Lag = NaN(n,nEvents);
    Sig = false(n,nEvents);


    for i = 1:n

        lags = T.PSTH_onset_lag_ms_by_behavior{i};
        zs   = T.PSTH_onset_sig_by_behavior{i};

        if isempty(lags) || isempty(zs)
            continue
        end

        Lag(i,:) = lags(eventIdx);
        Sig(i,:) = logical(zs(eventIdx));

    end


    %% Determine best event

    BestEvent = NaN(n,1);


    for i = 1:n

        if ~any(Sig(i,:))
            continue
        end

        z = T.PSTH_onset_score_by_behavior{i};
        z2 = T.PSTH_onset_threshold_by_behavior{i};

        z = z(:,eventIdx);
        z2 = z2(:,eventIdx);

        Z = abs(z(:)) - abs(z2(:));

        Z(~Sig(i,:)) = -Inf;

        [~,BestEvent(i)] = max(Z);

    end


    %% Create best-event mask

    isBest = false(n,nEvents);


    for i = 1:n

        if ~isnan(BestEvent(i))

            isBest(i,BestEvent(i)) = true;

        end

    end


    %% Store best lags

    for k = 1:nEvents

        best = Lag(isBest(:,k),k);

        BestLags{ib,k} = best(~isnan(best));

    end

end


%% Run dispersion tests per event, comparing behaviors pairwise

fprintf('\n');
fprintf('====================================================\n');

if UseOptotaggedOnly
    fprintf('DISPERSION COMPARISON - OPTOTAGGED ONLY\n');
else
    fprintf('DISPERSION COMPARISON - ALL NEURONS\n');
end

fprintf('%s vs %s\n',Behaviors{1},Behaviors{2});
fprintf('====================================================\n');


nBoot = 2000;


for k = 1:numel(eventIdx)

    g1 = BestLags{1,k};
    g2 = BestLags{2,k};


    fprintf('\n--- %s ---\n',EventNames{k});

    fprintf('%s: n=%d | %s: n=%d\n',...
        Behaviors{1},numel(g1),...
        Behaviors{2},numel(g2));


    if numel(g1) < 4 || numel(g2) < 4

        fprintf(['Too few observations for reliable dispersion ',...
            'testing (need >=4/group). Skipping.\n']);

        continue

    end


    %% Brown-Forsythe
    % Levene test centered on the median

    allData  = [g1(:); g2(:)];

    allGroup = [ones(numel(g1),1); ...
        2*ones(numel(g2),1)];


    [p_bf, stats_bf] = vartestn(...
        allData,...
        allGroup,...
        'TestType','BrownForsythe',...
        'Display','off');


    fprintf('Brown-Forsythe:  F(%d,%d) = %.3f, p = %.4f\n',...
        stats_bf.df(1),...
        stats_bf.df(2),...
        stats_bf.fstat,...
        p_bf);


    %% Fligner-Killeen

    [p_fk, stat_fk] = flignerKilleenTest({g1,g2});


    fprintf('Fligner-Killeen: chi2(1) = %.3f, p = %.4f\n',...
        stat_fk,...
        p_fk);


    %% Effect sizes
    % IQR ratio and MAD ratio
    % Ladder / Catwalk

    iqrRatio = iqr(g1) / iqr(g2);

    madRatio = mad(g1,1) / mad(g2,1);


    %% Bootstrap confidence intervals

    ci_iqr = bootRatioCI(...
        g1,...
        g2,...
        @iqr,...
        nBoot);


    ci_mad = bootRatioCI(...
        g1,...
        g2,...
        @(x) mad(x,1),...
        nBoot);


    fprintf('IQR ratio (%s/%s):  %.3f  [95%% CI %.3f, %.3f]\n',...
        Behaviors{1},...
        Behaviors{2},...
        iqrRatio,...
        ci_iqr(1),...
        ci_iqr(2));


    fprintf('MAD ratio (%s/%s):  %.3f  [95%% CI %.3f, %.3f]\n',...
        Behaviors{1},...
        Behaviors{2},...
        madRatio,...
        ci_mad(1),...
        ci_mad(2));

end


%% =======================================================================
% Local function:
% Plot event-level means and SEMs for a lag-versus-value summary.
% Circle area is proportional to the fraction of plotted observations.
% =======================================================================


function plotSummaryPanel(ax,sigData,valueField,EventColors,eventIdx)

hold(ax,'on');

allLags = [sigData.BestLag]';
allValues = [sigData.(valueField)]';
totalCount = numel(allLags);

meanLags = NaN(numel(eventIdx),1);
meanValues = NaN(numel(eventIdx),1);
semLags = zeros(numel(eventIdx),1);
semValues = zeros(numel(eventIdx),1);
counts = zeros(numel(eventIdx),1);

for e = 1:numel(eventIdx)

    eventMask = [sigData.Event]' == eventIdx(e);
    lagValues = allLags(eventMask);
    valueValues = allValues(eventMask);
    valid = isfinite(lagValues) & isfinite(valueValues);

    lagValues = lagValues(valid);
    valueValues = valueValues(valid);
    counts(e) = numel(lagValues);

    if counts(e) == 0
        continue
    end

    meanLags(e) = mean(lagValues);
    meanValues(e) = mean(valueValues);

    if counts(e) > 1
        semLags(e) = std(lagValues,0) / sqrt(counts(e));
        semValues(e) = std(valueValues,0) / sqrt(counts(e));
    end

end

validEvents = counts > 0;

for e = find(validEvents)'

    color = EventColors(eventIdx(e),:);

    errorbar(ax,meanLags(e),meanValues(e),semValues(e),...
        semValues(e),semLags(e),semLags(e),...
        'LineStyle','none',...
        'Color',color,...
        'LineWidth',1);

    scatter(ax,meanLags(e),meanValues(e),...
        1800 * counts(e) / totalCount,...
        'MarkerFaceColor',color,...
        'MarkerEdgeColor',color,...
        'MarkerFaceAlpha',0.35,...
        'LineWidth',1);

end

if any(validEvents)
    yRange = [meanValues(validEvents) - semValues(validEvents); ...
        meanValues(validEvents) + semValues(validEvents)];

    yLimits = localPaddedLimits(yRange(:));

    ylim(ax,yLimits);
end

xline(ax,0,'k:','LineWidth',1);
xlim(ax,[-400 400]);

set(ax,'Color','w','Box','on','Layer','top',...
    'FontSize',8);

end


function limits = localPaddedLimits(values)

values = values(isfinite(values));
minimum = min(values);
maximum = max(values);
padding = 0.15 * max(maximum - minimum,1);

if minimum == maximum
    padding = max(abs(minimum)*0.15,1);
end

limits = [minimum-padding maximum+padding];

end


%% =======================================================================
% Local function:
% Bootstrap CI for a ratio of a statistic between two
% independent, unequal-length groups.
%
% Resamples each group separately with replacement,
% computes the ratio each time,
% and takes the percentile CI.
% =======================================================================


function ci = bootRatioCI(g1,g2,statfun,nBoot,alpha)

if nargin < 5
    alpha = 0.05;
end


g1 = g1(:);
g2 = g2(:);


n1 = numel(g1);
n2 = numel(g2);


ratios = NaN(nBoot,1);


for b = 1:nBoot

    s1 = g1(randi(n1,n1,1));

    s2 = g2(randi(n2,n2,1));


    d2 = statfun(s2);


    if d2 == 0
        continue
    end


    ratios(b) = statfun(s1) / d2;

end


ratios = ratios(~isnan(ratios));


ci = prctile(...
    ratios,...
    [100*alpha/2,...
    100*(1-alpha/2)]);


ci = ci(:)';

end


%% =======================================================================
% Local function:
% Fligner-Killeen test
%
% Fully non-parametric rank-based test of equal dispersion.
% =======================================================================


function [pval,stat] = flignerKilleenTest(groups)

k = numel(groups);


allData = [];

allGroupIdx = [];


for i = 1:k

    g = groups{i}(:);

    allData = [allData; g]; %#ok<AGROW>

    allGroupIdx = [allGroupIdx; ...
        i*ones(numel(g),1)]; %#ok<AGROW>

end


N = numel(allData);


%% Center each group on its own median
% Then take absolute value

centered = allData;


for i = 1:k

    idx = allGroupIdx == i;

    centered(idx) = ...
        abs(allData(idx) - median(allData(idx)));

end


%% Rank the absolute centered values

% Average rank for ties

R = tiedrank(centered);


%% Fligner-Killeen normal scores

A = norminv(...
    0.5 + R./(2*(N+1)));


Abar = mean(A);

v = var(A,1);


%% Test statistic

stat = 0;


for i = 1:k

    idx = allGroupIdx == i;

    ni = sum(idx);

    Ai_mean = mean(A(idx));

    stat = stat + ...
        ni * (Ai_mean - Abar)^2;

end


stat = stat / v;


%% p-value

pval = 1 - chi2cdf(stat,k-1);

end
%% ==========================================================
% LOAD TABLE
%% ==========================================================

% Replace this with the actual table variable name if needed
% Keep the Catwalk and Ladder rows, whatever the table's size or row order
T_full = No_SS_Cluster_ID_Table(ismember(string(No_SS_Cluster_ID_Table.Behavior), ["Catwalk","Ladder"]), :);

%% ==========================================================
% CATWALK / LADDER LABEL FROM THE BEHAVIOR COLUMN
% (not from row position, so the table can have any number of rows
% and any order)
%% ==========================================================
T_full.RowType = string(T_full.Behavior);

%% ==========================================================
% CHOOSE WHICH BEHAVIOR TYPE TO ANALYZE
% Options: "Catwalk", "Ladder", "Both"
%% ==========================================================
FILTER_MODE = "Both";

switch FILTER_MODE
    case "Catwalk"
        T = T_full(T_full.RowType == "Catwalk", :);
    case "Ladder"
        T = T_full(T_full.RowType == "Ladder", :);
    case "Both"
        T = T_full;
    otherwise
        error('FILTER_MODE must be "Catwalk", "Ladder", or "Both"');
end

%% ==========================================================
% GROUP BY MOUSE + RECORDING + BEHAVIOR
%% ==========================================================
G = findgroups(T.Mouse,T.Recording, T.Behavior);

mouseID     = splitapply(@(x)x(1), T.Mouse,     G);
recordingID = splitapply(@(x)x(1), T.Recording, G);
behaviorID  = splitapply(@(x)x(1), T.Behavior,  G);
typeID      = splitapply(@(x)x(1), T.RowType,   G);

nRec = max(G);

%% ==========================================================
% TOTAL NUMBER OF NEURONS / RECORDING
%% ==========================================================
nNeurons = splitapply(@numel,T.Cluster_ID,G);

%% ==========================================================
% EVENT LOCKED NEURONS
% ZscoreSig is a vector, count neuron if ANY element == 1
%% ==========================================================
eventLocked = splitapply( ...
    @(x) sum(cellfun(@(y) any(y==1),x)), ...
    T.PSTH_onset_sig_by_behavior,G);

eventFrac = eventLocked ./ nNeurons;

%% ==========================================================
% EVENT LOCKED NEURONS PLS
% PLS_normal_sig_by_behavior is a vector, count neuron if ANY element == 1
%% ==========================================================
eventLockedPLS = splitapply( ...
    @(sig, ev) sum(cellfun(@(y) any(y==1), sig)), ...
    T.PLS2_onset_sig_by_behavior,...
    G);

eventFracPLS = eventLockedPLS ./ nNeurons;

%% ==========================================================
% MEAN NUMBER OF RIGHT STEPS PER RECORDING
%% ==========================================================
rightSteps = cellfun(@(x) x(1), T.numStep);

meanRightSteps = splitapply(@mean, rightSteps, G);

%% ==========================================================
% PHASE LOCKED NEURONS
% criterion: Phaselock_metricP < 0.05
%% ==========================================================
phaseLocked = splitapply( ...
    @(x) sum(x<0.05,'omitnan'), ...
    T.Phaselock_metricP,G);

phaseFrac = phaseLocked ./ nNeurons;

%% ==========================================================
% MEAN PROBE COORDINATES
%% ==========================================================
Z  = splitapply(@mean,cellfun(@(c)c(1),T.Coordinates),G);
ML = splitapply(@mean,cellfun(@(c)c(2),T.Coordinates),G);
AP = splitapply(@mean,cellfun(@(c)c(3),T.Coordinates),G);

%% ==========================================================
% SUMMARY TABLE
%% ==========================================================
Summary = table(mouseID, ...
                recordingID, ...
                behaviorID, ...
                typeID, ...
                meanRightSteps,...
                nNeurons, ...
                eventLocked, ...
                eventLockedPLS, ...
                phaseLocked, ...
                eventFrac, ...
                eventFracPLS, ...
                phaseFrac, ...
                Z, ML, AP);

disp(Summary)

%% Remove mouse 8518 for probe position analyses
keep = string(Summary.mouseID) ~= "8518";

eventFrac_pos     = Summary.eventFrac(keep);
eventFracPLS_pos  = Summary.eventFracPLS(keep);
phaseFrac_pos     = Summary.phaseFrac(keep);
nNeurons_pos      = Summary.nNeurons(keep);
eventLocked_pos   = Summary.eventLocked(keep);

Z_pos  = Summary.Z(keep);
ML_pos = Summary.ML(keep);
AP_pos = Summary.AP(keep);

mouse_pos = Summary.mouseID(keep);
type_pos  = Summary.typeID(keep);

% Combined label for plotting: "mouseID (Catwalk/Ladder)"
mouseLabel = string(mouse_pos) + " (" + string(type_pos) + ")";

% Same label but for the FULL (unfiltered by 8518) set, since the
% "vs total neurons" plots below use nNeurons/eventLocked/eventLockedPLS
% which are not restricted by the `keep` mask
mouseLabel_all = string(Summary.mouseID) + " (" + string(Summary.typeID) + ")";

%% ==========================================================
% CORRELATIONS
%% ==========================================================
vars = [eventFrac_pos,...
        phaseFrac_pos,...
        Z_pos,...
        ML_pos,...
        AP_pos];

varNames = {'EventFrac','PhaseFrac','Z','ML','AP'};

[rho,pval] = corr(vars,...
    'Type','Spearman',...
    'Rows','complete');

figure
imagesc(rho)
axis square
colormap(parula)
colorbar
caxis([-1 1])

xticks(1:length(varNames))
yticks(1:length(varNames))
xticklabels(varNames)
yticklabels(varNames)

for i=1:size(rho,1)
    for j=1:size(rho,2)
        text(j,i,sprintf('%.2f',rho(i,j)),...
            'HorizontalAlignment','center',...
            'Color','w')
    end
end

title(sprintf('Spearman correlation matrix (%s)',FILTER_MODE))

%% ==========================================================
% MERGED EVENT-LOCKED / PROBE-POSITION FIGURE
%% ==========================================================
figure('Color','w','Position',[100 100 1150 360]);

plotX = {nNeurons_pos, AP_pos, ML_pos};
plotY = {eventLocked_pos, eventFrac_pos, eventFrac_pos};
xLabels = {'Total neurons', 'AP', 'ML'};
yLabels = {'Event locked neurons', 'Event fraction', 'Event fraction'};

% Dark/light magenta matches the two recording groups in the reference plot.
groupNames = unique(type_pos,'stable');
groupColors = [0.62 0.30 0.55; 0.98 0.45 0.95];
legendHandles = gobjects(numel(groupNames),1);

for panel = 1:3
    subplot(1,3,panel)
    hold on

    for group = 1:numel(groupNames)
        inGroup = type_pos == groupNames(group);
        color = groupColors(min(group,size(groupColors,1)),:);

        legendHandles(group) = scatter(plotX{panel}(inGroup),...
            plotY{panel}(inGroup),45,color,'filled');

        valid = inGroup & isfinite(plotX{panel}) & isfinite(plotY{panel});
        if sum(valid) >= 2 && numel(unique(plotX{panel}(valid))) > 1
            fitCoefficients = polyfit(plotX{panel}(valid),plotY{panel}(valid),1);
            fitX = linspace(min(plotX{panel}(valid)),max(plotX{panel}(valid)),50);
            plot(fitX,polyval(fitCoefficients,fitX),'Color',color,'LineWidth',1.2);

            [rho,p] = corr(plotX{panel}(valid),plotY{panel}(valid),...
                'Type','Spearman','Rows','complete');
            text(mean(plotX{panel}(valid)),max(plotY{panel}(valid)),...
                sprintf('\\rho = %.2f %s',rho, significanceStars(p)),...
                'Color',color,'HorizontalAlignment','center',...
                'VerticalAlignment','bottom','FontSize',9);
        end
    end

    xlabel(xLabels{panel})
    ylabel(yLabels{panel})
    box off
    set(gca,'TickDir','out')
end

subplot(1,3,3)
legend(legendHandles,cellstr(groupNames),'Location','eastoutside')
sgtitle(sprintf('Event-locked neurons and probe position (%s)',FILTER_MODE))

figure

subplot(1,3,1)
scatter(AP_pos,phaseFrac_pos,180,'filled')
hold on
lsline
[r,p]=corr(AP_pos,phaseFrac_pos,'Type','Spearman');
text(AP_pos,phaseFrac_pos,mouseLabel,'VerticalAlignment','bottom')
xlabel('AP')
ylabel('Phase fraction')
title(sprintf('\\rho=%.2f, p=%.3f',r,p))

subplot(1,3,2)
scatter(ML_pos,phaseFrac_pos,180,'filled')
hold on
lsline
[r,p]=corr(ML_pos,phaseFrac_pos,'Type','Spearman');
text(ML_pos,phaseFrac_pos,mouseLabel,'VerticalAlignment','bottom')
xlabel('ML')
ylabel('Phase fraction')
title(sprintf('\\rho=%.2f, p=%.3f',r,p))

subplot(1,3,3)
scatter(Z_pos,phaseFrac_pos,180,'filled')
hold on
lsline
[r,p]=corr(Z_pos,phaseFrac_pos,'Type','Spearman');
text(Z_pos,phaseFrac_pos,mouseLabel,'VerticalAlignment','bottom')
xlabel('Z')
ylabel('Phase fraction')
title(sprintf('\\rho=%.2f, p=%.3f',r,p))

sgtitle(sprintf('Phase-locked (%s)',FILTER_MODE))

%% ==========================================================
% NUMBER OF STEPS VS EVENT FRACTION PLS
%% ==========================================================
step_pos = meanRightSteps(keep);

[r,p] = corr(step_pos,...
             eventFracPLS_pos,...
             'Type','Spearman');

fprintf('EventFracPLS vs RightSteps (%s): rho = %.3f, p = %.3f\n',FILTER_MODE,r,p);

figure
scatter(step_pos,eventFracPLS_pos,180,'filled')
hold on
lsline
text(step_pos,eventFracPLS_pos,mouseLabel,'VerticalAlignment','bottom')

xlabel('Number of right foot steps')
ylabel('Event fraction PLS')
title(sprintf('\\rho = %.2f, p = %.3f (%s)',r,p,FILTER_MODE))

%% ==========================================================
% SPATIAL ORGANIZATION OF EVENT-LOCKED NEURONS (per recording)
%% ==========================================================
figure
scatter3(AP_pos,...
         ML_pos,...
         Z_pos,...
         300,...
         eventFrac_pos,...
         'filled')

xlabel('AP')
ylabel('ML')
zlabel('Z')

text(AP_pos,...
     ML_pos,...
     Z_pos,...
     mouseLabel)

cb=colorbar;
ylabel(cb,'Event fraction')

title(sprintf('Spatial organization of event-locked neurons (%s)',FILTER_MODE))

view(40,25)
grid on

%% ==========================================================
% PARTIAL CORRELATIONS
%% ==========================================================
[rho_AP,p_AP] = partialcorr(eventFrac_pos,AP_pos,[ML_pos Z_pos],...
                            'Type','Spearman');

[rho_ML,p_ML] = partialcorr(eventFrac_pos,ML_pos,[AP_pos Z_pos],...
                            'Type','Spearman');

[rho_Z,p_Z] = partialcorr(eventFrac_pos,Z_pos,[AP_pos ML_pos],...
                          'Type','Spearman');

%% ==========================================================
% EVENT LOCKED VS TOTAL NEURONS
%% ==========================================================
figure
scatter(nNeurons,eventLocked,120,'filled')
hold on
lsline
text(nNeurons,eventLocked,mouseLabel_all,'VerticalAlignment','bottom')

xlabel('Total neurons')
ylabel('Event locked neurons')
title(sprintf('Event locked vs total neurons (%s)',FILTER_MODE))

[r,p]=corr(nNeurons,eventLocked,...
    'type','Spearman');

text(min(xlim)+1,...
     max(ylim)*0.9,...
     sprintf('\\rho=%.2f, p=%.3f',r,p),...
     'fontsize',12)

%% ==========================================================
% EVENT LOCKED PLS VS TOTAL NEURONS
%% ==========================================================
figure
scatter(nNeurons,eventLockedPLS,120,'filled')
hold on
lsline
text(nNeurons,eventLockedPLS,mouseLabel_all,'VerticalAlignment','bottom')

xlabel('Total neurons')
ylabel('Event locked PLS neurons')
title(sprintf('Event locked PLS vs total neurons (%s)',FILTER_MODE))

[r,p]=corr(nNeurons,eventLockedPLS,...
    'type','Spearman');

text(min(xlim)+1,...
     max(ylim)*0.9,...
     sprintf('\\rho=%.2f, p=%.3f',r,p),...
     'fontsize',12)

%% ==========================================================
% PHASE LOCKED VS TOTAL NEURONS
%% ==========================================================
figure
scatter(nNeurons,phaseLocked,120,'filled')
hold on
lsline

xlabel('Total neurons')
ylabel('Phase locked neurons')
title(sprintf('Phase locked vs total neurons (%s)',FILTER_MODE))

[r,p]=corr(nNeurons,phaseLocked,...
    'type','Spearman');

text(min(xlim)+1,...
     max(ylim)*0.9,...
     sprintf('\\rho=%.2f, p=%.3f',r,p),...
     'fontsize',12)

%% ==========================================================
% INDIVIDUAL NEURON SPATIAL PLOT (event- & phase-locked)
%% ==========================================================
nNeu = height(T);

Z_neu  = cellfun(@(c) c(1), T.Coordinates(1:nNeu));
ML_neu = cellfun(@(c) c(2), T.Coordinates(1:nNeu));
AP_neu = cellfun(@(c) c(3), T.Coordinates(1:nNeu));

isEvent = cellfun(@(y) any(y==1), T.PSTH_onset_sig_by_behavior);
isPhase = T.Phaselock_metricP < 0.05;

% Category index  1=neither  2=event only  3=phase only  4=both
catIdx = ones(nNeu,1);
catIdx(isEvent & ~isPhase) = 2;
catIdx(~isEvent & isPhase) = 3;
catIdx(isEvent &  isPhase) = 4;

colors = [0.6 0.6 0.6;   % neither     - grey
          0.2 0.6 1.0;   % event only  - blue
          1.0 0.5 0.1;   % phase only  - orange
          0.9 0.2 0.2];  % both        - red

labels = {'Neither','Event only','Phase only','Both'};

figure
hold on

for k = 1:4
    sel = catIdx == k;
    scatter3(AP_neu(sel), ML_neu(sel), Z_neu(sel), ...
             60, colors(k,:), 'filled', ...
             'DisplayName', labels{k})
end

xlabel('AP'); ylabel('ML'); zlabel('Z')
title(sprintf('Individual neuron positions (%s)',FILTER_MODE))
legend('Location','bestoutside')
view(40,25)
grid on

function stars = significanceStars(pValue)
if pValue < 0.001
    stars = '***';
elseif pValue < 0.01
    stars = '**';
elseif pValue < 0.05
    stars = '*';
else
    stars = 'ns';
end
end
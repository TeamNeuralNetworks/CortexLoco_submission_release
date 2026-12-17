
function [AlignedSteps, Aligned_X_Steps, AlignedFR, transition_idx,transition_ref, FRmean, Aligned_Y_Steps, eventLagPositions] = FRalignStepsDTW(Steps, Steps_time, X_Steps, Spikesteps, clusters, refStep, Y_Steps, plotPhaseFigures, plotEventLag, eventLagMs)
% ALIGNSTEPSANDCOMPUTEZSCORE Align kinematic steps with DTW and compute Z-scored firing rates
%
%   This function uses Dynamic Time Warping (DTW) to align each kinematic
%   step to a reference step, resamples the steps to a common length,
%   aligns the corresponding binned firing rates, and computes a z-score
%   against a null distribution obtained by circularly shuffling spike data.
%
%   INPUTS:
%       Steps       : Cell array (1 x Nsteps), each cell is a vector
%                     of kinematic values (e.g., limb angle or position).
%       Steps_time  : Cell array (1 x Nsteps), each cell is a time vector
%                     (same length as the corresponding step trace).
%       X_Steps     : Cell array (1 x Nsteps), same size as `Steps`,
%                     for an additional kinematic dimension (e.g., x-position).
%                     This is used only for alignment and not in Z computation.
%       Spikesteps  : Cell array (Nclusters x Nsteps), where each cell contains
%                     a vector of spike timestamps for that cluster and step.
%       clusters    : Vector or cell array of cluster IDs or indices.
%                     Length must match the number of rows in `Spikesteps`.
%       plotEventLag : (Optional) Logical flag; if true, overlay red dots at the
%                     event lag timing on each step (default: false).
%       eventLagMs   : (Optional) Event lag in milliseconds (default: 300).
%                     Ignored if plotEventLag is false.
%   OUTPUTS:
%       AlignedSteps : Matrix (Nsteps x Ntimepoints) of aligned and resampled
%                      kinematic step traces.
%       Z            : Matrix (Nclusters x Ntimepoints) of z-scored mean
%                      firing rate per cluster across the aligned steps.
%   NOTE:
%       - DTW alignment is done with respect to the step whose length is
%         closest to the median step length.
%       - Firing rates are binned using the original step durations, aligned
%         using the DTW path, and then normalized via z-score against shuffled nulls.
%   Author: Charlotte Bichara
%   Created: 27/05/25

if nargin < 8 || isempty(plotPhaseFigures)
    plotPhaseFigures = nargout == 0;
end

if nargin < 9 || isempty(plotEventLag)
    plotEventLag = false;
end

if nargin < 10 || isempty(eventLagMs)
    eventLagMs = 300;
end



numSteps = numel(Steps);
refStep2 =refStep;
refStep = refStep-min(refStep);
refStep = (refStep - min(refStep)) / (max(refStep) - min(refStep));
refStep = resample(refStep, 1, 2);
refLen = length(refStep);


[~,transition_ref] = max(refStep);

AlignedSteps = [];
Aligned_X_Steps = [];
Aligned_Y_Steps = [];
AlignedFR=[];
FRmean=[];


% --- DTW alignment ---
for i = 1:numSteps
    currentStep = Steps{i}-min(Steps{i});
    currentStep_Y = Y_Steps{i}-min(Y_Steps{i});
    currentStep_X = X_Steps{i}-min(X_Steps{i});
    currentStep_X = (currentStep_X - min(currentStep_X)) / (max(currentStep_X) - min(currentStep_X));

    currentTime = Steps_time{i};


    [~, ix, iy] = dtw(currentStep_X, refStep);  % DTW path

    warpedStep = currentStep(ix);
    warpedX = currentStep_X(ix);
    warpedY = currentStep_Y(ix);
    resampledStep = resample(warpedStep, refLen, length(warpedStep));
    resampledX = resample(warpedX, refLen, length(warpedX));
    resampledY = resample(warpedY, refLen, length(warpedY));

    AlignedSteps(i,:) = resampledStep;
    Aligned_X_Steps(i,:) = resampledX;
    Aligned_Y_Steps(i,:) = resampledY;

    % % Spike binning

    tMin = currentTime(1);
    tMax = currentTime(end);
    edges = linspace(tMin, tMax, length(currentStep)+1);

    if ~isempty(Spikesteps)
        for clu = 1:length(clusters)
            spikeTimes = Spikesteps{clu, i};
            binnedFR = histcounts(spikeTimes, edges);  % [1 x len(currentStep)]
            warpedFR = binnedFR(ix);

            alignedFR = NaN(1, refLen);
            for j = 1:refLen
                matchIdx = find(iy == j);
                if ~isempty(matchIdx)
                    alignedFR(j) = mean(warpedFR(matchIdx));
                else
                    alignedFR(j) = 0;
                end
            end

            
            AlignedFR{clu, i} = alignedFR;
        end
    end


end
if ~isempty(Spikesteps)
   % FR en Hz
    refDuration = length(refStep2) / 100;  % en secondes (100 fps)
    binDuration_ref = refDuration / refLen; 
    for clu = 1:length(clusters)
        FRmatrix = cat(1, AlignedFR{clu, :});  % steps x time
        FRmean(clu,:) = mean(FRmatrix, 1);
        FRmean_Hz(clu,:) = FRmean(clu,:) / binDuration_ref;
    end

    
end

% Find Swing Stance transition on warped, resampled array:
[~,transition_idx] = max(mean(Aligned_X_Steps,1));


% --- Plot warped spike raster ---
if ~isempty(Spikesteps) && plotPhaseFigures

    figure('Name','FRalignStepsDTW warped spike raster and PSTH','Color','w');
    nPlotCols = min(8, length(clusters));
    nPlotBlocks = ceil(length(clusters) / nPlotCols);
    tl = tiledlayout(2*nPlotBlocks, nPlotCols, 'TileSpacing','compact', 'Padding','compact');
    title(tl, 'Warped spike raster and PSTH by neuron')

    for clu = 1:length(clusters)
        tileColumn = mod(clu - 1, nPlotCols) + 1;
        tileBlock = floor((clu - 1) / nPlotCols);
        rasterTile = 2*tileBlock*nPlotCols + tileColumn;
        psthTile = rasterTile + nPlotCols;
        clusterLabel = num2str(clusters(clu));

        nexttile(rasterTile)
        hold on;
        
        % Pre-calculate lag positions if needed for uncertainty window overlay
        eventLagPositions = [];
        if plotEventLag
            lagXPositions_all = [];
            lagYPositions_all = [];
            lagXPositions_lower = [];  % -50ms edge (clamped to step)
            lagXPositions_upper = [];  % +50ms edge (clamped to step)
            
            uncertaintyMs = 50;  % ±50ms window
            
            for i = 1:numSteps
                tStart = Steps_time{i}(1);
                tEnd = Steps_time{i}(end);
                stepDuration = tEnd - tStart;
                stancePhase = transition_ref / refLen;
                stanceTime = tStart + stancePhase * stepDuration;
                
                % Center of lag window
                lagTime_center = stanceTime - (eventLagMs / 1000);
                % Edges of uncertainty window (in raw time)
                lagTime_lower = lagTime_center - (uncertaintyMs / 1000);  % earlier edge
                lagTime_upper = lagTime_center + (uncertaintyMs / 1000);  % later edge
                
                % Find which step contains the CENTER lag time
                for j = 1:numSteps
                    tStart_j = Steps_time{j}(1);
                    tEnd_j = Steps_time{j}(end);
                    if lagTime_center >= tStart_j && lagTime_center <= tEnd_j
                        stepDuration_j = tEnd_j - tStart_j;
                        lagPhaseInStep_center = (lagTime_center - tStart_j) / stepDuration_j;
                        lagXPositions_all = [lagXPositions_all, lagPhaseInStep_center];
                        lagYPositions_all = [lagYPositions_all, j];
                        
                        % Map lower edge to this step's phase space, clamp to [0, 1]
                        if lagTime_lower < tStart_j
                            lagPhaseInStep_lower = 0;  % Lower edge before step start
                        else
                            lagPhaseInStep_lower = (lagTime_lower - tStart_j) / stepDuration_j;
                            lagPhaseInStep_lower = min(lagPhaseInStep_lower, 1);  % Clamp to 1 if needed
                        end
                        
                        % Map upper edge to this step's phase space, clamp to [0, 1]
                        if lagTime_upper > tEnd_j
                            lagPhaseInStep_upper = 1;  % Upper edge after step end
                        else
                            lagPhaseInStep_upper = (lagTime_upper - tStart_j) / stepDuration_j;
                            lagPhaseInStep_upper = max(lagPhaseInStep_upper, 0);  % Clamp to 0 if needed
                        end
                        
                        lagXPositions_lower = [lagXPositions_lower, lagPhaseInStep_lower];
                        lagXPositions_upper = [lagXPositions_upper, lagPhaseInStep_upper];
                        break;
                    end
                end
            end
            
            % Store positions in output matrix (step_index, phase_center, phase_lower, phase_upper)
            if ~isempty(lagXPositions_all)
                eventLagPositions = [lagYPositions_all', lagXPositions_all', lagXPositions_lower', lagXPositions_upper'];
            end
        end
        
        % for i = 1:numSteps
        %     % Get warped spike times for this step and cluster
        %     warpedFR = AlignedFR{clu, i};
        %     % Find indices where spikes occurred (non-zero values)
        %     spikeIndices = find(warpedFR > 0);
        %     % Plot each spike as a dot at (warped time, step index)
        %     scatter(spikeIndices/refLen, i*ones(size(spikeIndices)),10, ...
        %          'filled', 'Color', 'k');
        % end
        allX =[];allY=[];allC = [];
        for i = 1:numSteps
            warpedFR = AlignedFR{clu, i};
            spikeIndices = find(warpedFR > 0);

            allX = [allX, spikeIndices/refLen];
            allY = [allY, i*ones(size(spikeIndices))];
            allC = [allC, warpedFR(spikeIndices)];
        end

        scatter(allX, allY, 20, allC, 'filled', ...
            'MarkerFaceAlpha', 0.8, ...
            'MarkerEdgeAlpha', 0.8);

        colormap(flipud(gray))   % darker = higher FR
        colorbar

        % Overlay uncertainty window (±50ms) at the event lag position on each step
        if plotEventLag && ~isempty(eventLagPositions)
            % eventLagPositions columns: [step_index, phase_center, phase_lower, phase_upper]
            for idx = 1:size(eventLagPositions, 1)
                step_idx = eventLagPositions(idx, 1);
                phase_lower = eventLagPositions(idx, 3);
                phase_upper = eventLagPositions(idx, 4);
                phase_center = eventLagPositions(idx, 2);
                
                % Draw shaded window (lighter red background)
                patch([phase_lower phase_upper phase_upper phase_lower], ...
                    [step_idx-0.3 step_idx-0.3 step_idx+0.3 step_idx+0.3], ...
                    'r', 'FaceAlpha', 0.2, 'EdgeColor', 'none');
                
                % Draw center line (darker red)
                plot([phase_center phase_center], [step_idx-0.4 step_idx+0.4], ...
                    'r-', 'LineWidth', 2.5);
                
                % Draw edge markers (small vertical ticks)
                plot([phase_lower phase_lower], [step_idx-0.35 step_idx-0.25], ...
                    'r-', 'LineWidth', 1.5);
                plot([phase_upper phase_upper], [step_idx-0.35 step_idx-0.25], ...
                    'r-', 'LineWidth', 1.5);
            end
        end

        ylim([0 numSteps+1]);
        xlim([0 1]);
        ylabel('Step Index');
        title(sprintf('Neuron %s raster', clusterLabel), 'FontSize', 8)

        nexttile(psthTile); hold on;

        % Z-score PSTH across time
        zPSTH = FRmean_Hz(clu,:);%meanPSTH;%(meanPSTH - mean(meanPSTH)) ./ std(meanPSTH);

        % Time axis (normalized warped time)
        t = (1:refLen) / refLen;
        
        %minmax
        row = zPSTH;
        PSTH_norm(clu,:) = (row - min(row)) / (max(row) - min(row));

        % Plot
        %plot(t, smooth(zPSTH,5), 'k', 'LineWidth', 1.5);
        imagesc(smooth(PSTH_norm(clu,:))')
        %colormap("default")
        %xlim([0 1]);
        xlabel('Normalized warped time');
        ylabel('Hz');%('Z-score');
        title(sprintf('Neuron %s PSTH', clusterLabel), 'FontSize', 8);
    end

    figure('Name','FRalignStepsDTW phase polar plots','Color','w');
    tiledlayout('flow');
    
    for clu = 1:length(clusters)
        nexttile
        ax = polaraxes;
        hold on;
    
        % --- Collect all spike phases across steps ---
        allTheta = [];
        for i = 1:numSteps
            warpedFR = AlignedFR{clu, i};
            spikeIndices = find(warpedFR > 0);
            theta = (spikeIndices / refLen) * 2 * pi;
            allTheta = [allTheta, theta];
        end
    
        % --- One circular shuffle: circshift each step's FR by random amount ---
        allTheta_shuf = [];
        for i = 1:numSteps
            warpedFR = AlignedFR{clu, i};
            shiftAmt = randi(refLen);
            shuffledFR = circshift(warpedFR, shiftAmt);
            spikeIndices = find(shuffledFR > 0);
            theta_shuf = (spikeIndices / refLen) * 2 * pi;
            allTheta_shuf = [allTheta_shuf, theta_shuf];
        end
    
        % --- Radius offsets ---
        r_real = 1.05;   % black points slightly outward
        r_shuf = 0.90;   % grey points slightly inward
    
        % --- Plot shuffled spikes (inner ring, grey) ---
        polarscatter(ax, ...
            allTheta_shuf + 0.03*randn(size(allTheta_shuf)), ...
            r_shuf + 0.03*randn(size(allTheta_shuf)), ...
            15, 'filled', 'MarkerFaceColor', [0.7 0.7 0.7]);
    
        % --- Plot real spikes (outer ring, black) ---
        polarscatter(ax, ...
            allTheta + 0.05*randn(size(allTheta)), ...
            r_real + 0.05*randn(size(allTheta)), ...
            20, 'filled', 'MarkerFaceColor', 'k');
    
        % --- Mean vector (real data) ---
        if ~isempty(allTheta)
            meanVec     = mean(exp(1i * allTheta));
            meanAngle   = angle(meanVec);
            meanLength  = abs(meanVec);   % resultant vector length (0–1)
        else
            meanAngle = 0; meanLength = 0;
        end
    
        % --- Mean vector (shuffle) ---
        if ~isempty(allTheta_shuf)
            meanVec_s   = mean(exp(1i * allTheta_shuf));
            meanAngle_s = angle(meanVec_s);
            meanLength_s = abs(meanVec_s);
        else
            meanAngle_s = 0; meanLength_s = 0;
        end
    
        % --- Draw arrows as lines from centre to tip ---
        % Arrow length scaled so 1.0 = edge of scatter ring (radius 1)
        arrowScale = 1.2;   % makes arrows slightly longer than the dot ring
    
        % Grey arrow (shuffle)
        polarplot(ax, [0, meanAngle_s], [0, meanLength_s * arrowScale], ...
            '-', 'Color', [0.6 0.6 0.6], 'LineWidth', 2.5);
        polarscatter(ax, meanAngle_s, meanLength_s * arrowScale, 80, ...
            'filled', 'MarkerFaceColor', [0.6 0.6 0.6]);   % arrowhead dot
    
        % Black arrow (real data)
        polarplot(ax, [0, meanAngle], [0, meanLength * arrowScale], ...
            'k-', 'LineWidth', 2.5);
        polarscatter(ax, meanAngle, meanLength * arrowScale, 80, ...
            'filled', 'MarkerFaceColor', 'k');
    
        % --- Cosmetics ---
        rlim(ax, [0 1.5]);
        rticks(ax, [0 0.5 1.0]);
        rticklabels(ax, {'', '0.5', '1.0'});
        thetaticks(ax, 0:45:315);
        thetaticklabels(ax, {'0','0.125','0.25','0.375','0.5','0.625','0.75','0.875'});
        title(ax, sprintf('Cluster %d  |  R=%.2f (data)  %.2f (shuf)', ...
            clusters(clu), meanLength, meanLength_s));
    end
end
end
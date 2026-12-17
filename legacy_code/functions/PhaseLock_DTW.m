
function [phaseLock, phasePval,prefPhase,phaseLock_shuff_distrib] = PhaseLock_DTW( ...
    Steps, Steps_time, X_Steps, Spikesteps, clusters, refStep, randomSeed)

if nargin >= 7 && ~isempty(randomSeed)
    previousRng = rng;
    cleanupObj = onCleanup(@() rng(previousRng));
    rng(randomSeed, 'twister');
end



% supposedly better shuffle (time preserving) more selective

numSteps = numel(Steps);
minStep = 10; % 20 < 23/01/26
% --- Normalize reference step ---
refStep = refStep - min(refStep);
refStep = refStep ./ max(refStep);
refStep = resample(refStep, 1, 2);   % resampled: if too many bins, we might miss existing alignement between steps
refLen  = length(refStep);

nClu = length(clusters);
nShuffle = 2000;

phaseLock = NaN(nClu,1);
phasePval = NaN(nClu,1);
prefPhase = NaN(nClu,1);
phaseLock_shuff_distrib =[];

spikePhases = cell(nClu, numSteps);

% ---------- Precompute DTW paths and normalized steps ----------
DTW_ix = cell(numSteps,1);
DTW_iy = cell(numSteps,1);
Xnorm  = cell(numSteps,1);

for i = 1:numSteps
    x = X_Steps{i} - min(X_Steps{i});
    Xnorm{i} = x ./ max(x);
    [~, DTW_ix{i}, DTW_iy{i}] = dtw(Xnorm{i}, refStep);
end

% ---------- Main loop over clusters ----------
for clu = 1:nClu

    % ---- Extract DTW phases for real spikes ----
    for i = 1:numSteps
        spikes = Spikesteps{clu,i};
        if isempty(spikes), continue; end

        t  = Steps_time{i};
        ix = DTW_ix{i};
        iy = DTW_iy{i};

        phi_i = zeros(numel(spikes),1);
        cnt = 0;

        for s = 1:numel(spikes)
            [~, tIdx] = min(abs(t - spikes(s)));
            wIdx = find(ix == tIdx, 1);
            if ~isempty(wIdx)
                cnt = cnt + 1;
                phi_i(cnt) = iy(wIdx) / refLen;
            end
        end

        if cnt > 0
            spikePhases{clu,i} = phi_i(1:cnt);
        end
    end

    phi_all = vertcat(spikePhases{clu,:});
    if numel(phi_all) < minStep
        continue
    end

    theta = 2*pi*phi_all;

    % ---- Phase-locking strength ----
    R1 = abs(mean(exp(1i*theta)));
    phaseLock(clu) = R1;

    

    % ---------- Time-preserving shuffle ----------
    Rsh1 = NaN(nShuffle,1);

    for k = 1:nShuffle
        phi_sh_all = [];

        for i = 1:numSteps
            spikes = Spikesteps{clu,i};
            

            t0 = Steps_time{i}(1);
            T  = Steps_time{i}(end) - t0;

            shift = rand * T;
            spikes_sh = mod(spikes - t0 + shift, T) + t0;

            t  = Steps_time{i};
            ix = DTW_ix{i};
            iy = DTW_iy{i};

            for s = 1:numel(spikes_sh)
                [~, tIdx] = min(abs(t - spikes_sh(s)));
                wIdx = find(ix == tIdx, 1);
                if ~isempty(wIdx)
                    phi_sh_all(end+1,1) = iy(wIdx) / refLen; %#ok<AGROW>
                end
            end
        end


        th = 2*pi*phi_sh_all;
        % Rsh(k) = max( ...
        %     abs(mean(exp(1i*th))), ...
        %     abs(mean(exp(1i*2*th))) );

        Rsh1(k) = abs(mean(exp(1i*th)));
    end
    
    phaseLock_shuff_distrib = Rsh1;

    phasePval1 = mean(Rsh1 >= R1, 'omitnan');

    %[phasePval(clu),modeIdx] = min([phasePval1,phasePval2]);
    phasePval(clu) = phasePval1;

    %if modeIdx == 1
        % ---- Unimodal ----
        mu = angle(mean(exp(1i*theta)));
        if mu < 0, mu = mu + 2*pi; end
        prefPhase(clu,1) = mu;
        prefPhase(clu,2) = NaN;
    
    % else
    %     % ---- Bimodal ----
    %     mu2 = angle(mean(exp(1i*2*theta)));   % second moment angle
    % 
    %     phi1 = mu2 / 2;
    %     phi2 = phi1 + pi;
    % 
    %     % wrap to [0 2pi)
    %     phi1 = mod(phi1, 2*pi);
    %     phi2 = mod(phi2, 2*pi);
    % 
    %     (clu,1) = phi1;
    %     prefPhase(clu,2) = phi2;
    % end

end
end
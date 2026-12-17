function [Z,nullDistributions] = ZscoreScramble(AlignedFR,clusters,nShuffles,randomSeed)

% Default number of shuffles if not provided
if nargin < 3
    nShuffles = 1000;
end

if nargin >= 4 && ~isempty(randomSeed)
    previousRng = rng;
    cleanupObj = onCleanup(@() rng(previousRng));
    rng(randomSeed, 'twister');
end

% --- Compute Z-score using circular shift shuffling ---
Z = [];nullDistributions=[];
for clu = 1:length(clusters)
    FRmatrix = cat(1, AlignedFR{clu, :});  
    FRmean = mean(FRmatrix, 1);           % mean firing rate across steps
    [nSteps, nBins] = size(FRmatrix);

    nullDist = zeros(nShuffles, nBins);
    for s = 1:nShuffles
        shiftedFR = zeros(size(FRmatrix));
        for step = 1:nSteps
            shift = randi(nBins);
            shiftedFR(step, :) = circshift(FRmatrix(step, :), [0, shift]);
        end
        nullDist(s, :) = mean(shiftedFR, 1);
    end

    Z(clu,:) = (FRmean - mean(nullDist,1)) ./ std(nullDist, [], 1);
    nullDistributions{clu} = nullDist;
end

end

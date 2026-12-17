%% CSP_DEFAULT_DATASET The dataset every demo, test and docstring example uses.
%
%   D = csp_default_dataset()      % 'm0023_s01_runway'
%
% One dataset, named once, so a reader who follows the documentation sees the
% same numbers the documentation quotes. This is the recording the analysis was
% developed against -- the old pipeline's "runway animal 5" -- and it is the
% comfortable case: 21 neurons over 8 trials, enough strides for the phase
% analysis and enough spikes for the PSTH.
%
% Demos default to it rather than to whatever the registry happens to list
% first, which was m0022_s01_runway and is a different recording with different
% numbers.
%
% Author: Charlotte Bichara

function datasetId = csp_default_dataset()
    datasetId = 'm0023_s01_runway';
end

%% CSP_STEP_DURATION_VARIABILITY Pooled, median-centred step durations of one task.
%
%   v = csp_step_duration_variability(durations)
%   v = csp_step_duration_variability(durations, 'min_steps', 4)
%
% DURATIONS is a cell array, one vector of step durations (s) per recording. A
% step is one full step cycle (the legacy step trace of the Dataset). As in the
% original analysis (Step_variability.m, cleanup_v2), recordings with fewer than
% MIN_STEPS steps are left out of the pool, each recording is centred on its own
% median so that between-animal differences in pace do not inflate the spread, and
% the pooled centred values are summarised by SD, MAD and IQR. A Gaussian kernel
% density of the centred values is returned for the figure.
%
% OUTPUT (struct)
%   raw_pooled, centered_pooled   column vectors over the kept recordings
%   per_recording                 cell, centred durations of each recording with
%                                 at least 2 steps (the scatter panel)
%   per_recording_index           index of those recordings in DURATIONS
%   n, mean, sd_raw, sd, mad, iqr summary of the pooled values
%   kde_x, kde_y                  300-point density over the 0.5-99.5 percentile
%
% Author: Charlotte Bichara

function v = csp_step_duration_variability(durations, opts)
    arguments
        durations cell
        opts.min_steps (1,1) double = 4  % recordings with fewer steps are not pooled
    end

    %% pool the recordings with enough steps, centred on their own median
    rawPooled = [];
    centeredPooled = [];
    for r = 1:numel(durations)
        d = durations{r}(:);
        if numel(d) >= opts.min_steps
            rawPooled = [rawPooled; d]; %#ok<AGROW>
            centeredPooled = [centeredPooled; d - median(d)]; %#ok<AGROW>
        end
    end

    %% per-recording centred values for the scatter (2 steps are enough to centre)
    perRecording = {};
    perIndex = [];
    for r = 1:numel(durations)
        d = durations{r}(:);
        if numel(d) >= 2
            perRecording{end+1} = d - median(d); %#ok<AGROW>
            perIndex(end+1) = r; %#ok<AGROW>
        end
    end

    %% summary statistics of the pooled values
    v = struct('raw_pooled', rawPooled, 'centered_pooled', centeredPooled, ...
        'per_recording', {perRecording}, 'per_recording_index', perIndex, ...
        'n', numel(centeredPooled), 'mean', mean(rawPooled), ...
        'sd_raw', std(rawPooled), 'sd', std(centeredPooled), ...
        'mad', mad(centeredPooled, 1), 'iqr', iqr(centeredPooled));

    %% kernel density over the central 99% of the centred values
    lo = prctile(centeredPooled, 0.5);
    hi = prctile(centeredPooled, 99.5);
    v.kde_x = linspace(lo, hi, 300);
    v.kde_y = ksdensity(centeredPooled, v.kde_x);
end

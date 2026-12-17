%% CSP_KINEMATIC_STEP_EXAMPLES Rank every (dataset, neuron, behaviour) pair by real-vs-predicted step correlation; pick one clean example of each story.
%
%   [examples, groupStats] = csp_kinematic_step_examples(T)
%   [examples, groupStats] = csp_kinematic_step_examples(T, 'min_n_steps', 10)
%
% T is csp_kinematic_step_amplitude's pooled output (one row per dataset_id x
% cluster_id x behaviour x step). This computes one Pearson correlation per
% (dataset_id, cluster_id, behaviour) group between real_amplitude and
% predicted_amplitude across its steps, plus how much the predicted amplitude
% itself varies relative to the real one (pred_rel_var), then selects:
%
%   'good'    among pairs that clear 'min_ev', are significantly positively
%             correlated (p < alpha), and whose predicted amplitude visibly
%             moves rather than sitting flat (pred_rel_var >= min_pred_rel_var),
%             the strongest correlation within a REPRESENTATIVE EV band (the
%             candidate pool's own interquartile range) -- a typical confident
%             pair whose predictions visibly track real step-to-step
%             variation, not a cherry-picked single best-r outlier.
%   'rhythm'  among pairs that clear 'min_ev' (so the PLS2 model itself is
%             confident) but whose correlation is clearly NOT significant
%             (p > 0.3), the highest EV within that same candidate pool's
%             representative EV band -- a convincing but typical case of
%             "confident model, no real step-to-step tracking", i.e. an
%             apparent kinematic tuning that is plausibly just rhythm.
%
% The representative-EV band exists because, without it, both picks default
% to whichever single pair is most extreme (highest r, highest EV) across the
% whole dataset sweep -- often an outlier that isn't a fair illustration of
% what "confident" typically looks like, and that varies unpredictably from
% run to run. Restricting to the pool's own IQR before ranking keeps the pick
% representative while still requiring it be the strongest example within
% that band. The pred_rel_var floor on the 'good' pick exists because a
% Pearson correlation over a handful of steps can come out nominally
% significant even when the predicted amplitude barely moves -- that pair
% would look flat next to the real trace despite passing the p-value test.
% 'rhythm' pairs are deliberately flat by definition (that's the whole story),
% so no such floor applies there.
%
% Both selections require at least 'min_n_steps' steps, so the correlation
% behind the pick is not itself just noise from a handful of points.
%
% OPTIONS
%   'min_n_steps'      minimum steps a group needs to be a candidate (default 8)
%   'min_ev'           minimum held-out EV (fraction) to be a candidate (default 0.15)
%   'alpha'            significance threshold for the 'good' pick (default 0.05)
%   'min_pred_rel_var' minimum ratio of std(predicted_amplitude) to
%                       std(real_amplitude) within a group for the 'good' pick,
%                       below which the predicted trace reads as flat even if
%                       "significant" (default 0.15)
%
% OUTPUT
%   examples    2-row table (rows 'good', 'rhythm'; empty for a story with no
%               eligible candidate), columns: label, dataset_id, cluster_id,
%               behaviour, ev, n_steps, r, p_value, pred_rel_var
%   groupStats  every group's stats, same columns minus label -- useful for
%               csp_fig_kinematic_step_stats's population view
%
% Author: Antoine Valera

function [examples, groupStats] = csp_kinematic_step_examples(T, varargin)
    arguments
        T table
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('min_n_steps', 8, 'min_ev', 0.15, 'alpha', 0.05, ...
        'min_pred_rel_var', 0.15), 'csp_kinematic_step_examples', varargin);

    [groupIdx, datasetKey, clusterKey, behKey] = findgroups(T.dataset_id, T.cluster_id, T.behaviour);
    nGroups = max(groupIdx);
    ev = splitapply(@mean, T.ev, groupIdx);
    % Report the number of *paired* amplitudes.  This is exactly the sample
    % size supplied to corr below; counting finite real amplitudes alone could
    % otherwise overstate n when a held-out prediction is unavailable.
    n = splitapply(@(real, pred) nnz(isfinite(real) & isfinite(pred)), ...
        T.real_amplitude, T.predicted_amplitude, groupIdx);
    r = nan(nGroups, 1);
    p = nan(nGroups, 1);
    predRelVar = nan(nGroups, 1);
    for g = 1:nGroups
        inG = groupIdx == g;
        real = T.real_amplitude(inG);
        pred = T.predicted_amplitude(inG);
        if nnz(isfinite(real) & isfinite(pred)) >= 3
            [r(g), p(g)] = corr(real, pred, 'Type', 'Pearson', 'rows', 'complete');
        end
        realSD = std(real, 'omitnan');
        predSD = std(pred, 'omitnan');
        if isfinite(realSD) && realSD > 0
            predRelVar(g) = predSD / realSD;
        end
    end
    groupStats = table(datasetKey, clusterKey, behKey, ev, n, r, p, predRelVar, 'VariableNames', ...
        {'dataset_id', 'cluster_id', 'behaviour', 'ev', 'n_steps', 'r', 'p_value', 'pred_rel_var'});

    eligible = groupStats.n_steps >= opts.min_n_steps & groupStats.ev >= opts.min_ev;

    goodRow = local_pick_good(groupStats, eligible, opts.alpha, opts.min_pred_rel_var);
    rhythmRow = local_pick_rhythm(groupStats, eligible);

    examples = [goodRow; rhythmRow];
    % Either story may be absent.  Keep labels aligned with the rows actually
    % selected rather than assuming both candidates exist.
    labels = cell(0, 1);
    if ~isempty(goodRow)
        labels{end+1, 1} = 'good';
    end
    if ~isempty(rhythmRow)
        labels{end+1, 1} = 'rhythm';
    end
    examples.label = labels;
    examples = movevars(examples, 'label', 'Before', 1);
end

%% LOCAL_PICK_GOOD Strongest positive, significant, visibly-tracking correlation within a representative EV band.
function row = local_pick_good(groupStats, eligible, alpha, minPredRelVar)
    candidates = eligible & isfinite(groupStats.r) & groupStats.p_value < alpha & groupStats.r > 0 & ...
        isfinite(groupStats.pred_rel_var) & groupStats.pred_rel_var >= minPredRelVar;
    if ~any(candidates)
        row = groupStats([], :);
        return
    end
    candidates = local_representative_ev_band(candidates, groupStats.ev);
    scored = groupStats.r;
    scored(~candidates) = -Inf;
    [~, idx] = max(scored);
    row = groupStats(idx, :);
end

%% LOCAL_PICK_RHYTHM Highest-EV group, within a representative EV band, among eligible non-significant ones.
function row = local_pick_rhythm(groupStats, eligible)
    candidates = eligible & isfinite(groupStats.r) & groupStats.p_value > 0.3;
    if ~any(candidates)
        row = groupStats([], :);
        return
    end
    candidates = local_representative_ev_band(candidates, groupStats.ev);
    scored = groupStats.ev;
    scored(~candidates) = -Inf;
    [~, idx] = max(scored);
    row = groupStats(idx, :);
end

%% LOCAL_REPRESENTATIVE_EV_BAND Restrict candidates to their own pool's EV interquartile range.
%
% Ranking straight off the full candidate pool always lands on whichever
% single pair is most extreme, which drifts from run to run and isn't a fair
% "typical confident pair" illustration. Needs at least 4 candidates for
% quartiles to mean anything; below that, or if the band happens to exclude
% every candidate, falls back to the unrestricted pool rather than erroring.
function candidates = local_representative_ev_band(candidates, ev)
    if nnz(candidates) < 4
        return
    end
    band = prctile(ev(candidates), [25 75]);
    inBand = candidates & ev >= band(1) & ev <= band(2);
    if any(inBand)
        candidates = inBand;
    end
end

%% CSP_TEST_PEAK_LAG_SUMMARY Best event, anticipation counts and dispersion tests, then the figures.
%
%   report = csp_test_peak_lag_summary()
%
% Checks the best-event rule, the right-limb anticipation counts and the
% optotagging filter on a small hand-built table, the dispersion tests on groups
% with a known spread, and the frozen manuscript table: the anticipation counts
% (28/29 runway, 43/44 ladder), agreement of the best event with the table's own
% best-event column (88/90) and the three figures drawing without error.
%
% Needs the Statistics and Machine Learning Toolbox (vartestn, ksdensity).
%
% Author: Charlotte Bichara

function report = csp_test_peak_lag_summary()
    checks = {};

    %% hand-built table: three neurons per behaviour with known answers
    T = local_table();
    out = csp_peak_lag_summary(T, 'n_boot', 50);
    n = out.neurons;
    runway = n(n.condition == "runway", :);

    % neuron 1: events 1 and 3 significant, event 3 exceeds its threshold more
    checks{end+1} = local_check('best event is the one exceeding its threshold most', ...
        runway.best_event(1) == 3 && runway.best_lag_ms(1) == 400);
    % neuron 2: only event 2 significant
    checks{end+1} = local_check('a single significant event wins', ...
        runway.best_event(2) == 2 && runway.best_lag_ms(2) == -200);
    % neuron 3: nothing significant
    checks{end+1} = local_check('no significant event gives no best event', ...
        isnan(runway.best_event(3)));
    % right-limb best of neuron 1 is event 1 (event 3 is a left event)
    checks{end+1} = local_check('right-limb best ignores the left events', ...
        runway.best_event_right(1) == 1 && runway.best_lag_right_ms(1) == -300);

    %% anticipation counts
    a = out.anticipatory;
    checks{end+1} = local_check('2 right-locked neurons, both anticipatory (runway)', ...
        a.n_locked(1) == 2 && a.n_anticipatory(1) == 2);
    checks{end+1} = local_check('interval counts lags in [-350, -150] only', ...
        a.n_interval(1) == 2);

    %% the rule that subtracts the lag instead of the threshold changes the answer here
    q = csp_peak_lag_summary(T, 'best_event_rule', 'lag_quirk', 'n_boot', 50);
    checks{end+1} = local_check('lag_quirk rule can pick a different event', ...
        q.neurons.best_event(1) ~= out.neurons.best_event(1));

    %% optotagging filter
    o = csp_peak_lag_summary(T, 'optotagged_only', true, 'n_boot', 50);
    checks{end+1} = local_check('optotagged_only keeps only tagged rows', ...
        height(o.neurons) < height(out.neurons) && all(o.neurons.optotagged));

    %% dispersion: a wide group against a narrow one is detected, equal groups are not
    rng(1);
    wide = local_dispersion_table(80, 5);
    wd = csp_peak_lag_summary(wide, 'n_boot', 200);
    checks{end+1} = local_check('wide against narrow lags: Brown-Forsythe and Fligner-Killeen p < 0.01', ...
        wd.dispersion.bf_p(1) < 0.01 && wd.dispersion.fk_p(1) < 0.01);
    checks{end+1} = local_check('IQR ratio of the wide group is above 1 and its CI excludes 1', ...
        wd.dispersion.iqr_ratio(1) > 1 && wd.dispersion.iqr_ci_lo(1) > 1);
    same = local_dispersion_table(30, 30);
    sd = csp_peak_lag_summary(same, 'n_boot', 200);
    checks{end+1} = local_check('equal spreads: no difference detected', sd.dispersion.fk_p(1) > 0.05);
    checks{end+1} = local_check('a group under 4 neurons skips its event', ...
        isnan(out.dispersion.bf_p(1)));

    %% frozen manuscript table
    p = csp_paths();
    loaded = load(fullfile(p.dataRoot, 'results', 'eventlock_psth_table_4eventsPAPER2.mat'), ...
        'No_SS_Cluster_ID_Table');
    ref = loaded.No_SS_Cluster_ID_Table;
    r = csp_peak_lag_summary(ref, 'n_boot', 200);
    checks{end+1} = local_check('anticipation counts 28/29 runway and 43/44 ladder', ...
        isequal(r.anticipatory.n_locked, [29; 44]) && isequal(r.anticipatory.n_anticipatory, [28; 43]));

    N = r.neurons(~isnan(r.neurons.best_event), :);
    agree = 0;
    for i = 1:height(N)
        row = find(ref.Recording == N.recording(i) & ref.Cluster_ID == N.cluster_id(i) & ...
            strcmp(ref.Behavior, csp_legacy_condition_label(char(N.condition(i)))));
        agree = agree + (ref.PSTH_onset_best_behavior(row) == N.best_event(i));
    end
    checks{end+1} = local_check(sprintf('%d neurons with a best event, %d agree with PSTH_onset_best_behavior (88)', ...
        height(N), agree), height(N) == 90 && agree == 88);

    %% figures draw without error
    style = csp_figure_style();
    drawn = true;
    try
        figs = {csp_fig_peak_lag_lollipop(r, style), csp_fig_peak_lag_density(r, style), ...
            csp_fig_peak_lag_vs_value(r, style, 'value', 'reliability'), ...
            csp_fig_peak_lag_vs_value(r, style, 'value', 'delta_fr', 'mode', 'events')};
        cellfun(@close, figs);
    catch err
        drawn = false;
        fprintf('figure error: %s\n', err.message);
    end
    checks{end+1} = local_check('the four figure variants draw', drawn);

    %% report
    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_peak_lag_summary ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_peak_lag_summary:failed', '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_TABLE Three runway neurons and three ladder neurons with known answers.
function T = local_table()
    thr = [3 3 3 3];
    % neuron 1: sig on events 1 and 3; margins 0.5 and 2 -> event 3; lags -300, 400
    % neuron 2: sig on event 2 only, lag -200
    % neuron 3: nothing significant
    rows = { ...
        1, 1, [-300 0 400 0],  [4 0 6 0],   thr, [1 0 1 0]; ...
        1, 2, [0 -200 0 0],    [0 5 0 0],   thr, [0 1 0 0]; ...
        1, 3, [0 0 0 0],       [1 1 1 1],   thr, [0 0 0 0]};
    rows = [rows; { ...
        2, 1, [-250 0 0 0],    [5 0 0 0],   thr, [1 0 0 0]; ...
        2, 2, [0 -180 0 0],    [0 4 0 0],   thr, [0 1 0 0]; ...
        2, 3, [0 0 0 90],      [0 0 0 7],   thr, [0 0 0 1]}];
    n = size(rows, 1);
    T = table(repmat({'Catwalk'}, n, 1), [1;1;1;2;2;2], [10;20;30;10;20;30], ...
        'VariableNames', {'Behavior', 'Recording', 'Cluster_ID'});
    T.Behavior(4:6) = {'Ladder'};
    T.PSTH_onset_lag_ms_by_behavior = rows(:, 3);
    T.PSTH_onset_score_by_behavior = rows(:, 4);
    T.PSTH_onset_threshold_by_behavior = rows(:, 5);
    T.PSTH_onset_sig_by_behavior = rows(:, 6);
    T.optotagging = [1; 0; 0; 1; 0; 0];
end

%% LOCAL_DISPERSION_TABLE Many neurons whose best event is R swing, with a chosen lag spread per behaviour.
function T = local_dispersion_table(sdRunway, sdLadder)
    n = 20;
    lag = [round(-200 + sdRunway * randn(n, 1)); round(-200 + sdLadder * randn(n, 1))];
    T = table(repmat({'Catwalk'}, 2 * n, 1), ones(2 * n, 1), (1:2 * n)', ...
        'VariableNames', {'Behavior', 'Recording', 'Cluster_ID'});
    T.Behavior(n+1:end) = {'Ladder'};
    T.PSTH_onset_lag_ms_by_behavior = arrayfun(@(x) [x 0 0 0], lag, 'UniformOutput', false);
    T.PSTH_onset_score_by_behavior = repmat({[5 0 0 0]}, 2 * n, 1);
    T.PSTH_onset_threshold_by_behavior = repmat({[3 3 3 3]}, 2 * n, 1);
    T.PSTH_onset_sig_by_behavior = repmat({[1 0 0 0]}, 2 * n, 1);
end

%% LOCAL_CHECK One named pass/fail row.
function check = local_check(name, passed)
    check = struct('check', string(name), 'passed', logical(passed));
end

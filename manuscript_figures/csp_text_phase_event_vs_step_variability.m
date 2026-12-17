%% CSP_TEXT_PHASE_EVENT_VS_STEP_VARIABILITY (formerly script50_conditional_locking_vs_step_variability.m) -- Conditional overlap vs step variability: % phase-locked among event-locked, % event-locked among phase-locked
%
% OUTPUTS (figures/)
%   text_variability_conditional_per_animal.tsv
%   text_variabilitya_conditional_overlap_vs_variability.png/.pdf
%
% Author: Matilde Cordero-Erausquin

%% setup
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
S = readtable(fullfile(figDir, 'text_phase_event_per_animal_summary.tsv'), 'FileType', 'text', 'Delimiter', '\t');
N = readtable(fullfile(figDir, 'text_phase_event_phase_event_per_neuron.tsv'), 'FileType', 'text', 'Delimiter', '\t');
N.phase_locked = logical(N.phase_locked);
N.event_locked = logical(N.event_locked);

%% per-animal conditional percentages (NaN when the denominator is 0)
S.pct_phase_given_event = 100 * S.n_both ./ S.n_event;
S.pct_event_given_phase = 100 * S.n_both ./ S.n_phase;
S.pct_phase_given_event(S.n_event == 0) = NaN;
S.pct_event_given_phase(S.n_phase == 0) = NaN;
writetable(S(:, {'dataset_id', 'condition', 'mouse', 'cv', 'n_event', 'n_phase', 'n_both', ...
    'pct_phase_given_event', 'pct_event_given_phase'}), ...
    fullfile(figDir, 'text_variability_conditional_per_animal.tsv'), 'FileType', 'text', 'Delimiter', '\t');
disp(S(:, {'condition', 'mouse', 'cv', 'n_event', 'n_phase', 'n_both', 'pct_phase_given_event', 'pct_event_given_phase'}));

%% Spearman across animals, per task, for two minimum-denominator rules
conds = {'runway', 'ladder'};
defs = {'pct_phase_given_event', 'n_event'; 'pct_event_given_phase', 'n_phase'};
fprintf('\n=== Spearman (cv vs conditional %%), across animals ===\n');
for d = 1:2
    for minDen = [1 3]
        for c = 1:2
            sel = strcmp(S.condition, conds{c}) & S.(defs{d, 2}) >= minDen;
            if nnz(sel) >= 4
                [rho, pv] = corr(S.cv(sel), S.(defs{d, 1})(sel), 'Type', 'Spearman');
                fprintf('%-22s %-7s denominator>=%d  n=%d animals  rho=%+.2f p=%.3f\n', defs{d, 1}, conds{c}, minDen, nnz(sel), rho, pv);
            else
                fprintf('%-22s %-7s denominator>=%d  n=%d animals  (too few to test)\n', defs{d, 1}, conds{c}, minDen, nnz(sel));
            end
        end
    end
end

%% neuron-level GLMM within the conditioning group
cvOfNeuron = nan(height(N), 1);
for k = 1:height(S)
    cvOfNeuron(strcmp(N.dataset_id, S.dataset_id{k})) = S.cv(k);
end
isLadder = strcmp(N.condition, 'ladder');
cvCentred = cvOfNeuron;
for c = [false true]
    cvCentred(isLadder == c) = cvOfNeuron(isLadder == c) - mean(S.cv(strcmp(S.condition, conds{1 + c})));
end
fprintf('\n=== neuron-level GLMM: outcome ~ cv + task + (1|mouse) within the conditioning group ===\n');
groups = {'phase-locked among event-locked', N.event_locked, N.phase_locked; ...
          'event-locked among phase-locked', N.phase_locked, N.event_locked};
for g = 1:2
    use = groups{g, 2};
    G = table(double(groups{g, 3}(use)), cvCentred(use), double(isLadder(use)), categorical(string(N.mouse(use))), ...
        'VariableNames', {'y', 'cv', 'ladder', 'mouse'});
    try
        mdl = fitglme(G, 'y ~ cv + ladder + (1|mouse)', 'Distribution', 'Binomial');
        cf = mdl.Coefficients(2, :);
        fprintf('%-34s n=%d neurons, cv coef=%+.2f (SE %.2f) p=%.3f\n', groups{g, 1}, height(G), cf.Estimate, cf.SE, cf.pValue);
    catch err
        fprintf('%-34s GLMM failed: %s\n', groups{g, 1}, err.message);
    end
end

%% figure
fh = figure('Color', 'w', 'Position', [100 100 1100 800]);
for d = 1:2
    for c = 1:2
        ax = subplot(2, 2, (d-1)*2 + c);
        hold(ax, 'on');
        sel = strcmp(S.condition, conds{c}) & S.(defs{d, 2}) >= 1;
        scatter(ax, S.cv(sel), S.(defs{d, 1})(sel), 20 + 12*S.(defs{d, 2})(sel), [0.2 0.2 0.2], 'filled', 'MarkerFaceAlpha', 0.6);
        % mouse ids are read back as numbers (0022 -> 22), so format them as 4-digit labels
        lbl = compose(" %04d (%d)", S.mouse(sel), S.(defs{d, 2})(sel));
        text(ax, S.cv(sel), S.(defs{d, 1})(sel), lbl, 'FontSize', 8);
        [rho, pv] = corr(S.cv(sel), S.(defs{d, 1})(sel), 'Type', 'Spearman');
        xlabel(ax, 'step-cycle duration CV');
        ylabel(ax, strrep(defs{d, 1}, '_', ' '));
        title(ax, sprintf('%s: rho=%.2f, p=%.2f (n=%d animals; label = denominator)', conds{c}, rho, pv, nnz(sel)), 'FontSize', 9);
        ylim(ax, [-5 105]);
        box(ax, 'off');
    end
end
exportgraphics(fh, fullfile(figDir, 'text_variabilitya_conditional_overlap_vs_variability.png'), 'Resolution', 200, 'BackgroundColor', 'white');
exportgraphics(fh, fullfile(figDir, 'text_variabilitya_conditional_overlap_vs_variability.pdf'), 'ContentType', 'vector');
close(fh);

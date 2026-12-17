%% Gait Event Cross-Correlogram Heatmap — from binary event matrix
%
%  Figure 1 : all mice in one tiled figure (tiledlayout)
%  Figure 2 : group mean ± SEM in a separate figure
%
%  Handles missing / empty mice automatically:
%    - empty cells are detected and excluded from the mean
%    - n displayed in Figure 2 reflects only valid mice
%
%  Colormap now switches based on Behavior:
%    - Catwalk (Runway) -> pink/magenta
%    - Ladder           -> purple/mauve

%% =========================================================
%  1. LOAD YOUR DATA
%% =========================================================
Behavior = 'Ladder';   % 'Ladder' | 'Catwalk'

if strcmp(Behavior, 'Ladder')
    %load('Var_ladder.mat')
    eventlist_con = eventList_all_ladder;
else
    %load('Var_catwalk.mat')
    eventlist_con = eventList_all_catwalk;
end

%% =========================================================
%  2. PARAMETERS
%% =========================================================
fs           = 100;       % sampling rate (Hz)
bin_width    = 5;         % bin size (samples)
max_lag_s    = 0.8;       % search window (seconds)
metric       = 'peak_r';  % 'peak_r' | 'peak_z' | 'peak_count'
mouse_labels = {};        % e.g. {'M1','M2',...} or leave {} for auto

%% =========================================================
%  2b. BEHAVIOR-SPECIFIC COLORS (heatmap colormap anchor colors)
%% =========================================================
catwalk_color = [222 90 214] / 255;   % pink / magenta  (Runway)
ladder_color  = [153 45 118] / 255;   % purple / mauve

if strcmp(Behavior, 'Catwalk')
    behavior_color = catwalk_color;
else
    behavior_color = ladder_color;
end

%% =========================================================
%  3. SETUP
%% =========================================================
max_lag_samp = round(max_lag_s * fs);
event_names  = {'SW R','ST R','SW L','ST L'};
N            = 4;
n_mice       = numel(eventlist_con);

if isempty(mouse_labels)
    mouse_labels = arrayfun(@(x) sprintf('Mouse %d',x), 1:n_mice, 'UniformOutput', false);
end

label_colors = [0.216 0.541 0.867;   % SW R – blue
                0.847 0.353 0.188;   % ST R – coral
                0.114 0.620 0.459;   % SW L – teal
                0.498 0.467 0.867];  % ST L – purple

cmap           = diverging_white_to_color(256, behavior_color);
lag_edges      = (-max_lag_samp - bin_width/2) : bin_width : (max_lag_samp + bin_width/2);
lag_centers_ms = (lag_edges(1:end-1) + bin_width/2) / fs * 1000;

switch metric
    case 'peak_r';     cbar_label = 'Normalised correlation  r';
    case 'peak_z';     cbar_label = 'Peak z-score';
    case 'peak_count'; cbar_label = 'Peak coincidence count';
end

%% =========================================================
%  4. DETECT VALID MICE
%  A mouse is invalid if its cell is empty or contains no events.
%  NaN initialisation means invalid mice are ignored by mean/std automatically.
%% =========================================================
valid_mice = false(1, n_mice);
for m = 1:n_mice
    d = eventlist_con{m};
    if ~isempty(d) && any(d(:))
        valid_mice(m) = true;
    end
end

n_valid = sum(valid_mice);
fprintf('Valid mice: %d / %d  (excluded: mouse %s)\n', ...
    n_valid, n_mice, num2str(find(~valid_mice)));

%% =========================================================
%  5. COMPUTE CORRELATION MATRIX FOR EVERY MOUSE
%  Invalid mice remain NaN — they never contribute to the mean.
%% =========================================================
all_corr     = NaN(N, N, n_mice);
all_peak_lag = NaN(N, N, n_mice);
all_ccg = NaN(N, N, numel(lag_centers_ms), n_mice);

for m = find(valid_mice)
    data = eventlist_con{m};
    T    = size(data, 1);

    event_times = cell(1, N);
    for ch = 1:N
        event_times{ch} = find(data(:, ch) == 1);
    end

    for row = 1:N
        ref   = event_times{row};
        n_ref = numel(ref);
        if n_ref == 0; continue; end

        for col = 1:N
            tgt   = event_times{col};
            n_tgt = numel(tgt);
            if n_tgt == 0; continue; end

            lags = [];
            for k = 1:n_ref
                d    = tgt - ref(k);
                lags = [lags; d(abs(d) <= max_lag_samp)]; %#ok<AGROW>
            end

            counts   = histcounts(lags, lag_edges);
            expected = (n_ref * n_tgt * bin_width) / T;

            switch metric
                case 'peak_r'
                    vals = (counts - expected) / sqrt(n_ref * n_tgt);
                case 'peak_z'
                    vals = (counts - expected) / sqrt(max(expected, 1));
                case 'peak_count'
                    vals = counts;
            end

            [~, idx]                = max(abs(vals));
            all_corr(row,col,m)     = vals(idx);
            all_ccg(row,col,:,m) = vals;
                        % --- Peak lag: first positive peak AFTER lag = 0 ----------------
            %  Searching only positive lags avoids the symmetry problem for
            %  contralateral pairs (where +/-T/2 peaks can cancel in the mean).
            %  For ipsilateral SW->ST the positive-lag peak is unambiguous.
            %  If no positive-lag bin exceeds baseline, fall back to abs-peak.
            pos_mask = lag_centers_ms > 0;
            if any(vals(pos_mask) > 0)
                pos_vals            = vals;
                pos_vals(~pos_mask) = -Inf;          % hide negative lags
                [~, lag_idx]        = max(pos_vals); % strongest positive peak
            else
                lag_idx = idx;                       % fallback: abs-peak lag
            end
            all_peak_lag(row,col,m) = lag_centers_ms(lag_idx);

        end
    end

    if ~strcmp(metric, 'peak_count')
        for i = 1:N; all_corr(i,i,m) = 1; end
    end
end

%% =========================================================
%  6. GLOBAL COLOR LIMITS (valid mice only)
%% =========================================================
if strcmp(metric, 'peak_count')
    clim_val = [0, max(all_corr(:), [], 'omitnan')];
else
    clim_val = [-1, 1];
end

%% =========================================================
%  7. FIGURE 1 — ALL MICE IN TILED LAYOUT
%  Invalid mice shown as grey blank tiles labelled "No data"
%% =========================================================
n_cols = ceil(sqrt(n_mice));
n_rows = ceil(n_mice / n_cols);

fig1 = figure('Name', sprintf('All mice - %s', Behavior), ...
              'Color','w','Units','normalized','Position',[0.01 0.04 0.96 0.90]);

tl = tiledlayout(fig1, n_rows, n_cols, 'TileSpacing','compact','Padding','compact');

title(tl, sprintf('HL cross-correlation — %s', Behavior), ...
          'FontSize',13,'FontWeight','bold');
subtitle(tl, ['Metric: ' metric '   |   fs = ' num2str(fs) ' Hz   |   ' ...
              'Bin: ' num2str(bin_width) ' samp   |   ' ...
              'Window: ±' num2str(max_lag_s*1000,'%.0f') ' ms   |   ' ...
              'n valid = ' num2str(n_valid)], ...
         'FontSize',8,'Color',[0.5 0.5 0.5]);

for m = 1:n_mice
    ax = nexttile(tl);

    if ~valid_mice(m)
        % Grey blank tile
        set(ax,'Color',[0.88 0.88 0.88],'XTick',[],'YTick',[],'Box','off');
        text(ax,0.5,0.5,'No data', ...
            'Units','normalized','HorizontalAlignment','center', ...
            'FontSize',8,'Color',[0.5 0.5 0.5],'FontAngle','italic');
        title(ax,[mouse_labels{m} ' (excluded)'],'FontSize',8,'Color',[0.6 0.6 0.6]);
        continue
    end

    cm = all_corr(:,:,m);
    imagesc(ax, cm);
    colormap(ax, cmap);
    clim(ax, clim_val);
    hold(ax,'on');

    for row = 1:N
        for col = 1:N
            val = cm(row,col);
            lag = all_peak_lag(row,col,m);
            tc  = pick_text_color(val, clim_val);
            text(ax, col, row-0.13, sprintf('%.2f',val), ...
                'HorizontalAlignment','center','VerticalAlignment','middle', ...
                'FontSize',8,'FontWeight','bold','Color',tc);
            if row ~= col
                text(ax, col, row+0.20, sprintf('%+.0f ms',lag), ...
                    'HorizontalAlignment','center','VerticalAlignment','middle', ...
                    'FontSize',6,'Color',tc*0.85);
            end
        end
    end

    for k = 1.5:1:N-0.5
        plot(ax,[0.5 N+0.5],[k k],'w-','LineWidth',0.6);
        plot(ax,[k k],[0.5 N+0.5],'w-','LineWidth',0.6);
    end
    hold(ax,'off');

    ax.XTick = 1:N;  ax.YTick = 1:N;
    ax.XAxisLocation = 'top';
    ax.TickLength    = [0 0];
    ax.FontSize      = 7;
    ax.FontWeight    = 'bold';
    for i = 1:N
        ax.XTickLabel{i} = make_color_label(event_names{i}, label_colors(i,:));
        ax.YTickLabel{i} = make_color_label(event_names{i}, label_colors(i,:));
    end
    title(ax, mouse_labels{m}, 'FontSize',9,'FontWeight','bold');
end

% Hide empty tiles beyond n_mice
for m = n_mice+1 : n_rows*n_cols
    nexttile(tl); axis off;
end

% Shared colorbar attached to last valid tile
last_valid = find(valid_mice, 1, 'last');
cb1 = colorbar(nexttile(tl, last_valid));
cb1.Layout.Tile    = 'east';
cb1.Label.String   = cbar_label;
cb1.Label.FontSize = 9;
cb1.FontSize       = 8;
colormap(fig1, cmap);

%% =========================================================
%  8. FIGURE 2 — GROUP MEAN ± SEM  (valid mice only, n = n_valid)
%  mean(...,'omitnan') and std(...,'omitnan') skip NaN slices automatically.
%% =========================================================
mean_corr = mean(all_corr,     3, 'omitnan');
sem_corr  = std(all_corr,  0,  3, 'omitnan') / sqrt(n_valid);
mean_lag  = mean(all_peak_lag, 3, 'omitnan');

clim_mean = [-max(abs(mean_corr(:))), max(abs(mean_corr(:)))];

fig2 = figure('Name', sprintf('Group mean — %s', Behavior), ...
              'Color','w','Units','normalized','Position',[0.25 0.15 0.40 0.60]);

ax2 = axes('Position',[0.18 0.14 0.62 0.72]);
imagesc(ax2, mean_corr);
colormap(ax2, cmap);
clim(ax2, clim_mean);
hold(ax2,'on');

for row = 1:N
    for col = 1:N
        val = mean_corr(row,col);
        sem = sem_corr(row,col);
        lag = mean_lag(row,col);
        tc  = pick_text_color(val, clim_mean);

        text(ax2, col, row-0.18, sprintf('%.2f',val), ...
            'HorizontalAlignment','center','VerticalAlignment','middle', ...
            'FontSize',11,'FontWeight','bold','Color',tc);
        if row ~= col
            text(ax2, col, row+0.08, sprintf('±%.2f',sem), ...
                'HorizontalAlignment','center','VerticalAlignment','middle', ...
                'FontSize',7.5,'Color',tc*0.85);
            text(ax2, col, row+0.30, sprintf('%+.0f ms',lag), ...
                'HorizontalAlignment','center','VerticalAlignment','middle', ...
                'FontSize',7,'FontAngle','italic','Color',tc*0.75);
        end
    end
end

for k = 1.5:1:N-0.5
    plot(ax2,[0.5 N+0.5],[k k],'w-','LineWidth',0.8);
    plot(ax2,[k k],[0.5 N+0.5],'w-','LineWidth',0.8);
end
hold(ax2,'off');

ax2.XTick = 1:N;  ax2.YTick = 1:N;
ax2.XAxisLocation = 'top';
ax2.TickLength    = [0 0];
ax2.FontSize      = 11;
ax2.FontWeight    = 'bold';
for i = 1:N
    ax2.XTickLabel{i} = make_color_label(event_names{i}, label_colors(i,:));
    ax2.YTickLabel{i} = make_color_label(event_names{i}, label_colors(i,:));
end

cb2 = colorbar(ax2,'eastoutside');
cb2.Label.String   = ['Mean ' cbar_label];
cb2.Label.FontSize = 9;
cb2.FontSize       = 9;

title(ax2, sprintf('Group Mean  (n = %d mice)', n_valid), ...
    'FontSize',13,'FontWeight','bold', ...
    'Units','normalized','Position',[0.5 -0.09]);

annotation('textbox',[0.10 0.01 0.82 0.04], ...
    'String', sprintf('Large = mean r   |   ± = SEM   |   italic = mean peak lag   |   n = %d valid mice', n_valid), ...
    'FitBoxToText','off','EdgeColor','none','FontSize',7.5, ...
    'HorizontalAlignment','center','Color',[0.5 0.5 0.5]);


%% =========================================================
%  10. FIGURE 3 — CROSS-CORRELOGRAM HISTOGRAMS (PER MOUSE)
%% =========================================================

% global y-limits for consistency
ylim_all = [min(all_ccg(:),[],'omitnan'), max(all_ccg(:),[],'omitnan')];

for m = find(valid_mice)

    fig3 = figure('Name', sprintf('CCG — %s — %s', Behavior, mouse_labels{m}), ...
                  'Color','w','Units','normalized','Position',[0.05 0.05 0.85 0.85]);

    tl3 = tiledlayout(N, N, 'TileSpacing','compact','Padding','compact');

    title(tl3, sprintf('Cross-correlograms — %s (%s)', Behavior, mouse_labels{m}), ...
        'FontSize',12,'FontWeight','bold');

    for row = 1:N
        for col = 1:N

            ax = nexttile(tl3);

            vals = squeeze(all_ccg(row,col,:,m));

            if all(isnan(vals))
                axis off
                continue
            end

            bar(ax, lag_centers_ms, vals, ...
                'FaceColor', label_colors(row,:), ...
                'EdgeColor','none');
            hold(ax,'on')

            % zero lag reference
            xline(ax, 0, 'k-', 'LineWidth',0.8);

            % peak lag marker
            lag = all_peak_lag(row,col,m);
            if ~isnan(lag)
                xline(ax, lag, '--r', 'LineWidth',1);
            end

            hold(ax,'off')

            ylim(ax, ylim_all);
            ax.Box = 'off';
            ax.TickLength = [0 0];
            ax.FontSize = 7;

            if row == N
                xlabel(ax,'Lag (ms)','FontSize',7);
            else
                ax.XTickLabel = [];
            end

            if col == 1
                ylabel(ax,'Corr','FontSize',7);
            else
                ax.YTickLabel = [];
            end

            title(ax, sprintf('%s → %s', event_names{row}, event_names{col}), ...
                  'FontSize',7);

        end
    end
end
%% =========================================================
%  LOCAL FUNCTIONS
%% =========================================================
function cmap = diverging_white_to_color(n, rgb)
    % Diverging colormap: light grey (negative) -> white (0) -> behavior color (positive)
    % rgb: 1x3 vector, the anchor color for the positive extreme (Catwalk pink or Ladder purple)
    half = floor(n/2);
    grey = [0.75 0.75 0.75];

    r1 = linspace(grey(1), 1, half)';
    g1 = linspace(grey(2), 1, half)';
    b1 = linspace(grey(3), 1, half)';

    r2 = linspace(1, rgb(1), n-half)';
    g2 = linspace(1, rgb(2), n-half)';
    b2 = linspace(1, rgb(3), n-half)';

    cmap = [[r1;r2],[g1;g2],[b1;b2]];
end

function tc = pick_text_color(val, clim_val)
    norm = (val - clim_val(1)) / (clim_val(2) - clim_val(1) + eps);
    if norm > 0.30 && norm < 0.70
        tc = [0 0 0];
    else
        tc = [1 1 1];
    end
end

function str = make_color_label(name, rgb)
    str = ['\color[rgb]{' num2str(rgb(1),'%.3f') ',' ...
                           num2str(rgb(2),'%.3f') ',' ...
                           num2str(rgb(3),'%.3f') '}' name];
end
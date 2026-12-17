% kinematics Catwalk_Ladder_Obstacle

load('All_swing_length_Obs.mat')
All_swing_length_catwalk2 = All_swing_length_catwalk;
load('All_swing_length_Lad.mat')

figure;
hold on

% Pastel colors
color_catwalk = [0.6 0.8 1];   % pastel blue
color_ladder  = [1 0.6 0.6];   % pastel red

% Reduced jitter spread
jitter_spread = 0.05;

for j = 1:length(All_swing_length_catwalk)
    % Catwalk values
    y1 = All_swing_length_catwalk{j};
    x1 = j - 0.2 + jitter_spread * randn(length(y1),1);
    scatter(x1, y1, 20, 'filled', 'MarkerFaceColor', color_catwalk, 'MarkerEdgeColor', 'none');

    % Ladder values
    y2 = All_swing_length_ladder{j};
    x2 = j + 0.2 + jitter_spread * randn(length(y2),1);
    scatter(x2, y2, 20, 'filled', 'MarkerFaceColor', color_ladder, 'MarkerEdgeColor', 'none');

    % Mean bars at fixed x positions
    mean1 = mean(y1);
    mean2 = mean(y2);
    plot([j - 0.4, j - 0.2], [mean1, mean1], 'Color', 'b', 'LineWidth', 2);
    plot([j + 0.2, j + 0.4], [mean2, mean2], 'Color', 'r',  'LineWidth', 2);
end

xlim([0, length(All_swing_length_catwalk)+1])
ylabel('Swing Length')
xticks(1:length(All_swing_length_catwalk))
xticklabels(compose('rec %d', 1:length(All_swing_length_catwalk)))
title('Swing Lengths: Catwalk vs Ladder')
box on


figure;
hold on

% Pastel colors
color_catwalk2 = [0.6 0.8 1];   % pastel blue
color_obstacle = [1 0.6 0.6];   % pastel red

% Reduced jitter
jitter_spread = 0.05;

for j = 1:length(All_swing_length_catwalk2)
    % Catwalk2 values
    y1 = All_swing_length_catwalk2{j};
    x1 = j - 0.2 + jitter_spread * randn(length(y1),1);
    scatter(x1, y1, 20, 'filled', 'MarkerFaceColor', color_catwalk2, 'MarkerEdgeColor', 'none');

    % Obstacle values
    y2 = All_swing_length_obstacle{j};
    x2 = j + 0.2 + jitter_spread * randn(length(y2),1);
    scatter(x2, y2, 20, 'filled', 'MarkerFaceColor', color_obstacle, 'MarkerEdgeColor', 'none');

    % Mean bars
    mean1 = mean(y1);
    mean2 = mean(y2);
    plot([j - 0.4, j - 0.2], [mean1, mean1], 'Color', 'b', 'LineWidth', 2);
    plot([j + 0.2, j + 0.4], [mean2, mean2], 'Color', 'r', 'LineWidth', 2);
end

xlim([0, length(All_swing_length_catwalk2)+1])
ylabel('Swing Length')
xticks(1:length(All_swing_length_catwalk2))
xticklabels(compose('rec %d', 1:length(All_swing_length_catwalk2)))
title('Swing Lengths: Catwalk2 vs Obstacle')
box on


%% kinematics
load('All_step_kinematic_Obs.mat')
load('All_step_kinematic_Lad.mat')

for task = 1:3
    mean_X = [];
    if task == 1
        data = All_full_step_kinematic_catwalk;
        ttl = 'Catwalk';
    elseif task == 2
        data = All_full_step_kinematic_ladder;
        ttl = 'Ladder';
    elseif task == 3
        data = All_full_step_kinematic_obstacle;
        ttl = 'Obstacle';
    end

    for i = 1:numel(data)
        if ~isempty(data{i})
            for j = 1:size(data{i},2)
                data{i}{j} = data{i}{j}(4:end); % points extra from added window in v4 code
            end
        end
    end
    n = numel(data);
    nonempty_data = data(~cellfun(@isempty, data));
    nested_lengths = cellfun(@(x) cellfun(@(y) length(y), x(1, :), 'UniformOutput', false), nonempty_data, 'UniformOutput', false);
    all_lengths = [nested_lengths{:}];  % Concatenate across A
    all_lengths = [all_lengths{:}];     % Flatten to a numeric array
    nPoints = median(all_lengths); % Number of timepoints to warp each step to
    
    global_min = inf;
    global_max = -inf;
    
    for i = 1:n
        rec = data{i};
        for coord = 1:3
            for s = 1:size(rec,2)
                traj = rec{coord, s};
                if ~isempty(traj)
                    global_min = min(global_min, min(traj));
                    global_max = max(global_max, max(traj));
                end
            end
        end
    end
    figure;
    
    for i = 1:n
        rec = data{i}; % 3 x s cell array
        [nCoord, nSteps] = size(rec);
        
        % Create matrix of size [nPoints x nSteps] for each coordinate
        warped = cell(1,3); % Z, Y, X
        for coord = 1:3
            warped{coord} = zeros(nPoints, nSteps);
            for s = 1:nSteps
                traj = rec{coord, s}; % Original step (time x 1)
                traj = traj(:); % Ensure column
                origLen = numel(traj);
                warped{coord}(:, s) = interp1(...
                    linspace(0,1,origLen), traj, linspace(0,1,nPoints), 'linear');
            end
        end
    
        % Plot mean ± std using stdshade
        subplot(ceil(sqrt(n)), ceil(sqrt(n)), i);
        hold on;
        colors = linspecer(3);

        for coord = 1:3
            % Plot individual steps in light gray
            for s = 1:nSteps
                plot(1:nPoints, warped{coord}(:,s), 'Color', [colors(coord,:) 0.2], 'LineWidth', 0.5);
            end
            % Plot mean ± std using stdshade
            stdshade(warped{coord}', 0.2, colors(coord,:), 1:nPoints);
        end

        mean_X = [mean_X, mean(warped{3},2)];

        title(['Recording ', num2str(i)]);
        xlabel('Normalized Step Time');
        ylabel('Position');
        
        
        grid on;
        ylim([global_min global_max]);
    end
    mean_all_step_per_task{task} = nanmean(mean_X,2);
    legend({'Z','SemZ','Y','SemY','X','SemX'});
    
    sgtitle(ttl)
end


%% DTW
mean_all_step = load('mean_all_step_per_task_warped.mat');
fs_mocap = 200;

for task = 1:3
    if task == 1
        data = All_full_step_kinematic_catwalk;
        ttl = 'Catwalk';
    elseif task == 2
        data = All_full_step_kinematic_ladder;
        ttl = 'Ladder';
    elseif task == 3
        data = All_full_step_kinematic_obstacle;
        ttl = 'Obstacle';
    end

    figure('Name', ttl, 'Color', 'w');
    tiledlayout('flow');

    for rec = 1:length(data)
        if ~isempty(data{rec})
            % Extract original steps
            All_full_step_kinematicX_sel_step = data{rec}(3,:);
            All_full_step_kinematicY_sel_step = data{rec}(2,:);
            All_full_step_kinematicZ_sel_step = data{rec}(1,:);
            
            % Build time vectors
            All_full_step_time_vec_sel_step = cellfun(...
                @(x) (1:length(x))/fs_mocap, All_full_step_kinematicX_sel_step, ...
                'UniformOutput', false);
            
            % Align with DTW (includes optional Y alignment)
            [AlignedSteps{rec}, Aligned_X_Steps{rec}, ~, ...
                transition_idx(rec), transition_ref(rec), ~, Aligned_Y_Steps{rec}] = ...
                FRalignStepsDTW( ...
                    All_full_step_kinematicZ_sel_step, ...
                    All_full_step_time_vec_sel_step, ...
                    All_full_step_kinematicX_sel_step, ...
                    [], [], ...
                    mean_all_step.mean_all_step_per_task{task}', ...
                    All_full_step_kinematicY_sel_step ...
                );

            % Plotting
            ax = nexttile;
            hold on;
            colors = lines(3); % Z, Y, X
            nTimePoints = size(AlignedSteps{rec}, 2);

            % Plot light individual traces first
            % alphaVal = 0.1;
            % for s = 1:size(AlignedSteps{rec}, 1)
            %     plot(1:nTimePoints, AlignedSteps{rec}(s,:), 'Color', [colors(1,:) alphaVal], 'LineWidth', 0.5);
            %     plot(1:nTimePoints, Aligned_Y_Steps{rec}(s,:), 'Color', [colors(2,:) alphaVal], 'LineWidth', 0.5);
            %     plot(1:nTimePoints, Aligned_X_Steps{rec}(s,:), 'Color', [colors(3,:) alphaVal], 'LineWidth', 0.5);
            % end

            % Plot mean ± SEM
            stdshade(Aligned_Y_Steps{rec}, 0.2, colors(2,:), 1:nTimePoints);
            stdshade(Aligned_X_Steps{rec}, 0.2, colors(3,:), 1:nTimePoints);
            stdshade(AlignedSteps{rec}, 0.2, colors(1,:), 1:nTimePoints);
            

            xlabel('Warped Time');
            ylabel('Position');
            title(['Recording ', num2str(rec)]);
            grid on;
        end
    end

    legend({'Y','SEM Y','X','SEM X','Z','SEM Z'});
    sgtitle(ttl);
end

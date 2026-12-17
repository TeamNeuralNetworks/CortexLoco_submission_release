%% CSP_KERNEL_PLS_AGREEMENT Is a neuron's most specifically encoded channel also its preferred one?
%
%   [summary, pairs, confusion] = csp_kernel_pls_agreement(refTable)
%   [...] = csp_kernel_pls_agreement(refTable, 'preferred_prefix', 'PSTH_onset')
%
% Two different questions each pick one channel per neuron, and they need not
% agree:
%
%   most specific   the event-kernel model's best channel: the one with the
%                   largest significant UNIQUE variance, i.e. what that channel
%                   explains that no other channel does
%                   (<kernel_prefix>_best_behavior)
%   preferred       the PLS model's best channel: the one with the largest
%                   significant explained variance on its own, which the
%                   shared step rhythm inflates for every channel alike
%                   (<preferred_prefix>_best_behavior). This is the channel the
%                   preferred-channel pies plot
%
% A neuron enters the comparison when both models ran on it and both name a
% significant channel. Labels are matched by name, never by column index, so
% two analyses that ordered their channels differently still compare correctly.
%
% Neurons the PLS calls significant but whose kernel has no channel with
% significant unique variance are counted separately: n_coupled_not_specific
% when the kernel's whole model still finds the neuron coupled to the step
% cycle, n_not_coupled when it does not. They cannot enter the confusion matrix
% -- there is no most-specific channel to compare -- but how many there are is
% part of the answer: for them the preferred channel is preferred only through
% the rhythm all channels share.
%
% REFTABLE is a reference table (csp_augment_reference_table output) holding
% both prefixes' columns. Condition comes from its legacy Behavior column via
% csp_legacy_condition_label.
%
% OPTIONS
%   'kernel_prefix'     default 'onset_residuals' (the event kernel's export name)
%   'preferred_prefix'  default 'PLS2_onset'
%   'conditions'        default {'runway', 'ladder'}
%
% OUTPUT
%   summary    one row per scope ('pooled', then each condition): n_compared,
%              n_agree, exact_agreement, exact_chance, kappa,
%              same_side_agreement, same_side_chance, same_phase_agreement,
%              same_phase_chance, same_joint_agreement, same_joint_chance,
%              n_preferred_sig, n_coupled_not_specific,
%              frac_coupled_not_specific, n_not_coupled. Chance levels come
%              from each scope's own marginals; side, phase and joint are NaN
%              when a label carries no left/right, swing/stance or
%              ankle/knee/hip token -- so onset channels report phase and
%              joint-angle channels (kinematics kernel against kinematics PLS,
%              'kernel_prefix', 'kinematics_residuals', 'preferred_prefix',
%              'PLS2_kin') report joint
%   pairs      one row per neuron both models ran on
%   confusion  struct array, one element per scope: scope, labels, counts
%              (rows = most specific, columns = preferred)
%
% Author: Antoine Valera

function [summary, pairs, confusion] = csp_kernel_pls_agreement(refTable, varargin)
    arguments
        refTable table
    end
    arguments (Repeating)
        varargin
    end

    opts = csp_parse_options(struct('kernel_prefix', 'onset_residuals', ...
        'preferred_prefix', 'PLS2_onset', 'conditions', {{'runway', 'ladder'}}), ...
        'csp_kernel_pls_agreement', varargin);
    kp = opts.kernel_prefix;
    pp = opts.preferred_prefix;

    %% validate inputs
    fields = {'_behavior_labels', '_best_behavior', '_best_sig', '_updated'};
    required = [strcat(kp, fields), strcat(pp, fields)];
    missing = setdiff(required, refTable.Properties.VariableNames);
    if ~isempty(missing)
        error('csp_kernel_pls_agreement:missingColumns', ...
            ['The reference table has no %s column(s), so there is nothing to compare. ' ...
             'Run the analyses that write both the %s and the %s prefix first.'], ...
            strjoin(missing, ', '), kp, pp);
    end
    % The whole-model coupling test is optional: without it, a neuron counts as
    % coupled exactly when it has a specific channel.
    hasFull = ismember([kp '_full_sig'], refTable.Properties.VariableNames);

    %% assign each row its condition from the legacy Behavior label
    rowCondition = repmat({''}, height(refTable), 1);
    for c = 1:numel(opts.conditions)
        legacy = csp_legacy_condition_label(opts.conditions{c});
        rowCondition(strcmpi(string(refTable.Behavior), legacy)) = opts.conditions(c);
    end

    %% keep the neurons both models ran on
    rows = [];
    for r = 1:height(refTable)
        if ~isempty(rowCondition{r}) && local_true(refTable.([kp '_updated'])(r)) && ...
                local_true(refTable.([pp '_updated'])(r))
            rows(end+1, 1) = r; %#ok<AGROW>
        end
    end
    n = numel(rows);

    %% read each neuron's two channel choices
    kernelLabel = repmat({''}, n, 1);
    preferredLabel = repmat({''}, n, 1);
    kernelSpecific = false(n, 1);
    kernelCoupled = false(n, 1);
    preferredSig = false(n, 1);
    mouse = cell(n, 1);
    for i = 1:n
        r = rows(i);
        kernelLabel{i} = local_label(refTable.([kp '_behavior_labels']){r}, refTable.([kp '_best_behavior'])(r));
        preferredLabel{i} = local_label(refTable.([pp '_behavior_labels']){r}, refTable.([pp '_best_behavior'])(r));
        % best_sig is true exactly when at least one channel cleared its null,
        % because the chosen channel is the best significant one when any is.
        kernelSpecific(i) = local_true(refTable.([kp '_best_sig'])(r));
        preferredSig(i) = local_true(refTable.([pp '_best_sig'])(r));
        if hasFull
            kernelCoupled(i) = kernelSpecific(i) || local_true(refTable.([kp '_full_sig'])(r));
        else
            kernelCoupled(i) = kernelSpecific(i);
        end
        mouse{i} = char(string(refTable.Mouse(r)));
    end
    compared = kernelSpecific & preferredSig & ~cellfun(@isempty, kernelLabel) & ...
        ~cellfun(@isempty, preferredLabel);
    agree = compared & strcmp(kernelLabel, preferredLabel);

    pairs = table(rowCondition(rows), mouse, refTable.Recording(rows), refTable.Cluster_ID(rows), ...
        kernelLabel, kernelSpecific, kernelCoupled, preferredLabel, preferredSig, compared, agree, ...
        'VariableNames', {'condition', 'mouse_id', 'recording', 'cluster_id', ...
            'most_specific', 'kernel_specific', 'kernel_coupled', ...
            'preferred', 'preferred_sig', 'compared', 'agree'});

    %% one channel order for every matrix, in the order the analyses listed them
    order = local_label_order(refTable.([kp '_behavior_labels'])(rows), ...
        refTable.([pp '_behavior_labels'])(rows));
    sides = cellfun(@local_side, order, 'UniformOutput', false);
    phases = cellfun(@local_phase, order, 'UniformOutput', false);
    joints = cellfun(@local_joint, order, 'UniformOutput', false);

    %% tally and summarise each scope
    scopes = [{'pooled'}, opts.conditions(:)'];
    summaryRows = cell(numel(scopes), 1);
    confusion = struct('scope', {}, 'labels', {}, 'counts', {});
    for s = 1:numel(scopes)
        if strcmp(scopes{s}, 'pooled')
            inScope = true(n, 1);
        else
            inScope = strcmp(pairs.condition, scopes{s});
        end

        % rows: most specific channel; columns: preferred channel
        counts = zeros(numel(order), numel(order));
        for i = find(compared & inScope)'
            k = strcmp(order, kernelLabel{i});
            q = strcmp(order, preferredLabel{i});
            counts(k, q) = counts(k, q) + 1;
        end

        % exact channel, then the coarser body-side, swing/stance and joint
        % groupings (each NaN where the labels carry no such token)
        [exactAgree, exactChance] = local_grouped_agreement(counts, order);
        [sideAgree, sideChance] = local_grouped_agreement(counts, sides);
        [phaseAgree, phaseChance] = local_grouped_agreement(counts, phases);
        [jointAgree, jointChance] = local_grouped_agreement(counts, joints);
        kappa = NaN;
        if isfinite(exactChance) && exactChance < 1
            kappa = (exactAgree - exactChance) / (1 - exactChance);
        end

        % PLS-significant neurons the kernel cannot give a specific channel
        nPreferredSig = nnz(preferredSig & inScope);
        nCoupledNotSpecific = nnz(preferredSig & inScope & kernelCoupled & ~kernelSpecific);
        nNotCoupled = nnz(preferredSig & inScope & ~kernelCoupled);

        summaryRows{s} = table(scopes(s), sum(counts(:)), trace(counts), ...
            exactAgree, exactChance, kappa, sideAgree, sideChance, phaseAgree, phaseChance, ...
            jointAgree, jointChance, ...
            nPreferredSig, nCoupledNotSpecific, nCoupledNotSpecific / nPreferredSig, nNotCoupled, ...
            'VariableNames', {'scope', 'n_compared', 'n_agree', ...
                'exact_agreement', 'exact_chance', 'kappa', ...
                'same_side_agreement', 'same_side_chance', ...
                'same_phase_agreement', 'same_phase_chance', ...
                'same_joint_agreement', 'same_joint_chance', ...
                'n_preferred_sig', 'n_coupled_not_specific', 'frac_coupled_not_specific', ...
                'n_not_coupled'});
        confusion(end+1) = struct('scope', scopes{s}, 'labels', {order}, 'counts', counts); %#ok<AGROW>
    end
    summary = vertcat(summaryRows{:});
end

%% LOCAL_GROUPED_AGREEMENT Observed and chance agreement after merging channels into groups.
function [observed, chance] = local_grouped_agreement(counts, groups)
    observed = NaN;
    chance = NaN;
    total = sum(counts(:));
    % Undefined when nothing was compared, or when some channel belongs to no
    % group (a label with no left/right or swing/stance token).
    if total == 0 || any(cellfun(@isempty, groups))
        return
    end
    % Collapse the channel x channel matrix to group x group through a
    % membership matrix, then read agreement off the diagonal.
    [~, ~, groupIndex] = unique(groups, 'stable');
    membership = zeros(numel(groups), max(groupIndex));
    membership(sub2ind(size(membership), (1:numel(groups))', groupIndex(:))) = 1;
    grouped = membership' * counts * membership;
    observed = trace(grouped) / total;
    % Chance: the agreement two independent choices with these marginals reach.
    chance = (sum(grouped, 2)' / total) * (sum(grouped, 1)' / total);
end

%% LOCAL_LABEL_ORDER Every label either side uses, in first-seen order.
function order = local_label_order(kernelLists, preferredLists)
    order = {};
    lists = [kernelLists(:); preferredLists(:)];
    for i = 1:numel(lists)
        if isempty(lists{i})
            continue
        end
        entry = cellstr(lists{i});
        for j = 1:numel(entry)
            if ~any(strcmp(order, entry{j}))
                order{end+1} = entry{j}; %#ok<AGROW>
            end
        end
    end
end

%% LOCAL_LABEL The label at a reference-table best-behaviour index, or '' when there is none.
function label = local_label(labels, index)
    label = '';
    if isempty(labels) || isempty(index) || ~isfinite(index)
        return
    end
    labels = cellstr(labels);
    if index >= 1 && index <= numel(labels)
        label = labels{round(index)};
    end
end

%% LOCAL_SIDE 'R' or 'L' from an onset ('R swing') or kinematic ('right_hip') label, '' otherwise.
function side = local_side(label)
    token = lower(label);
    if startsWith(token, 'r ') || startsWith(token, 'right')
        side = 'R';
    elseif startsWith(token, 'l ') || startsWith(token, 'left')
        side = 'L';
    else
        side = '';
    end
end

%% LOCAL_PHASE 'swing' or 'stance' when the label names one, '' otherwise.
function phase = local_phase(label)
    token = lower(label);
    if contains(token, 'swing')
        phase = 'swing';
    elseif contains(token, 'stance')
        phase = 'stance';
    else
        phase = '';
    end
end

%% LOCAL_JOINT 'ankle', 'knee' or 'hip' when a joint-angle label names one, '' otherwise.
function joint = local_joint(label)
    token = lower(label);
    joint = '';
    for candidate = {'ankle', 'knee', 'hip'}
        if contains(token, candidate{1})
            joint = candidate{1};
            return
        end
    end
end

%% LOCAL_TRUE A reference-table flag as a plain logical, treating missing or NaN as false.
function tf = local_true(value)
    if iscell(value)
        value = value{1};
    end
    if isempty(value) || (isnumeric(value) && any(isnan(value)))
        tf = false;
    else
        tf = logical(value(1));
    end
end

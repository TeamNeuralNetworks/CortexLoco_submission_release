%% CSP_RESOLVE_BEHAVIOUR_SPEC Interpret the behaviour channel grammar.
%
%   [targets, labels, info] = csp_resolve_behaviour_spec( ...
%       ds.signal_names, ds.signal_matrix, ds.event_names, ds.event_matrix, spec, ds.sr)
%
% Pure function: the single place that interprets channel names, wildcards,
% triplet pooling and [metric] flags. Use csp_behaviour() for the Dataset-facing
% convenience wrapper.
%
% GRAMMAR (one term -> one output column, except '**')
%   name                 exact channel, value itself (metric defaults to position)
%   name[metric]         metric of that single channel
%   base_*               wildcard triplet: substitute x/y/z for '*', pool the
%                        three, default metric = speed
%   base_*[metric]       pooled triplet with an explicit metric
%   base_*[angle]        3-D joint angle for left/right ankle, knee or hip
%   {a, b, c}            (cellstr spec) each term resolved separately, never pooled
%   **                   every continuous channel + every event channel, as-is
%   **[metric]           all, pooling complete x/y/z triplets with the metric and
%                        applying the metric to the remaining single channels
%   **[angle]            every valid 3-D ankle / knee / hip angle channel
%
%   Exact match wins: 'left_ankle_x' never resolves to 'left_ankle_x_norm'.
%   Valid metrics: position, velocity, acceleration, speed, angle.
%   [angle] applies only to left/right ankle, knee and hip markers and is
%   computed in 3-D from the marker triplets.
%
% OUTPUTS
%   targets  T x C
%   labels   1 x C cellstr
%   info     .source_names, .metrics, .catalog
%
% Author: Charlotte Bichara

function [targets, labels, info] = csp_resolve_behaviour_spec(signalNames, signalMatrix, ...
        eventNames, eventMatrix, spec, sr)
    signalNames = cellstr(signalNames(:)');
    eventNames  = cellstr(eventNames(:)');
    catalog = [signalNames, eventNames];

    %% normalize spec to a cellstr of terms
    if ischar(spec) || (isstring(spec) && isscalar(spec))
        terms = {char(spec)};
    elseif iscellstr(spec) || isstring(spec) %#ok<ISCLSTR>
        terms = cellstr(spec(:)');
    else
        error('csp_resolve_behaviour_spec:badSpec', ...
            'spec must be a char or a cell array of channel terms.');
    end
    if isempty(terms)
        error('csp_resolve_behaviour_spec:emptySpec', 'spec is empty.');
    end

    %% resolve each term independently and concatenate the columns
    targets = [];
    labels = {};
    sourceNames = {};
    metrics = {};
    for ti = 1:numel(terms)
        [cols, lab, sn, mt] = local_resolve_term(terms{ti}, signalNames, signalMatrix, ...
            eventNames, eventMatrix, catalog, sr);
        targets     = [targets, cols];       %#ok<AGROW>
        labels      = [labels, lab];         %#ok<AGROW>
        sourceNames = [sourceNames, sn];     %#ok<AGROW>
        metrics     = [metrics, mt];         %#ok<AGROW>
    end

    info = struct('source_names', {sourceNames}, 'metrics', {metrics}, 'catalog', {catalog});
end

%% LOCAL_RESOLVE_TERM Dispatch one spec term to the '**', wildcard, or single-name resolver.
function [cols, labels, src, metrics] = local_resolve_term(term, signalNames, signalMatrix, ...
        eventNames, eventMatrix, catalog, sr)
    [base, metric, hasMetric] = local_split_metric(term);

    if strcmp(base, '**')
        [cols, labels, src, metrics] = local_resolve_all(metric, hasMetric, ...
            signalNames, signalMatrix, eventNames, eventMatrix, sr);
    elseif contains(base, '*')
        [cols, labels, src, metrics] = local_resolve_wildcard(base, metric, hasMetric, ...
            signalNames, signalMatrix, sr);
    else
        [cols, labels, src, metrics] = local_resolve_single(base, metric, hasMetric, ...
            signalNames, signalMatrix, eventNames, eventMatrix, catalog, sr);
    end
end

%% LOCAL_SPLIT_METRIC Split a term into its base name and optional trailing [metric].
function [base, metric, hasMetric] = local_split_metric(term)
    term = strtrim(char(term));
    tok = regexp(term, '^(.*)\[([A-Za-z]+)\]$', 'tokens', 'once');
    if isempty(tok)
        base = term;
        metric = '';
        hasMetric = false;
    else
        base = strtrim(tok{1});
        metric = lower(tok{2});
        hasMetric = true;
        if ~ismember(metric, {'position', 'velocity', 'acceleration', 'speed', 'angle'})
            error('csp_resolve_behaviour_spec:badMetric', ...
                ['Unknown metric ''[%s]''. Valid metrics: position, velocity, ' ...
                 'acceleration, speed, angle.'], metric);
        end
    end
end

%% LOCAL_RESOLVE_SINGLE One exact channel name: an event, an angle, or a plain signal.
function [cols, labels, src, metrics] = local_resolve_single(name, metric, hasMetric, ...
        signalNames, signalMatrix, eventNames, eventMatrix, catalog, sr)
    ev = find(strcmp(eventNames, name), 1);
    if ~isempty(ev)
        if hasMetric
            error('csp_resolve_behaviour_spec:metricOnEvent', ...
                'Event channel ''%s'' does not take a [metric].', name);
        end
        cols = eventMatrix(:, ev);
        labels = {name};
        src = {{name}};
        metrics = {'event'};
        return
    end

    if strcmp(metric, 'angle')
        [cols, angleName, angleSources] = local_joint_angle(name, signalNames, signalMatrix);
        labels = {local_label(angleName, metric)};
        src = {angleSources};
        metrics = {metric};
        return
    end

    si = find(strcmp(signalNames, name), 1);
    if isempty(si)
        error('csp_resolve_behaviour_spec:unknownChannel', ...
            'Unknown behaviour ''%s''. Valid names: %s', name, strjoin(catalog, ', '));
    end
    if ~hasMetric
        metric = 'position';
    end
    cols = csp_kinematic_metric(signalMatrix(:, si), metric, sr);
    labels = {local_label(name, metric)};
    src = {{name}};
    metrics = {metric};
end

%% LOCAL_RESOLVE_WILDCARD A base_* triplet: pool x/y/z (or compute an angle) into one column.
function [cols, labels, src, metrics] = local_resolve_wildcard(base, metric, hasMetric, ...
        signalNames, signalMatrix, sr)
    if ~hasMetric
        metric = 'speed';
    end
    if strcmp(metric, 'angle')
        [cols, angleName, angleSources] = local_joint_angle(base, signalNames, signalMatrix);
        labels = {local_label(angleName, metric)};
        src = {angleSources};
        metrics = {metric};
        return
    end

    axesNames = {'x', 'y', 'z'};
    memberNames = cellfun(@(a) strrep(base, '*', a), axesNames, 'UniformOutput', false);
    idx = zeros(1, 3);
    for k = 1:3
        hit = find(strcmp(signalNames, memberNames{k}), 1);
        if isempty(hit)
            error('csp_resolve_behaviour_spec:incompleteTriplet', ...
                'Wildcard ''%s'' needs channels %s; missing ''%s''.', ...
                base, strjoin(memberNames, ', '), memberNames{k});
        end
        idx(k) = hit;
    end
    cols = csp_kinematic_metric(signalMatrix(:, idx), metric, sr);
    labels = {local_label(strrep(base, '*', 'xyz'), metric)};
    src = {memberNames};
    metrics = {metric};
end

%% LOCAL_RESOLVE_ALL '**': every channel, pooling complete triplets when a metric is given.
function [cols, labels, src, metrics] = local_resolve_all(metric, hasMetric, ...
        signalNames, signalMatrix, eventNames, eventMatrix, sr)
    cols = [];
    labels = {};
    src = {};
    metrics = {};

    if hasMetric && strcmp(metric, 'angle')
        [cols, labels, src, metrics] = local_all_angles(signalNames, signalMatrix);
        return
    end

    if ~hasMetric
        % Every channel as-is.
        for si = 1:numel(signalNames)
            cols = [cols, signalMatrix(:, si)];      %#ok<AGROW>
            labels = [labels, signalNames(si)];      %#ok<AGROW>
            src = [src, {signalNames(si)}];          %#ok<AGROW>
            metrics = [metrics, {'position'}];       %#ok<AGROW>
        end
    else
        % Pool complete x/y/z triplets, apply the metric to whatever is left.
        [baseAxis, axisChar, suffix] = local_parse_axis_names(signalNames);
        consumed = false(1, numel(signalNames));
        for si = 1:numel(signalNames)
            if consumed(si) || isempty(axisChar{si})
                continue
            end
            groupKey = [baseAxis{si}, '|', suffix{si}];
            members = find(strcmp(strcat(baseAxis, '|', suffix), groupKey));
            axisSet = axisChar(members);
            if all(ismember({'x', 'y', 'z'}, axisSet))
                xi = members(strcmp(axisChar(members), 'x'));
                yi = members(strcmp(axisChar(members), 'y'));
                zi = members(strcmp(axisChar(members), 'z'));
                trip = [xi(1), yi(1), zi(1)];
                cols = [cols, csp_kinematic_metric(signalMatrix(:, trip), metric, sr)]; %#ok<AGROW>
                labels = [labels, {local_label([baseAxis{si}, '_xyz', suffix{si}], metric)}]; %#ok<AGROW>
                src = [src, {signalNames(trip)}];    %#ok<AGROW>
                metrics = [metrics, {metric}];       %#ok<AGROW>
                consumed(trip) = true;
            end
        end
        for si = 1:numel(signalNames)
            if consumed(si)
                continue
            end
            cols = [cols, csp_kinematic_metric(signalMatrix(:, si), metric, sr)]; %#ok<AGROW>
            labels = [labels, {local_label(signalNames{si}, metric)}];            %#ok<AGROW>
            src = [src, {signalNames(si)}];          %#ok<AGROW>
            metrics = [metrics, {metric}];           %#ok<AGROW>
            consumed(si) = true;
        end
    end

    % Events always pass through as-is.
    for ei = 1:numel(eventNames)
        cols = [cols, eventMatrix(:, ei)];           %#ok<AGROW>
        labels = [labels, eventNames(ei)];           %#ok<AGROW>
        src = [src, {eventNames(ei)}];               %#ok<AGROW>
        metrics = [metrics, {'event'}];              %#ok<AGROW>
    end
end

%% LOCAL_PARSE_AXIS_NAMES Split names into base, x/y/z token and _norm suffix.
function [baseAxis, axisChar, suffix] = local_parse_axis_names(names)
    n = numel(names);
    baseAxis = repmat({''}, 1, n);
    axisChar = repmat({''}, 1, n);
    suffix   = repmat({''}, 1, n);
    for i = 1:n
        tok = regexp(names{i}, '^(.*)_([xyz])(_norm_hip|_norm)?$', 'tokens', 'once');
        if ~isempty(tok)
            baseAxis{i} = tok{1};
            axisChar{i} = tok{2};
            suffix{i}   = tok{3};
        end
    end
end

%% LOCAL_LABEL A display label: bare name for position, 'name [metric]' otherwise.
function lab = local_label(name, metric)
    if strcmp(metric, 'position')
        lab = name;
    else
        lab = sprintf('%s [%s]', name, metric);
    end
end

%% LOCAL_ALL_ANGLES Every valid joint-angle selector found in this recording's channels.
function [cols, labels, src, metrics] = local_all_angles(signalNames, signalMatrix)
    selectors = local_list_angle_selectors(signalNames);
    if isempty(selectors)
        error('csp_resolve_behaviour_spec:noAngleSelectors', ...
            '**[angle] found no valid ankle, knee, or hip angle channels in this recording.');
    end

    cols = [];
    labels = {};
    src = {};
    metrics = {};
    for si = 1:numel(selectors)
        [oneCol, angleName, angleSources] = local_joint_angle(selectors{si}, signalNames, signalMatrix);
        cols = [cols, oneCol];                                    %#ok<AGROW>
        labels = [labels, {local_label(angleName, 'angle')}];     %#ok<AGROW>
        src = [src, {angleSources}];                              %#ok<AGROW>
        metrics = [metrics, {'angle'}];                           %#ok<AGROW>
    end
end

%% LOCAL_LIST_ANGLE_SELECTORS Every (marker, suffix) pair with a complete angle triplet available.
function selectors = local_list_angle_selectors(signalNames)
    [baseAxis, axisChar, suffixes] = local_parse_axis_names(signalNames);
    selectors = {};
    seen = {};
    for si = 1:numel(signalNames)
        if isempty(axisChar{si}) || ~local_is_angle_marker(baseAxis{si})
            continue
        end
        key = [baseAxis{si}, suffixes{si}];
        if ismember(key, seen)
            continue
        end
        if local_angle_available(baseAxis{si}, suffixes{si}, signalNames)
            selectors{end+1} = [baseAxis{si}, '_*', suffixes{si}]; %#ok<AGROW>
            seen{end+1} = key;                                     %#ok<AGROW>
        end
    end
end

%% LOCAL_IS_ANGLE_MARKER True for left/right ankle, knee or hip marker names.
function tf = local_is_angle_marker(markerName)
    tf = ~isempty(regexp(markerName, '^(left|right)_(ankle|knee|hip)$', 'once'));
end

%% LOCAL_ANGLE_AVAILABLE True if every marker triplet the angle needs is present.
function tf = local_angle_available(markerName, suffix, signalNames)
    [side, joint] = local_parse_joint_marker(markerName);
    switch joint
        case 'ankle'
           tf = local_has_triplet([side, '_foot'],  suffix, signalNames) && ...
               local_has_triplet([side, '_ankle'], suffix, signalNames) && ...
               local_has_triplet([side, '_knee'],  suffix, signalNames);
        case 'knee'
           tf = local_has_triplet([side, '_ankle'], suffix, signalNames) && ...
               local_has_triplet([side, '_knee'],  suffix, signalNames) && ...
               local_has_triplet([side, '_hip'],   suffix, signalNames);
        case 'hip'
           tf = local_has_triplet([side, '_knee'], suffix, signalNames) && ...
               local_has_triplet([side, '_hip'],  suffix, signalNames) && ...
               local_has_triplet('back1', suffix, signalNames) && ...
               local_has_triplet('back2', suffix, signalNames);
        otherwise
            tf = false;
    end
end

%% LOCAL_JOINT_ANGLE The 3-D angle at one joint, from its marker triplets.
function [col, labelName, sourceNames] = local_joint_angle(selector, signalNames, signalMatrix)
    [markerName, suffix] = local_parse_angle_selector(selector);
    [side, joint] = local_parse_joint_marker(markerName);

    switch joint
        case 'ankle'
            [foot,  footNames]  = local_require_triplet([side, '_foot'],  suffix, signalNames, signalMatrix);
            [ankle, ankleNames] = local_require_triplet([side, '_ankle'], suffix, signalNames, signalMatrix);
            [knee,  kneeNames]  = local_require_triplet([side, '_knee'],  suffix, signalNames, signalMatrix);
            col = local_angle_between(ankle - foot, knee - ankle, false);
            sourceNames = [footNames, ankleNames, kneeNames];
        case 'knee'
            [ankle, ankleNames] = local_require_triplet([side, '_ankle'], suffix, signalNames, signalMatrix);
            [knee,  kneeNames]  = local_require_triplet([side, '_knee'],  suffix, signalNames, signalMatrix);
            [hip,   hipNames]   = local_require_triplet([side, '_hip'],   suffix, signalNames, signalMatrix);
            col = local_angle_between(knee - ankle, hip - knee, false);
            sourceNames = [ankleNames, kneeNames, hipNames];
        case 'hip'
            [knee,  kneeNames]  = local_require_triplet([side, '_knee'], suffix, signalNames, signalMatrix);
            [hip,   hipNames]   = local_require_triplet([side, '_hip'],  suffix, signalNames, signalMatrix);
            [back1, back1Names] = local_require_triplet('back1', suffix, signalNames, signalMatrix);
            [back2, back2Names] = local_require_triplet('back2', suffix, signalNames, signalMatrix);
            col = local_angle_between(hip - knee, back2 - back1, true);
            sourceNames = [kneeNames, hipNames, back1Names, back2Names];
        otherwise
            error('csp_resolve_behaviour_spec:badAngleMarker', ...
                '[angle] only applies to ankle, knee, and hip markers.');
    end

    sourceNames = unique(sourceNames, 'stable');
    labelName = [markerName, suffix];
end

%% LOCAL_PARSE_ANGLE_SELECTOR Extract the marker name and _norm suffix from an [angle] selector.
function [markerName, suffix] = local_parse_angle_selector(selector)
    selector = strtrim(char(selector));
    suffix = '';

    if contains(selector, '*')
        probe = strrep(selector, '*', 'x');
        [baseAxis, axisChar, suffixes] = local_parse_axis_names({probe});
        if isempty(axisChar{1})
            error('csp_resolve_behaviour_spec:badAngleSelector', ...
                '[angle] needs a valid marker selector, e.g. left_ankle_*_norm[angle].');
        end
        markerName = baseAxis{1};
        suffix = suffixes{1};
        return
    end

    [baseAxis, axisChar, suffixes] = local_parse_axis_names({selector});
    if ~isempty(axisChar{1})
        markerName = baseAxis{1};
        suffix = suffixes{1};
        return
    end

    tok = regexp(selector, '^((left|right)_(ankle|knee|hip))(_norm_hip|_norm)?$', 'tokens', 'once');
    if isempty(tok)
        error('csp_resolve_behaviour_spec:badAngleSelector', ...
            ['[angle] only applies to left/right ankle, knee, or hip markers, ' ...
             'e.g. left_ankle_*_norm[angle].']);
    end
    markerName = tok{1};
    if numel(tok) >= 4
        suffix = tok{4};
    end
end

%% LOCAL_PARSE_JOINT_MARKER Split 'left_ankle' into side='left', joint='ankle'.
function [side, joint] = local_parse_joint_marker(markerName)
    tok = regexp(markerName, '^(left|right)_(ankle|knee|hip)$', 'tokens', 'once');
    if isempty(tok)
        error('csp_resolve_behaviour_spec:badAngleMarker', ...
            '[angle] only applies to left/right ankle, knee, and hip markers.');
    end
    side = tok{1};
    joint = tok{2};
end

%% LOCAL_REQUIRE_TRIPLET A marker's x/y/z columns, erroring with the expected names if incomplete.
function [data, memberNames] = local_require_triplet(markerName, suffix, signalNames, signalMatrix)
    [memberNames, idx] = local_triplet_lookup(markerName, suffix, signalNames);
    if isempty(idx)
        expected = local_triplet_names(markerName, suffix);
        error('csp_resolve_behaviour_spec:missingAngleMarker', ...
            '[angle] needs channels %s.', strjoin(expected, ', '));
    end
    data = signalMatrix(:, idx);
end

%% LOCAL_HAS_TRIPLET True if a marker's x/y/z columns are all present.
function tf = local_has_triplet(markerName, suffix, signalNames)
    [~, idx] = local_triplet_lookup(markerName, suffix, signalNames);
    tf = ~isempty(idx);
end

%% LOCAL_TRIPLET_LOOKUP Column indices of a marker's x/y/z channels, or empty if incomplete.
function [memberNames, idx] = local_triplet_lookup(markerName, suffix, signalNames)
    memberNames = local_triplet_names(markerName, suffix);
    idx = zeros(1, 3);
    for k = 1:3
        hit = find(strcmp(signalNames, memberNames{k}), 1);
        if isempty(hit)
            memberNames = {};
            idx = [];
            return
        end
        idx(k) = hit;
    end
end

%% LOCAL_TRIPLET_NAMES The three expected x/y/z channel names for a marker.
function memberNames = local_triplet_names(markerName, suffix)
    axesNames = {'x', 'y', 'z'};
    memberNames = cellfun(@(a) sprintf('%s_%s%s', markerName, a, suffix), ...
        axesNames, 'UniformOutput', false);
end

%% LOCAL_ANGLE_BETWEEN The angle in degrees between two 3-D vector series.
% treatSecondAsLine folds the angle into [0, 90] degrees, for the hip case where
% the second vector is an axis (back1->back2) rather than a directed limb segment.
function ang = local_angle_between(v1, v2, treatSecondAsLine)
    dotProd = sum(v1 .* v2, 2);
    denom = sqrt(sum(v1.^2, 2)) .* sqrt(sum(v2.^2, 2));
    cosTheta = dotProd ./ denom;
    if treatSecondAsLine
        cosTheta = abs(cosTheta);
    end
    cosTheta = max(-1, min(1, cosTheta));
    ang = acosd(cosTheta);
    ang(~isfinite(denom) | denom <= eps) = NaN;
end

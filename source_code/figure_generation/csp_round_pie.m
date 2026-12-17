%% CSP_ROUND_PIE A pie with no exploded slices, "label (n, pct%)" everywhere, and room around it for text.
%
%   p = csp_round_pie(ax, sliceCounts, baseLabels)
%   p = csp_round_pie(..., 'font_scale', 0.85)
%   p = csp_round_pie(..., 'stack_all_labels', true)
%
% No slice is pulled out regardless of size, so the pie itself stays a single
% clean circle; small slices get their room from shrinking the pie relative to
% the axes (via xlim/ylim) rather than from separating wedges.
%
% pie() places every label at the same radius, on its slice's bisector angle,
% and text always reads horizontally. Pushing a label further out along its
% own angle mostly moves it vertically for near-vertical slices, so two or
% more small slices packed into one narrow angular band still collide no
% matter how far out they go. Those get routed into a vertical list on
% whichever side of the pie they fall, each with a thin leader line back to
% its slice, which is the one placement that scales with however many small
% slices happen to be crowded together. Slices that don't collide keep pie()'s
% normal in-place label, which has room by construction.
%
% Returns the same handle vector pie() does -- [patch1 text1 patch2 text2 ...]
% -- so callers set FaceColor per slice exactly as they would after a bare
% pie() call.
%
% Author: Charlotte Bichara, Antoine Valera

function p = csp_round_pie(ax, sliceCounts, baseLabels, varargin)
    opts = csp_parse_options(struct('font_scale', 1, 'stack_all_labels', false), ...
        'csp_round_pie', varargin);
    validateattributes(opts.font_scale, {'numeric'}, {'scalar', 'positive', 'finite'});
    total = sum(sliceCounts);
    pct = 100 * sliceCounts / total;
    labels = arrayfun(@(i) sprintf('%s (%d, %.0f%%)', baseLabels{i}, ...
        sliceCounts(i), pct(i)), 1:numel(sliceCounts), 'UniformOutput', false);
    p = pie(ax, sliceCounts, labels);
    patches = p(1:2:end);
    labelHandles = p(2:2:end);
    [labelHandles.Interpreter] = deal('none');
    if opts.font_scale ~= 1
        labelFontSize = labelHandles(1).FontSize * opts.font_scale;
        [labelHandles.FontSize] = deal(labelFontSize);
    end

    % Resolve the final axes geometry before measuring label extents.  The
    % collision detector works in data units; measuring against pie()'s
    % temporary tight limits and then widening the axes afterwards can turn
    % two apparently separate labels into an overlap at export time.
    xlim(ax, [-2.3, 2.3]);
    ylim(ax, [-1.5, 1.5]);
    axis(ax, 'equal');
    axis(ax, 'off');

    % Route a label into the side stack only if it actually collides with a
    % neighbour in place, judged from the rendered text extents themselves
    % rather than a fixed percentage cutoff -- two adjacent slices can collide
    % at 13% and 8% just as easily as at 5% and 1%, and a magnitude threshold
    % either misses those or needlessly moves labels that already had room.
    drawnow;
    if opts.stack_all_labels
        needsStack = true(1, numel(labelHandles));
    else
        needsStack = local_colliding_labels(labelHandles, pct);
    end
    theta = arrayfun(@(k) local_wedge_angle(patches(k)), 1:numel(patches));
    sideOf = sign(cos(theta));
    sideOf(sideOf == 0) = 1;

    hold(ax, 'on');
    for side = [-1, 1]
        idx = find(needsStack & sideOf == side);
        if isempty(idx)
            continue
        end
        % top to bottom, so leader lines fan out without crossing
        [~, ord] = sort(sin(theta(idx)), 'descend');
        idx = idx(ord);
        yStack = linspace(1.15, -1.15, numel(idx) + 2);
        yStack = yStack(2:end-1);
        if side < 0
            align = 'right';
        else
            align = 'left';
        end
        for k = 1:numel(idx)
            i = idx(k);
            labelHandles(i).Visible = 'off';
            xEdge = 1.05 * cos(theta(i));
            yEdge = 1.05 * sin(theta(i));
            xLabel = side * 1.75;
            plot(ax, [xEdge, xLabel - side * 0.05], [yEdge, yStack(k)], '-', ...
                'Color', [0.55 0.55 0.55], 'LineWidth', 0.5);
            text(ax, xLabel, yStack(k), labels{i}, 'Interpreter', 'none', ...
                'HorizontalAlignment', align, 'FontSize', labelHandles(i).FontSize);
        end
    end
    hold(ax, 'off');

end

%% LOCAL_COLLIDING_LABELS Which in-place pie labels overlap a neighbour's bounding box.
% All pairs, not just adjacent slices: with several small slices in a row, two
% labels two apart in slice order can still collide once the ones between them
% are thin enough, and an adjacent-only check would miss it. Of a colliding
% pair, only the smaller-share slice is marked, so a big slice's label never
% moves just because a small neighbour crowded it.
function needsStack = local_colliding_labels(labelHandles, pct)
    n = numel(labelHandles);
    extents = cell2mat(arrayfun(@(h) h.Extent, labelHandles(:), 'UniformOutput', false));
    needsStack = false(1, n);
    for i = 1:n
        for j = i+1:n
            if local_boxes_overlap(extents(i, :), extents(j, :))
                if pct(i) <= pct(j)
                    needsStack(i) = true;
                else
                    needsStack(j) = true;
                end
            end
        end
    end
end

%% LOCAL_BOXES_OVERLAP Axis-aligned overlap test for two [x y w h] extents.
function tf = local_boxes_overlap(a, b)
    tf = a(1) < b(1) + b(3) && b(1) < a(1) + a(3) && ...
         a(2) < b(2) + b(4) && b(2) < a(2) + a(4);
end

%% LOCAL_WEDGE_ANGLE The bisector angle of a pie wedge, from its patch vertices.
function theta = local_wedge_angle(patchHandle)
    x = patchHandle.XData;
    y = patchHandle.YData;
    onEdge = hypot(x, y) > 0.5;
    theta = atan2(mean(y(onEdge)), mean(x(onEdge)));
end

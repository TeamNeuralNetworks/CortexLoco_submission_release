%% CSP_FIG_KINEMATIC_GROUP_PIE Kinematic PLS channel-preference summary by condition.
%
%   figHandle = csp_fig_kinematic_group_pie(resultsList, style)
%   figHandle = csp_fig_kinematic_group_pie(resultsList, style, 'condition', 'runway')
%
% This is the continuous-kinematics counterpart of Fig. 5E.  It deliberately
% keeps only the first three PLS panels: channels reached per neuron, all
% recorded neurons, and preferred channel among significant neurons.  The two
% PSTH intersection panels in Fig. 5E do not apply to joint-angle targets.
%
% When both Runway and Ladder results are supplied, each condition's version
% reports chi-square homogeneity p-values and marks Holm-adjusted Fisher-exact
% differences with white stars, just as Fig. 5E does.

function figHandle = csp_fig_kinematic_group_pie(resultsList, style, varargin)
    arguments
        resultsList
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('condition', '', 'correction', 'auto'), ...
        'csp_fig_kinematic_group_pie', varargin);

    figHandle = csp_fig_group_pie(resultsList, style, ...
        'condition', opts.condition, 'correction', opts.correction, ...
        'psth_panels', false, ...
        'stack_all_pie_labels', true, ...
        'figure_name', 'Fig. 6E kinematic channel preference summary');
end

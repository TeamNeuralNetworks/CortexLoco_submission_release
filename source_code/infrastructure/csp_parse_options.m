%% CSP_PARSE_OPTIONS Name/value options with an error that says what is valid.
%
%   opts = csp_parse_options(struct('save', true), 'csp_run_psth', varargin)
%   opts = csp_parse_options(defaults, name, varargin, 'Extra guidance.')
%
% Every entry point in the project takes trailing name/value pairs and each one
% used to reimplement the same six lines. They all rejected an unknown name with
% nothing but the name back, which is the least useful moment to say least: the
% caller has just guessed an option, and the one thing they need is the list they
% should have guessed from.
%
% HINT is appended to that error. Use it where the wrong guess is predictable and
% has a specific answer -- an analysis asked to draw, for instance, where the
% right response is not a different option name but a different function.
%
% Names are matched case-insensitively, as everywhere else in the project.
%
% Author: Charlotte Bichara, Antoine Valera

function opts = csp_parse_options(defaults, funcName, args, hint)
    arguments
        defaults struct        % name -> default value
        funcName (1,:) char    % caller's name, used in error identifiers
        args cell              % the caller's varargin, name/value pairs
        hint (1,:) char = ''   % optional extra guidance appended to an error
    end

    %% start from the defaults; overrides are applied on top
    opts = defaults;

    %% reject a malformed (odd-length) argument list up front
    % Errors are thrown as the caller so the stack points at the offending call
    % rather than at this file, which is what the user has to edit.
    if mod(numel(args), 2) ~= 0
        local_raise(funcName, 'badOptions', ...
            sprintf(['Options must be name/value pairs; got %d trailing ' ...
                     'argument(s). Valid names: %s.'], ...
                    numel(args), local_list(defaults)));
    end

    %% walk the name/value pairs, matching case-insensitively
    valid = fieldnames(defaults);
    for i = 1:2:numel(args)
        if ~(ischar(args{i}) || (isstring(args{i}) && isscalar(args{i})))
            local_raise(funcName, 'badOptionName', ...
                sprintf(['Option %d is not a name. Options are name/value pairs; ' ...
                         'valid names: %s.'], (i + 1) / 2, local_list(defaults)));
        end
        key = lower(char(args{i}));
        match = find(strcmpi(valid, key), 1);
        if isempty(match)
            local_raise(funcName, 'badOption', ...
                sprintf('Unknown option ''%s''. Valid names: %s.%s', ...
                        key, local_list(defaults), local_hint(hint)));
        end
        opts.(valid{match}) = args{i + 1};
    end
end

%% LOCAL_RAISE Throw with the caller's identifier and no further formatting.
% The message is already assembled, so it must not be reinterpreted as a format
% string -- an option value containing a percent sign would otherwise garble the
% error that is trying to explain it.
function local_raise(funcName, tag, message)
    throwAsCaller(MException(sprintf('%s:%s', funcName, tag), '%s', message));
end

%% LOCAL_LIST Comma-joined field names of the defaults struct, for error text.
function text = local_list(defaults)
    text = strjoin(fieldnames(defaults)', ', ');
end

%% LOCAL_HINT Format the optional hint with a leading newline, or return empty.
function text = local_hint(hint)
    if isempty(hint)
        text = '';
    else
        text = sprintf('\n%s', hint);
    end
end

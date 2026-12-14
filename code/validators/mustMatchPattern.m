function mustMatchPattern(str, pattern)
% mustMatchPattern - Validates that every string matches a specified pattern.
%
% Syntax:
%   mustMatchPattern(str, pattern)
%
% Input Arguments:
%   str     - The strings to be validated. An empty array is an unset
%             value and passes.
%   pattern - The regular expression pattern that each string must match.

    isValid = all(arrayfun(@(s) ~isempty(regexp(s, pattern, "once")), str));
    assert(isValid, ...
        'OPENMINDS_MATLAB:PropertyValidators:TextDoesNotMatchPattern', ...
        '\nString must match the following pattern: %s', pattern)
end

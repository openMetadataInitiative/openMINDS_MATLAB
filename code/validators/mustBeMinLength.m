function mustBeMinLength(value, minLength)
% mustBeMinLength - Validate that a non-empty list has at least minLength items
%
% Syntax:
%   mustBeMinLength(value, minLength)
%
% A list that is too short is reported through
% openminds.internal.validator.ValidationContext.reportViolation, which
% raises the error, or records it on the node while
% StructAdapter.fromStruct reads the node with KeepInvalidValues set.

    if isempty(value); return; end

    if length(value) < minLength
        openminds.internal.validator.ValidationContext.reportViolation( ...
            "OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort", ...
            sprintf("Must be an array of minimum %d items", minLength))
    end
end

function mustBeMaxLength(value, maxLength)
% mustBeMaxLength - Validate that a list has at most maxLength items
%
% Syntax:
%   mustBeMaxLength(value, maxLength)
%
% A list that is too long is reported through
% openminds.internal.validator.ValidationContext.reportViolation, which
% raises the error, or records it on the node while
% StructAdapter.fromStruct reads the node with KeepInvalidValues set.

    if isempty(value); return; end

    if length(value) > maxLength
        openminds.internal.validator.ValidationContext.reportViolation( ...
            "OPENMINDS_MATLAB:PropertyValidators:ListIsTooLong", ...
            sprintf("Must be an array of maximum %d items", maxLength))
    end
end

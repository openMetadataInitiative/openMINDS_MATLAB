function mustBeMaxLength(value, maxLength)
% mustBeMaxLength - Validate that a list has at most maxLength items
%
% Syntax:
%   mustBeMaxLength(value, maxLength)
%
% While StructAdapter.fromStruct reads a node with KeepInvalidListValues
% set, a list that is too long is recorded on the node instead of raising
% an error (see openminds.internal.validator.ListRuleTolerance).

    if isempty(value); return; end

    if length(value) > maxLength
        if openminds.internal.validator.ListRuleTolerance.tolerate("maxItems", value)
            return
        end
        error(...
            'OPENMINDS_MATLAB:PropertyValidators:ListIsTooLong', ...
            'Must be an array of maximum %d items', maxLength)
    end
end

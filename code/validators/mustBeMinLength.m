function mustBeMinLength(value, minLength)
% mustBeMinLength - Validate that a non-empty list has at least minLength items
%
% Syntax:
%   mustBeMinLength(value, minLength)
%
% While StructAdapter.fromStruct reads a node with KeepInvalidListValues
% set, a list that is too short is recorded on the node instead of raising
% an error (see openminds.internal.validator.ListRuleTolerance).

    if isempty(value); return; end

    if length(value) < minLength
        if openminds.internal.validator.ListRuleTolerance.tolerate("minItems", value)
            return
        end
        error(...
            'OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort', ...
            'Must be an array of minimum %d items', minLength)
    end
end

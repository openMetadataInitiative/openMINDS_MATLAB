function mustBeListOfUniqueItems(value)
% mustBeListOfUniqueItems - Validate that the input is a list of unique items
%
% Syntax:
%   mustBeListOfUniqueItems(value)
%
% Input Arguments:
%   value - The input to be validated; can be an array of typed instances,
%           strings or other native data types.
%
% Note: If input is a list of typed metadata instances, equality is
% determined by comparing the identifiers of the instances.
%
% A list that repeats an item is reported through
% openminds.internal.validator.ValidationContext.reportViolation, which
% raises the error, or records it on the node while
% StructAdapter.fromStruct reads the node with KeepInvalidValues set.

    if isempty(value); return; end

    if openminds.utility.isMixedInstance(value)
        value = arrayfun(@(v) v.Instance, value, 'uni', 0);
        instanceTypes = cellfun(@(v) class(v), value, 'UniformOutput', 0);
        uniqueInstanceTypes = unique(instanceTypes);

        % All types are checked before reporting, so that a list which
        % repeats instances of several types is reported once.
        isUnique = true;
        for instanceType = uniqueInstanceTypes
            isOfThisType = strcmp(instanceTypes, instanceType);
            valuesOfThisType = [value{isOfThisType}];

            if isstruct(valuesOfThisType) % Instance is a struct with id, i.e unresolved link
                assertValidMixedTypeReference(valuesOfThisType)
            end
            isUnique = isUnique && hasUniqueIdentifiers(valuesOfThisType);
        end
        if ~isUnique
            reportRepeatedInstances()
        end

    elseif openminds.utility.isInstance(value)
        if ~hasUniqueIdentifiers(value)
            reportRepeatedInstances()
        end

    else % Any other data type
        if ~isequaln(sort(value), unique(value))
            reportRepeatedValues()
        end
    end
end

function assertValidMixedTypeReference(structure)
    assert(isfield(structure, 'id'), ...
        'OPENMINDS_MATLAB:PropertyValidator:InvalidMixedTypeReference', ...
        ['Expected an unresolved reference of a mixed type instance ', ...
        'to be a structure with an "id" field.'])
end

function tf = hasUniqueIdentifiers(instances)
    % Extract all instance identifiers to a string array. Individual ids
    % can be char or string type.
    instanceIdentifiers = arrayfun(@(i) string(i.id), instances);
    tf = isequal(instanceIdentifiers, unique(instanceIdentifiers, 'stable'));
end

function reportRepeatedInstances()
    openminds.internal.validator.ValidationContext.reportViolation( ...
        "OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique", ...
        "Value must be an array of unique instances")
end

function reportRepeatedValues()
    openminds.internal.validator.ValidationContext.reportViolation( ...
        "OPENMINDS_MATLAB:PropertyValidator:ValuesMustBeUnique", ...
        "Value must be an array of unique elements")
end

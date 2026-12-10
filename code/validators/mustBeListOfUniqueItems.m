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
% While StructAdapter.fromStruct reads a node with KeepInvalidListValues
% set, a list that repeats an item is recorded on the node instead of
% raising an error (see openminds.internal.validator.ListRuleTolerance).

    if isempty(value); return; end

    if openminds.utility.isMixedInstance(value)
        instances = arrayfun(@(v) v.Instance, value, 'uni', 0);
        instanceTypes = cellfun(@(v) class(v), instances, 'UniformOutput', 0);
        uniqueInstanceTypes = unique(instanceTypes);

        isUnique = true;
        for instanceType = uniqueInstanceTypes
            isOfThisType = strcmp(instanceTypes, instanceType);
            valuesOfThisType = [instances{isOfThisType}];

            if isstruct(valuesOfThisType) % Instance is a struct with id, i.e unresolved link
                assertValidMixedTypeReference(valuesOfThisType)
            end
            isUnique = isUnique && hasUniqueIdentifiers(valuesOfThisType);
        end
        assertUniqueInstances(isUnique, value)

    elseif openminds.utility.isInstance(value)
        assertUniqueInstances(hasUniqueIdentifiers(value), value)

    else % Any other data type
        assertUniqueValues(value)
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

function assertUniqueInstances(isUnique, value)
    if isUnique || openminds.internal.validator.ListRuleTolerance.tolerate("uniqueItems", value)
        return
    end
    error('OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique', ...
        'Value must be an array of unique instances');
end

function assertUniqueValues(values)
    isUnique = isequaln(sort(values), unique(values));
    if isUnique || openminds.internal.validator.ListRuleTolerance.tolerate("uniqueItems", values)
        return
    end
    error('OPENMINDS_MATLAB:PropertyValidator:ValuesMustBeUnique', ...
        'Value must be an array of unique elements');
end

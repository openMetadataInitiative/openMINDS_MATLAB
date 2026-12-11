function mismatches = findValueTypeMismatches(node, className)
% findValueTypeMismatches - Property values of a decoded node whose JSON type the schema does not allow
%
%   mismatches = openminds.internal.serializer.jsonld.findValueTypeMismatches(node, className)
%   compares the value of each property of node, a JSON-LD node decoded by
%   jsondecode, with the type that the class className declares for the
%   property. It returns one description for each value of the wrong JSON
%   type, such as:
%
%       property "name" holds a number where the schema expects a string
%
%   The JSON type a property expects follows from its declaration:
%   string and datetime properties hold strings, double and int64
%   properties hold numbers, and properties declared with an openMINDS
%   class hold objects (an embedded node or a link). A property that is
%   not restricted to one value holds an array of these.
%
%   Embedded nodes are checked with the class of their type, and their
%   properties are named by path, such as "copyright.year" or
%   "contribution(2).type".
%
%   The check is made on the decoded node because assigning a value to a
%   property converts it: the number 42 assigned to a string property
%   becomes "42", so the instance no longer shows the JSON type.
%
%   An array property that holds a single number or object of the item
%   type is accepted. jsondecode decodes a one-element array of numbers or
%   of objects to the item itself, so the two cannot be told apart. A
%   single string, which decodes differently from an array of one string,
%   is reported.
%
%   Empty values (null, "" and []) are not checked. fromStruct does not
%   assign them.
%
%   Fields that name no property of the class are not checked. The
%   deserializer reports them as dropped properties.
%
%   See also openminds.base.Deserializer, jsondecode

    arguments
        node (1,1) struct
        className (1,1) string
    end

    mismatches = checkNode(node, className, "");
end

function mismatches = checkNode(node, className, pathPrefix)
% Descriptions of the values of one decoded node that have the wrong JSON type.

    mismatches = strings(1, 0);
    metaType = openminds.introspection.fromClassName(className);

    fieldNames = reshape(string(fieldnames(node)), 1, []);
    propertyNames = metaType.getPropertyNamesFromFieldNames(fieldNames);

    for i = find(ismember(propertyNames, metaType.PropertyNames))
        value = node.(fieldNames(i));
        if isempty(value)
            continue
        end

        propertyName = propertyNames(i);
        path = pathPrefix + propertyName;
        itemType = expectedItemType(metaType, propertyName);
        if itemType == ""
            continue
        end
        isList = ~metaType.isPropertyValueScalar(propertyName);

        mismatch = describeMismatch(value, itemType, isList);
        if mismatch ~= ""
            mismatches(end+1) = sprintf('property "%s" holds %s', path, mismatch); %#ok<AGROW>
        elseif itemType == "object" && metaType.isPropertyWithEmbeddedType(propertyName)
            embeddedTypes = metaType.listEmbeddedTypesForProperty(propertyName);
            mismatches = [mismatches, checkEmbeddedNodes(value, embeddedTypes, path)]; %#ok<AGROW>
        end
    end
end

function mismatches = checkEmbeddedNodes(value, embeddedTypes, path)
% Check each embedded node of a property value with the class of its type.

    mismatches = strings(1, 0);
    if iscell(value)
        items = reshape(value, 1, []);
    else
        items = num2cell(reshape(value, 1, []));
    end

    for i = 1:numel(items)
        itemClassName = embeddedClassName(items{i}, embeddedTypes);
        if itemClassName == ""
            continue
        end

        if isscalar(items)
            itemPath = path + ".";
        else
            itemPath = sprintf("%s(%d).", path, i);
        end
        mismatches = [mismatches, checkNode(items{i}, itemClassName, itemPath)]; %#ok<AGROW>
    end
end

function className = embeddedClassName(item, embeddedTypes)
% The class of the embedded type an embedded node is an instance of.
%
%   A node is matched to an embedded type by the last segment of its
%   @type. Without an @type, a property with one embedded type gives that
%   type. A node that matches no type is not checked: building the
%   instance reports it.

    className = "";
    if isfield(item, "at_type") && (ischar(item.at_type) || isstring(item.at_type))
        typeName = regexprep(string(item.at_type), ".*/", "");
        embeddedTypeNames = regexprep(embeddedTypes, ".*\.", "");
        isMatch = embeddedTypeNames == typeName;
        if any(isMatch)
            className = embeddedTypes(find(isMatch, 1));
        end
    elseif ~isfield(item, "at_type") && isscalar(embeddedTypes)
        className = embeddedTypes;
    end
end

function itemType = expectedItemType(metaType, propertyName)
% The JSON type of the values a property holds: "string", "number" or "object".
%
%   Returns "" for a property declared with a class that has no JSON
%   counterpart here, which is then not checked.

    metaProperty = findobj(metaType.MetaClassHandle.PropertyList, "Name", propertyName);
    itemType = "";
    if isempty(metaProperty.Validation) || isempty(metaProperty.Validation.Class)
        return
    end

    declaredClass = string(metaProperty.Validation.Class.Name);
    if ismember(declaredClass, ["string", "datetime"])
        itemType = "string";
    elseif ismember(declaredClass, ["double", "int64"])
        itemType = "number";
    elseif startsWith(declaredClass, "openminds.")
        itemType = "object";
    end
end

function mismatch = describeMismatch(value, itemType, isList)
% How a decoded value differs from the JSON type a property expects, or "".

    if isList
        expected = "an array of " + itemType + "s";
        valueType = jsonType(value);
        if valueType == "array"
            if iscell(value)
                itemTypes = string(cellfun(@jsonType, value, UniformOutput=false));
            else
                % A numeric, logical or struct array holds items of one type.
                itemTypes = jsonType(value(1));
            end
            wrongItemTypes = unique(itemTypes(itemTypes ~= itemType), "stable");
            isMismatch = ~isempty(wrongItemTypes);
            received = "an array with " + strjoin(withArticle(wrongItemTypes), " and ");
        else
            isMismatch = valueType ~= itemType || ~ismember(valueType, ["number", "boolean", "object"]);
            received = withArticle(valueType);
        end
    else
        expected = withArticle(itemType);
        received = withArticle(jsonType(value));
        isMismatch = jsonType(value) ~= itemType;
    end

    if isMismatch
        mismatch = sprintf("%s where the schema expects %s", received, expected);
    else
        mismatch = "";
    end
end

function type = jsonType(value)
% The JSON type of a value as jsondecode decodes it.
%
%   A JSON array decodes to a cell array, or to a numeric, logical or
%   struct array when its items share one type. It decodes to the item
%   itself when it holds one number, boolean or object. null decodes to
%   an empty double.

    if ischar(value)
        type = "string";
    elseif iscell(value) || numel(value) > 1
        type = "array";
    elseif isa(value, "double") && isempty(value)
        type = "null";
    elseif isnumeric(value)
        type = "number";
    elseif islogical(value)
        type = "boolean";
    elseif isstruct(value)
        type = "object";
    else
        type = string(class(value));
    end
end

function phrases = withArticle(types)
% Prefix each JSON type name with "a" or "an", except null.

    phrases = strings(size(types));
    for i = 1:numel(types)
        if types(i) == "null"
            phrases(i) = types(i);
        elseif startsWith(types(i), ["a", "e", "i", "o", "u"])
            phrases(i) = "an " + types(i);
        else
            phrases(i) = "a " + types(i);
        end
    end
end

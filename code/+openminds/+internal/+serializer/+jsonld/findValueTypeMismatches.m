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
%   string and datetime properties hold strings, double properties hold
%   numbers, int64 properties hold integers (numbers without a fractional
%   part), and properties declared with an openMINDS class hold objects
%   (an embedded node or a link). A property that is not restricted to one
%   value holds an array of these.
%
%   Properties are named as the schema names them, such as "z-stepSize"
%   for the property zStepSize. Embedded nodes are checked with the class
%   of their type, and their properties are named by path, such as
%   "copyright.year". The path gives the position of the node when the
%   property holds a list, such as "contribution(2).type".
%
%   The check is made on the decoded node because assigning a value to a
%   property converts it: the number 42 assigned to a string property
%   becomes "42", so the instance no longer shows the JSON type.
%
%   jsondecode decodes a one-element array of numbers or of objects to the
%   item itself, so the two cannot be told apart. An array property that
%   holds a single number or object of its item type is therefore
%   accepted, and so is a one-element array of a number or an object given
%   to a property that holds one value. A single string and an array of
%   one string decode differently, and both are checked.
%
%   null and [] are not checked. Both decode to an empty double, which
%   fromStruct does not assign. An empty string is checked as a string:
%   fromStruct assigns it to a string property. A null inside an array of
%   numbers is not seen as null: jsondecode decodes it to NaN, which is a
%   number.
%
%   Fields that name no property of the class are not checked. On the node
%   itself the deserializer reports them as dropped properties; inside an
%   embedded node they are dropped without a report.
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
        if jsonType(value) == "null"
            continue
        end

        propertyName = propertyNames(i);
        propertyPath = pathPrefix + metaType.getSchemaPropertyName(propertyName);
        itemType = expectedItemType(metaType, propertyName);
        if itemType == ""
            continue
        end
        isList = ~metaType.isPropertyValueScalar(propertyName);

        mismatch = describeMismatch(value, itemType, isList);
        if mismatch ~= ""
            mismatches(end+1) = sprintf('property "%s" holds %s', propertyPath, mismatch); %#ok<AGROW>
        elseif itemType == "object" && metaType.isPropertyWithEmbeddedType(propertyName)
            embeddedTypes = metaType.listEmbeddedTypesForProperty(propertyName);
            mismatches = [mismatches, ...
                checkEmbeddedNodes(value, embeddedTypes, propertyPath, isList)]; %#ok<AGROW>
        end
    end
end

function mismatches = checkEmbeddedNodes(value, embeddedTypes, propertyPath, isList)
% Check each embedded node of a property value with the class of its type.
%
%   The path of a node carries its position when the property holds a
%   list. A list of one node decodes to the node itself, so isList is what
%   the schema allows for the property, not what was decoded.

    mismatches = strings(1, 0);
    items = listItems(value);

    for i = 1:numel(items)
        itemClassName = embeddedClassName(items{i}, embeddedTypes);
        if itemClassName == ""
            continue
        end

        if isList
            itemPath = sprintf("%s(%d).", propertyPath, i);
        else
            itemPath = propertyPath + ".";
        end
        mismatches = [mismatches, checkNode(items{i}, itemClassName, itemPath)]; %#ok<AGROW>
    end
end

function className = embeddedClassName(item, embeddedTypes)
% The class of the embedded type an embedded node is an instance of.
%
%   A property with one embedded type gives that type, whatever the
%   @type of the node says. For a property with several embedded types,
%   the node is matched by the last segment of its @type. A node that
%   matches none of several types is not checked here.

    className = "";
    if isscalar(embeddedTypes)
        className = embeddedTypes;
    elseif isfield(item, "at_type") && (ischar(item.at_type) || isstring(item.at_type))
        typeName = regexprep(string(item.at_type), ".*/", "");
        embeddedTypeNames = regexprep(embeddedTypes, ".*\.", "");
        isMatch = embeddedTypeNames == typeName;
        if any(isMatch)
            className = embeddedTypes(find(isMatch, 1));
        end
    end
end

function itemType = expectedItemType(metaType, propertyName)
% The JSON type of the values a property holds: "string", "number", "integer" or "object".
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
    elseif declaredClass == "double"
        itemType = "number";
    elseif declaredClass == "int64"
        itemType = "integer";
    elseif startsWith(declaredClass, "openminds.")
        itemType = "object";
    end
end

function mismatch = describeMismatch(value, itemType, isList)
% How a decoded value differs from the JSON type a property expects, or "".

    if isList
        expected = "an array of " + itemType + "s";
        valueType = jsonTypeAs(value, itemType);
        if valueType == "array"
            itemTypes = string(cellfun(@(item) jsonTypeAs(item, itemType), listItems(value), ...
                UniformOutput=false));
            wrongItemTypes = unique(itemTypes(itemTypes ~= itemType), "stable");
            isMismatch = ~isempty(wrongItemTypes);
            received = "an array with " + strjoin(withArticle(wrongItemTypes), " and ");
        else
            % A single string is not an array of one string; see the help.
            isMismatch = valueType ~= itemType || valueType == "string";
            received = withArticle(valueType);
        end
    else
        valueType = jsonTypeAs(value, itemType);
        expected = withArticle(itemType);
        received = withArticle(valueType);
        isMismatch = valueType ~= itemType;
    end

    if isMismatch
        mismatch = sprintf("%s where the schema expects %s", received, expected);
    else
        mismatch = "";
    end
end

function valueType = jsonTypeAs(value, expectedType)
% The JSON type of a decoded value, with a whole number read as an integer where an integer is expected.

    valueType = jsonType(value);
    if valueType == "number" && expectedType == "integer" && value == round(value)
        valueType = "integer";
    end
end

function valueType = jsonType(value)
% The JSON type of a value as jsondecode decodes it.
%
%   A JSON array decodes to a cell array, or to a numeric, logical or
%   struct array when its items share one type. It decodes to the item
%   itself when it holds one number, boolean or object. null and an
%   empty array decode to an empty double, and both are given as "null".
%   A null inside an array of numbers decodes to NaN. An empty string
%   decodes to an empty char. jsondecode gives no other classes.

    if ischar(value)
        valueType = "string";
    elseif iscell(value) || numel(value) > 1
        valueType = "array";
    elseif isa(value, "double") && isempty(value)
        valueType = "null";
    elseif isnumeric(value)
        valueType = "number";
    elseif islogical(value)
        valueType = "boolean";
    else % struct
        valueType = "object";
    end
end

function items = listItems(value)
% The items of a decoded value as a row cell array: the elements of a cell, or of a numeric, logical or struct array.

    if iscell(value)
        items = reshape(value, 1, []);
    else
        items = num2cell(reshape(value, 1, []));
    end
end

function phrases = withArticle(typeNames)
% Prefix each JSON type name with "a" or "an", except null.

    phrases = strings(size(typeNames));
    for i = 1:numel(typeNames)
        if typeNames(i) == "null"
            phrases(i) = typeNames(i);
        elseif startsWith(typeNames(i), ["a", "e", "i", "o", "u"])
            phrases(i) = "an " + typeNames(i);
        else
            phrases(i) = "a " + typeNames(i);
        end
    end
end

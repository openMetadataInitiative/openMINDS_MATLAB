classdef (Abstract) Deserializer < handle
% Deserializer - Turns serialized data into linked openMINDS instances
%
%   The counterpart to openminds.base.Serializer. Subclasses implement parseToStructs
%   for one serialization format; this class provides the parts that do
%   not depend on the format: dispatching each node to its type, building
%   the instances, and wiring the references between them.
%
%   USAGE:
%   ------
%   Subclasses implement one method:
%
%       classdef MyDeserializer < openminds.base.Deserializer
%           methods (Access = protected)
%               function rawStructs = parseToStructs(obj, data)
%                   ...
%               end
%           end
%       end
%
%   See also openminds.base.Serializer,
%   openminds.internal.serializer.LinkWiringVisitor

    properties (Access = protected)
        % What to do with nodes that cannot be turned into instances. Every
        % such node is collected while the document is read and reported
        % once at the end. "warning" then returns the readable nodes;
        % "error" throws, so the caller gets nothing rather than a partial
        % document. Under "error" a node that lacks a property its schema
        % requires is also unreadable.
        UnreadableNodePolicy (1,1) string ...
            {mustBeMember(UnreadableNodePolicy, ["warning", "error"])} = "warning"
    end

    methods
        function instances = deserialize(obj, data)
        % deserialize - Build linked instances from serialized data
        %
        %   Returns a cell array of openMINDS instances. Nodes that cannot
        %   be read are left out and reported.

            rawStructs = obj.parseToStructs(data);
            [instances, unreadable, dropped] = obj.instantiateAll(rawStructs);

            obj.reportUnreadableNodes(unreadable);
            obj.reportDroppedProperties(dropped);

            if isempty(instances)
                return
            end

            visitor = openminds.internal.serializer.LinkWiringVisitor(instances);
            for i = 1:numel(instances)
                visitor.visit(instances{i});
            end
        end
    end

    methods (Abstract, Access = protected)
        rawStructs = parseToStructs(obj, data)
        % parseToStructs - Format-specific parse into a cell array of structs
    end

    methods (Access = protected)
        function [instances, unreadable, dropped] = instantiateAll(obj, rawStructs)
        % instantiateAll - Build one instance per node of the document
        %
        %   Also returns the nodes that could not be read, and the nodes
        %   that carried properties the active model does not have. A node
        %   whose identifier an earlier node already carries is not read:
        %   two nodes cannot both be the target of one link, and the
        %   earlier one is kept.
        %
        %   Under the "error" policy a top-level node that lacks a property
        %   its schema requires, itself or in a value embedded in it, is
        %   not read either. A node written out in full as the value of a
        %   linked property is not checked. Under the "warning" policy an
        %   incomplete node is read as it is:
        %   data from the Knowledge Graph is often incomplete, and reading
        %   it is a deliberate use.

            instances = cell(1, numel(rawStructs));
            unreadable = struct('Identifier', {}, 'Reason', {});
            dropped = struct('Identifier', {}, 'Properties', {});
            seenIdentifiers = strings(1, 0);

            for i = 1:numel(rawStructs)
                node = rawStructs{i};

                if ~isfield(node, 'at_type')
                    unreadable(end+1) = struct( ...
                        'Identifier', nodeIdentifier(node), ...
                        'Reason', "the node has no @type"); %#ok<AGROW>
                    continue
                end

                % Resolving the type is deliberately outside the try. A
                % type in an unknown namespace means the whole document
                % was written for a different model version, which is a
                % document-level problem rather than one bad node, and
                % reporting it as a skipped node would leave the caller
                % with an empty result and a warning.
                identifier = openminds.internal.utility.getStructIdentifier(node);
                if identifier ~= "" && any(seenIdentifiers == identifier)
                    unreadable(end+1) = struct( ...
                        'Identifier', identifier, ...
                        'Reason', "an earlier node carries the same identifier and is the one kept"); %#ok<AGROW>
                    continue
                end

                typeEnum = openminds.enum.Types.fromAtType(node.at_type);

                try
                    instance = feval(typeEnum.ClassName, node);

                    if obj.UnreadableNodePolicy == "error"
                        missingNames = missingRequiredProperties(node, typeEnum.ClassName);
                        if ~isempty(missingNames)
                            unreadable(end+1) = struct( ...
                                'Identifier', nodeIdentifier(node), ...
                                'Reason', "required properties are missing: " + ...
                                    strjoin(missingNames, ", ")); %#ok<AGROW>
                            continue
                        end
                    end

                    instances{i} = instance;
                    seenIdentifiers(end+1) = identifier; %#ok<AGROW>
                    droppedNames = droppedPropertyNames(node, instance);
                    if ~isempty(droppedNames)
                        dropped(end+1) = struct( ...
                            'Identifier', nodeIdentifier(node), ...
                            'Properties', {droppedNames}); %#ok<AGROW>
                    end
                catch ME
                    unreadable(end+1) = struct( ...
                        'Identifier', nodeIdentifier(node), ...
                        'Reason', string(ME.message)); %#ok<AGROW>
                end
            end

            instances = instances(~cellfun(@isempty, instances));
        end

        function reportUnreadableNodes(obj, unreadable)
        % reportUnreadableNodes - Report every node that had to be skipped
        %
        %   Reporting once, with the identifier of each node, makes it
        %   possible to tell how much of a document was lost. Reporting
        %   each node separately as it failed buried that.

            if isempty(unreadable)
                return
            end

            details = arrayfun( ...
                @(entry) sprintf('  %s: %s', entry.Identifier, entry.Reason), ...
                unreadable, 'UniformOutput', false);

            message = sprintf('%d of the nodes in the data could not be read:\n%s', ...
                numel(unreadable), strjoin(details, newline));

            if obj.UnreadableNodePolicy == "error"
                error('openMINDS:Deserializer:UnreadableNodes', '%s', message)
            else
                warning('openMINDS:Deserializer:UnreadableNodes', '%s', message)
            end
        end

        function reportDroppedProperties(~, dropped)
        % reportDroppedProperties - Report properties the active model does not have
        %
        %   A document written for another model version can carry
        %   properties this version lacks. They cannot be kept, and losing
        %   them silently would hide that the document was not read in
        %   full, so they are reported once, by node. This is a warning
        %   whatever the unreadable-node policy: the nodes themselves were
        %   read.

            if isempty(dropped)
                return
            end

            details = arrayfun( ...
                @(entry) sprintf('  %s: %s', entry.Identifier, strjoin(entry.Properties, ', ')), ...
                dropped, 'UniformOutput', false);

            warning('openMINDS:Deserializer:DroppedProperties', ...
                ['%d of the nodes in the data carry properties that version "%s" ', ...
                'of the openMINDS model does not have. They were dropped:\n%s'], ...
                numel(dropped), openminds.getModelVersion(), strjoin(details, newline))
        end
    end
end

function names = droppedPropertyNames(node, instance)
% Fields of a decoded node that the instance's type does not declare.
%
%   fromStruct keeps the fields that name a property of the type and
%   drops the rest without a report. This mirrors that filter so the
%   deserializer can say what was lost. Only the node itself is checked;
%   fields dropped inside embedded values are not detected.

    known = [string(instance.PropertyNames), ...
        openminds.internal.utility.jsonLdKeywordFields()];
    fields = string(fieldnames(node))';
    names = setdiff(fields, known, 'stable');

    % A field that names no property may be the decoded spelling of a
    % renamed property. The type is described only for such a node,
    % because describing it costs a registry lookup.
    if ~isempty(names)
        metaType = openminds.introspection.fromInstance(instance);
        names = setdiff(metaType.getPropertyNamesFromFieldNames(fields), known, 'stable');
    end
end

function names = missingRequiredProperties(node, className)
% Required properties that a decoded node, or a value embedded in it, lacks.
%
%   A property counts as present when the node has a field for it,
%   whatever its value, which is how JSON Schema's required keyword
%   reads a document. The value itself is left to the property's
%   validators. A property inside an embedded value is named by its path
%   from the node, such as "radius.value", with the position of the
%   value when the property holds a list, such as "diameters(2).value".

    metaType = openminds.introspection.fromClassName(className);
    fieldNames = reshape(string(fieldnames(node)), 1, []);
    propertyNames = metaType.getPropertyNamesFromFieldNames(fieldNames);
    names = setdiff(metaType.RequiredPropertyNames, propertyNames, 'stable');

    for iField = 1:numel(fieldNames)
        propertyName = propertyNames(iField);
        if ~metaType.isPropertyWithEmbeddedType(propertyName)
            continue
        end

        propertyValues = node.(fieldNames(iField));
        if isstruct(propertyValues)
            propertyValues = num2cell(propertyValues);
        elseif ~iscell(propertyValues)
            continue
        end

        declaredClassNames = metaType.listEmbeddedTypesForProperty(propertyName);
        isLinkedProperty = metaType.isPropertyWithLinkedType(propertyName);
        % A list of one decodes to a scalar struct, so the position is
        % given by what the schema allows, not by what was decoded.
        isListProperty = ~metaType.isPropertyValueScalar(propertyName);

        for iValue = 1:numel(propertyValues)
            embeddedValue = propertyValues{iValue};
            if ~isstruct(embeddedValue)
                continue
            end
            valueClassName = embeddedClassName(embeddedValue, declaredClassNames, isLinkedProperty);
            if valueClassName == ""
                continue
            end

            innerNames = missingRequiredProperties(embeddedValue, valueClassName);
            if isListProperty
                propertyPath = sprintf("%s(%d)", propertyName, iValue);
            else
                propertyPath = propertyName;
            end
            names = [names, propertyPath + "." + innerNames]; %#ok<AGROW>
        end
    end
end

function className = embeddedClassName(embeddedValue, declaredClassNames, isLinkedProperty)
% Class of a value given to a property that embeds values, or "" when the
% value is not checked as an embedded value.
%
%   An embedded value is read as the type its @type names. A value whose
%   @type names a type the property does not embed is not checked. In a
%   property that also links, a value with an @id and no @type is a link,
%   and the node it points to is checked on its own. Any other value
%   without @type is read as the first type the property embeds.

    className = "";
    if isfield(embeddedValue, 'at_type')
        typeClassName = string(openminds.enum.Types.fromAtType(embeddedValue.at_type).ClassName);
        if ismember(typeClassName, declaredClassNames)
            className = typeClassName;
        end
    elseif ~(isLinkedProperty && (isfield(embeddedValue, 'at_id') || isfield(embeddedValue, 'x_id')))
        className = declaredClassNames(1);
    end
end

function identifier = nodeIdentifier(node)
% Best available name for a node that could not be read.

    identifier = openminds.internal.utility.getStructIdentifier(node);
    if identifier == ""
        identifier = "<node without an identifier>";
    end
end

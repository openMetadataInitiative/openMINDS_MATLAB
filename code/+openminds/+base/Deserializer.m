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
        % Which nodes count as readable, and what to do with the others.
        % Every unreadable node is collected while the document is read
        % and reported once at the end. "warning" returns the readable
        % nodes. "error" throws, so the caller gets nothing rather than a
        % partial document, and also counts more nodes as unreadable: a
        % node whose @id is not an absolute IRI or a blank node
        % identifier, a node that lacks a property its schema requires, a
        % node that holds a value the format does not allow for its
        % property (see findInvalidValues), a node whose @type names no
        % type of the active model, a node with a link to a node of a
        % type the property does not accept, and a node with a link to an
        % openMINDS instance IRI of a type other than a controlled term
        % that the instance library cannot resolve.
        % Under "warning", a node with such an @id is read, a node whose
        % @type names no type raises the error of the type lookup, a link
        % to an instance of a type the property does not accept is kept
        % as a reference and reported in the warning
        % openMINDS:Deserializer:DisallowedLinks, and a link the library
        % cannot resolve is kept as a reference and reported in the
        % warning openMINDS:Deserializer:UnresolvedLinks.
        % Links are checked only once every node has been read, so with
        % "error" a document that has unreadable nodes is reported without
        % its unwired links.
        UnreadableNodePolicy (1,1) string ...
            {mustBeMember(UnreadableNodePolicy, ["warning", "error"])} = "warning"
    end

    methods
        function instances = deserialize(obj, data)
        % deserialize - Build linked instances from serialized data
        %
        %   Returns a cell array of openMINDS instances. Nodes that cannot
        %   be read are left out and reported.
        %
        %   With UnreadableNodePolicy "error", nodes are reported in two
        %   rounds: first the nodes that cannot be built, then, once every
        %   node is built and the links are wired, the nodes holding a link
        %   to an instance of a type the property does not accept or to an
        %   openMINDS instance IRI, of a type other than a controlled term,
        %   that the instance library cannot resolve. An error in the first round ends the read before the
        %   second.

            rawStructs = obj.parseToStructs(data);
            [instances, unreadable, dropped] = obj.instantiateAll(rawStructs);

            obj.reportUnreadableNodes(unreadable);
            obj.reportDroppedProperties(dropped);

            if isempty(instances)
                return
            end

            % A link to a node of a type its property does not accept is
            % found only here, once the targets of the links are known. The
            % visitor leaves such a link unwired and records it, as it does
            % a link to an openMINDS instance IRI that the instance library
            % cannot resolve.
            visitor = openminds.internal.serializer.LinkWiringVisitor(instances);
            for i = 1:numel(instances)
                visitor.visit(instances{i});
            end

            % With the "error" policy the nodes that hold unwired links are
            % reported as unreadable. Each list of the visitor has one entry
            % per node, so the two lists are joined by node before nodes
            % written without an @id are labelled, which gives them one
            % shared label. With "warning" the links are kept as references
            % and each list is reported once.
            if obj.UnreadableNodePolicy == "error"
                unwiredLinks = [visitor.DisallowedLinks, visitor.UnresolvedLinks];
                if ~isempty(unwiredLinks)
                    obj.reportUnreadableNodes(obj.nameUnidentifiedNodes( ...
                        joinReasonsByNode(unwiredLinks), rawStructs));
                end
            else
                if ~isempty(visitor.UnresolvedLinks)
                    obj.reportUnresolvedLinks(obj.nameUnidentifiedNodes( ...
                        visitor.UnresolvedLinks, rawStructs));
                end
                if ~isempty(visitor.DisallowedLinks)
                    obj.reportDisallowedLinks(obj.nameUnidentifiedNodes( ...
                        visitor.DisallowedLinks, rawStructs));
                end
            end
        end
    end

    methods (Access = private)
        function links = nameUnidentifiedNodes(~, links, rawStructs)
        % nameUnidentifiedNodes - Name the nodes that were written without an @id
        %
        %   A node written without an @id was given a generated one, which
        %   the caller cannot find in the document. It is named as
        %   instantiateAll names such a node. Under the "warning" policy
        %   an @id can be a list; it has no single identifier and is named
        %   the same way.

            documentIdentifiers = strings(1, numel(rawStructs));
            for i = 1:numel(rawStructs)
                identifier = openminds.internal.utility.getStructIdentifier(rawStructs{i});
                if isscalar(identifier)
                    documentIdentifiers(i) = identifier;
                end
            end
            for i = 1:numel(links)
                if ~any(documentIdentifiers == links(i).Identifier)
                    links(i).Identifier = unidentifiedNodeLabel();
                end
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
        %   whose @type names more than one type is not read: an instance
        %   has one type. A node whose identifier an earlier node already
        %   carries is not read:
        %   two nodes cannot both be the target of one link, and the
        %   earlier one is kept. In a strict read, a node whose @id is not
        %   an absolute IRI or a blank node identifier is not read either.
        %
        %   Under the "error" policy a top-level node that lacks a property
        %   its schema requires, itself or in a value embedded in it, is
        %   not read either. A node written out in full as the value of a
        %   linked property is not checked. Under the "warning" policy an
        %   incomplete node is read as it is.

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

                if obj.UnreadableNodePolicy == "error"
                    problem = identifierProblem(node);
                    if problem ~= ""
                        unreadable(end+1) = struct( ...
                            'Identifier', identifierForReport(node), ...
                            'Reason', problem); %#ok<AGROW>
                        continue
                    end
                end

                identifier = openminds.internal.utility.getStructIdentifier(node);
                if identifier ~= "" && any(seenIdentifiers == identifier)
                    unreadable(end+1) = struct( ...
                        'Identifier', identifier, ...
                        'Reason', "an earlier node carries the same identifier and is the one kept"); %#ok<AGROW>
                    continue
                end

                % Resolving the type is deliberately outside the try
                % below. A type in an unknown namespace means the whole
                % document was written for a different model version,
                % which is a document-level problem rather than one bad
                % node, and reporting it as a skipped node would leave the
                % caller with an empty result and a warning. With the
                % "error" policy the caller gets no result either way, so
                % a type name the model does not have is reported with the
                % other nodes that cannot be read.
                try
                    typeEnum = openminds.enum.Types.fromAtType(node.at_type);
                catch ME
                    if ME.identifier == "OPENMINDS_MATLAB:Types:UnknownAtType" ...
                            && obj.UnreadableNodePolicy == "error"
                        unreadable(end+1) = struct( ...
                            'Identifier', nodeIdentifier(node), ...
                            'Reason', string(ME.message)); %#ok<AGROW>
                        continue
                    end
                    rethrow(ME)
                end

                % fromAtType returns one type for each type the @type
                % names, and an instance is built from one class.
                if numel(typeEnum) > 1
                    unreadable(end+1) = struct( ...
                        'Identifier', nodeIdentifier(node), ...
                        'Reason', "the node has more than one @type"); %#ok<AGROW>
                    continue
                end

                if obj.UnreadableNodePolicy == "error"
                    invalidValues = obj.findInvalidValues(node, typeEnum.ClassName);
                    if ~isempty(invalidValues)
                        unreadable(end+1) = struct( ...
                            'Identifier', nodeIdentifier(node), ...
                            'Reason', strjoin(invalidValues, "; ")); %#ok<AGROW>
                        continue
                    end
                end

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

        function descriptions = findInvalidValues(~, node, className) %#ok<INUSD>
        % findInvalidValues - Values of a node that the format does not allow for their property
        %
        %   descriptions = findInvalidValues(obj, node, className) returns
        %   one string for each value of the parsed node that the type
        %   className does not allow, saying which property holds it and
        %   why. It is called for each node before the instance is built,
        %   and only when UnreadableNodePolicy is "error". A node with such
        %   a value is reported as unreadable, with the descriptions as the
        %   reason.
        %
        %   Assigning a value to a property can convert it, so a value of
        %   the wrong type can only be seen in the parsed node. Under the
        %   "warning" policy the node is built with the converted value.
        %
        %   This implementation finds none. A subclass whose parsed
        %   values carry the type they were written with overrides it.

            descriptions = strings(1, 0);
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

        function reportUnresolvedLinks(~, unresolved)
        % reportUnresolvedLinks - Report links kept as references because the library cannot resolve them
        %
        %   The nodes were read and the links are written back as they
        %   were, so this is a warning.

            details = arrayfun( ...
                @(entry) sprintf("  %s: %s", entry.Identifier, entry.Reason), ...
                unresolved);

            warning("openMINDS:Deserializer:UnresolvedLinks", ...
                "%d of the nodes in the data link to openMINDS instances that " + ...
                "the instance library cannot resolve. The links are kept as " + ...
                "references:\n%s", numel(unresolved), strjoin(details, newline))
        end

        function reportDisallowedLinks(~, disallowed)
        % reportDisallowedLinks - Report links kept as references because they name an instance of another type
        %
        %   The nodes were read and the links are written back as they
        %   were, so this is a warning.

            details = arrayfun( ...
                @(entry) sprintf("  %s: %s", entry.Identifier, entry.Reason), ...
                disallowed);

            warning("openMINDS:Deserializer:DisallowedLinks", ...
                "%d of the nodes in the data link to instances of a type " + ...
                "the property does not accept. The links are kept as " + ...
                "references:\n%s", numel(disallowed), strjoin(details, newline))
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

function problem = identifierProblem(node)
% Why the @id of a node does not name it, or "" when it does.
%
%   A node is the target of links from the rest of the graph, so its @id
%   must be an absolute IRI (a scheme followed by ":") or a blank node
%   identifier ("_:" followed by a label). A node without an @id is not
%   checked: it is given a blank node identifier when it is read.

    if ~isfield(node, 'at_id') && ~isfield(node, 'x_id')
        problem = "";
        return
    end

    requirement = "an @id must be an absolute IRI, such as " + ...
        """https://example.org/person-1"", or a blank node identifier, such as ""_:person-1""";

    rawValue = rawIdentifier(node);
    if ~(ischar(rawValue) || isStringScalar(rawValue))
        % A number, a boolean or null in the document
        problem = "the @id is not a string; " + requirement;
        return
    end

    identifier = string(rawValue);
    if identifier == ""
        problem = "the @id is empty; " + requirement;
    elseif ~isempty(regexp(identifier, '[\x{0}-\x{20}\x{7F}-\x{9F}<>"{}|\\^`]', 'once'))
        % Space, the C0 and C1 control characters and these punctuation
        % characters cannot occur in an IRI (RFC 3987).
        problem = "the @id contains a character that cannot occur in an IRI; " + requirement;
    elseif identifier == "_:"
        problem = "the blank node identifier has no label; " + requirement;
    elseif startsWith(identifier, "_:")
        problem = "";
    elseif ~openminds.utility.isIRI(identifier)
        % An identifier without a scheme is a relative reference. It is
        % resolved against the base IRI of the document, which this
        % deserializer does not read, so the node would keep an
        % identifier that names nothing outside the document.
        problem = "the @id is a relative reference; " + requirement;
    else
        problem = "";
    end
end

function rawValue = rawIdentifier(node)
% The @id of a decoded node as decoded, before any conversion to text.

    if isfield(node, 'at_id')
        rawValue = node.at_id;
    else
        rawValue = node.x_id;
    end
end

function reportText = identifierForReport(node)
% The @id of a node written as JSON, so that the report shows an empty
% identifier and every control character.
%
%   jsonencode escapes the C0 control characters but writes DEL and the
%   C1 control characters as they are, so those are escaped here.

    rawValue = rawIdentifier(node);
    if isnumeric(rawValue) && isempty(rawValue)
        % A null in the document decodes to [], which jsonencode writes as []
        reportText = "null";
        return
    end

    reportText = jsonencode(rawValue);
    isUnescaped = reportText >= char(127) & reportText <= char(159);
    for character = unique(reportText(isUnescaped))
        reportText = strrep(reportText, character, sprintf('\\u%04X', double(character)));
    end
    reportText = string(reportText);
end

function names = missingRequiredProperties(node, className)
% Required properties that a decoded node, or a value embedded in it, lacks.
%
%   A property counts as present when the node has a field for it,
%   whatever its value, which is how JSON Schema's required keyword
%   reads a document. The value itself is left to the property's
%   validators. Properties are named as the schema names them, and a
%   property inside an embedded value by its path from the node, such as
%   "radius.value", with the position of the value when the property
%   holds a list, such as "diameters(2).value".

    metaType = openminds.introspection.fromClassName(className);
    fieldNames = reshape(string(fieldnames(node)), 1, []);
    propertyNames = metaType.getPropertyNamesFromFieldNames(fieldNames);

    names = setdiff(metaType.RequiredPropertyNames, propertyNames, 'stable');
    for iName = 1:numel(names)
        names(iName) = metaType.getSchemaPropertyName(names(iName));
    end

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
        schemaName = metaType.getSchemaPropertyName(propertyName);
        % A list of one decodes to a scalar struct, so the position is
        % given by what the schema allows, not by what was decoded.
        isListProperty = ~metaType.isPropertyValueScalar(propertyName);

        for iValue = 1:numel(propertyValues)
            embeddedValue = propertyValues{iValue};
            if ~isstruct(embeddedValue)
                continue
            end

            innerNames = missingRequiredProperties(embeddedValue, ...
                embeddedClassName(embeddedValue, declaredClassNames));
            if isListProperty
                propertyPath = sprintf("%s(%d)", schemaName, iValue);
            else
                propertyPath = schemaName;
            end
            names = [names, propertyPath + "." + innerNames]; %#ok<AGROW>
        end
    end
end

function className = embeddedClassName(embeddedValue, declaredClassNames)
% Class an embedded value is built as, and so checked against.
%
%   A property with one embedded type builds that type whatever @type the
%   value carries. A property with several embedded types builds the type
%   the @type names; an unknown @type there makes fromAtType raise, and
%   the node is reported as unreadable with that error.

    if isscalar(declaredClassNames)
        className = declaredClassNames;
    else
        className = string(openminds.enum.Types.fromAtType(embeddedValue.at_type).ClassName);
    end
end

function joined = joinReasonsByNode(entries)
% One entry per identifier, with the reasons of that identifier joined.

    joined = struct('Identifier', {}, 'Reason', {});
    for entry = entries
        isSameNode = string({joined.Identifier}) == entry.Identifier;
        if any(isSameNode)
            index = find(isSameNode, 1);
            joined(index).Reason = joined(index).Reason + "; " + entry.Reason;
        else
            joined(end+1) = entry; %#ok<AGROW>
        end
    end
end

function identifier = nodeIdentifier(node)
% Best available name for a node that could not be read.

    identifier = openminds.internal.utility.getStructIdentifier(node);
    if identifier == ""
        identifier = unidentifiedNodeLabel();
    end
end

function label = unidentifiedNodeLabel()
% How a report names a node that has no @id in the document.

    label = "<node without an identifier>";
end

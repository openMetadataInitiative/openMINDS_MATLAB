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
        % document. "error" also counts as unreadable a node whose @type
        % names no type of the active model, and a node with a link to a
        % node of a type the property does not accept. With "warning",
        % those raise the error of the type lookup or of the property.
        % Links are checked only once every node has been read, so with
        % "error" a document that has unreadable nodes is reported
        % without its disallowed links.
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
        %   to an instance of a type the property does not accept. An error
        %   in the first round ends the read before the second.

            rawStructs = obj.parseToStructs(data);
            [instances, unreadable, dropped] = obj.instantiateAll(rawStructs);

            obj.reportUnreadableNodes(unreadable);
            obj.reportDroppedProperties(dropped);

            if isempty(instances)
                return
            end

            % A link to a node of a type its property does not accept is
            % found only here, once the targets of the links are known.
            % With the "error" policy the visitor leaves such a link
            % unwired and records it, so it is reported like any other
            % node that cannot be read rather than as the error the
            % property raises on assignment.
            visitor = openminds.internal.serializer.LinkWiringVisitor(instances, ...
                CheckLinkTypes=(obj.UnreadableNodePolicy == "error"));
            for i = 1:numel(instances)
                visitor.visit(instances{i});
            end

            % A node written without an @id was given a generated one,
            % which the caller cannot find in the document. It is named
            % as the first round names such a node.
            disallowedLinks = visitor.DisallowedLinks;
            documentIdentifiers = string(cellfun( ...
                @openminds.internal.utility.getStructIdentifier, rawStructs, ...
                'UniformOutput', false));
            for i = 1:numel(disallowedLinks)
                if ~any(documentIdentifiers == disallowedLinks(i).Identifier)
                    disallowedLinks(i).Identifier = unidentifiedNodeLabel();
                end
            end
            obj.reportUnreadableNodes(disallowedLinks);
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

                try
                    instances{i} = feval(typeEnum.ClassName, node);
                    seenIdentifiers(end+1) = identifier; %#ok<AGROW>
                    droppedNames = droppedPropertyNames(node, instances{i});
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

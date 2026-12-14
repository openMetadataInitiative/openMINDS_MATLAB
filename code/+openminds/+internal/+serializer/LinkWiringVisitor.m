classdef LinkWiringVisitor < openminds.base.Visitor
% LinkWiringVisitor - Replaces reference stubs with the instances they name
%
%   After a document is parsed, each node is built on its own and its
%   linked properties hold stubs carrying an identifier and nothing else.
%   This visitor walks the instances and swaps each stub for the instance
%   with that identifier, so the separate nodes of a document become one
%   connected graph. A linked node written in place, with its own
%   property values, is swapped for the document node with the same
%   identifier when the document has one of a type the property accepts,
%   so each identifier is one object whatever the order of the nodes.
%
%   A stub naming a controlled instance that is not part of the document
%   is resolved from the local instance library instead. A stub naming an
%   openMINDS instance IRI whose type segment names no type, or whose name
%   the library lacks, is left as it is and recorded in UnresolvedLinks.
%   A link to a controlled term that the library holds is resolved when
%   its node is built. A link to one the library lacks reaches this
%   visitor as a stub, and is wired to the document node with its
%   identifier or recorded in UnresolvedLinks.
%
%   visitor = LinkWiringVisitor(instances, CheckLinkTypes=true) compares
%   the type of each instance a link names with the types its property
%   accepts before wiring it. A link to an instance of another type is
%   left as it is and recorded in DisallowedLinks. Without the check,
%   assigning such an instance raises the error of the property.
%
%   See also openminds.base.Deserializer

    properties (SetAccess = private)
        % Links left unwired because the instance they name is of a type
        % the property does not accept. One entry per document node, with
        % one reason per link. A link held by an embedded instance is
        % listed under the document node the instance is embedded in.
        % Filled only when CheckLinkTypes is true.
        DisallowedLinks = struct('Identifier', {}, 'Reason', {})

        % Links left unwired because they name an openMINDS instance IRI
        % that the instance library cannot resolve. Listed like
        % DisallowedLinks, whatever the value of CheckLinkTypes.
        UnresolvedLinks = struct('Identifier', {}, 'Reason', {})
    end

    properties (Access = private)
        % Identifier to instance, for everything in the document
        InstancesById containers.Map

        % Whether to compare the type of a link target with the types its
        % property accepts before wiring it
        CheckLinkTypes (1,1) logical = false

        % Identifiers of the document nodes being visited, innermost last.
        % An embedded instance has a generated identifier that the
        % document does not contain, so its links are reported under the
        % last of these.
        DocumentNodeIds (1,:) string = string.empty
    end

    methods
        function obj = LinkWiringVisitor(instances, options)
            arguments
                instances cell
                options.CheckLinkTypes (1,1) logical = false
            end

            obj.CheckLinkTypes = options.CheckLinkTypes;

            obj.InstancesById = containers.Map( ...
                'KeyType', 'char', 'ValueType', 'any');

            for i = 1:numel(instances)
                obj.InstancesById(char(instances{i}.id)) = instances{i};
            end
        end
    end

    methods (Access = protected)
        function children = doForLinkedEdge(obj, parentNode, propertyName, children)
            for i = 1:numel(children)
                [children{i}, isDisallowed] = obj.wireChild(parentNode, propertyName, children{i});

                % A stub left in place names an instance the property
                % does not accept. Visiting it would hand back that
                % instance.
                if ~isDisallowed
                    children{i} = obj.visit(children{i});
                end
            end
        end

        function children = doForEmbeddedEdge(obj, ~, ~, children)
        % An embedded instance is written inline, so it is never a stub.
        % It can still hold stubs of its own.

            for i = 1:numel(children)
                children{i} = obj.visit(children{i});
            end
        end

        function node = onVisitNode(obj, node)
            if obj.InstancesById.isKey(char(node.id))
                obj.DocumentNodeIds(end+1) = node.id;
            end
        end

        function onLeaveNode(obj, node)
            if ~isempty(obj.DocumentNodeIds) && obj.DocumentNodeIds(end) == node.id
                obj.DocumentNodeIds(end) = [];
            end
        end
    end

    methods (Access = private)
        function [child, isDisallowed] = wireChild(obj, parentNode, propertyName, child)
        % wireChild - Swap a stub for the instance it names
        %
        %   A node written in place in a linked property is swapped for
        %   the document node with its identifier, if the document has one
        %   of a type the property accepts. Otherwise the node is kept as
        %   it was written.
        %
        %   isDisallowed is true when the stub is kept because the
        %   instance it names is of a type the property does not accept.

            isDisallowed = false;

            if ~child.isReference()
                target = obj.findDocumentNode(child);
                if ~isempty(target) && isAcceptedBy(target, ...
                        string(parentNode.LINKED_PROPERTIES.(propertyName)))
                    child = target;
                end
                return
            end

            [target, lookupError] = obj.findTarget(child);
            if ~isempty(lookupError)
                reason = sprintf("the property ""%s"" of %s links to ""%s"", which the " + ...
                    "instance library cannot resolve: %s", ...
                    propertyName, class(parentNode), child.id, lookupError.message);
                obj.addLinkReason("UnresolvedLinks", reason)
                return
            end
            if isempty(target)
                return
            end

            if obj.CheckLinkTypes
                acceptedClassNames = string(parentNode.LINKED_PROPERTIES.(propertyName));
                if ~isAcceptedBy(target, acceptedClassNames)
                    obj.recordDisallowedLink(parentNode, propertyName, child, target, acceptedClassNames)
                    isDisallowed = true;
                    return
                end
            end

            child = target;
        end

        function target = findDocumentNode(obj, instance)
        % findDocumentNode - The document node with the identifier of an instance written in place
        %
        %   target is [] when the document has no node with that
        %   identifier, or when the instance is that node.

            identifier = char(instance.id);
            target = [];
            if obj.InstancesById.isKey(identifier)
                documentNode = obj.InstancesById(identifier);
                isSameObject = strcmp(class(documentNode), class(instance)) ...
                    && documentNode == instance;
                if ~isSameObject
                    target = documentNode;
                end
            end
        end

        function [target, lookupError] = findTarget(obj, stub)
        % findTarget - The instance a stub names, or [] if it is not known
        %
        %   lookupError is the error raised when the stub names an
        %   openMINDS instance IRI whose type segment names no type, or
        %   whose name the instance library lacks, and empty otherwise.
        %   Any other error from the lookup is raised.

            identifier = char(stub.id);
            lookupError = MException.empty();

            if obj.InstancesById.isKey(identifier)
                target = obj.InstancesById(identifier);

            % Not part of the document. A controlled instance can still be
            % resolved from the local library; anything else stays a stub
            % for the caller to resolve.
            elseif openminds.utility.isInstanceIRI(stub.id)
                try
                    target = openminds.instanceFromIRI(stub.id);
                catch lookupError
                    unresolvedIdentifiers = [ ...
                        "openMINDS:ParseInstanceIRI:UnresolvedType", ...
                        "openMINDS:HasControlledInstance:UnknownInstanceName"];
                    if ~any(lookupError.identifier == unresolvedIdentifiers)
                        rethrow(lookupError)
                    end
                    target = [];
                end
            else
                target = [];
            end
        end

        function recordDisallowedLink(obj, parentNode, propertyName, stub, target, acceptedClassNames)
        % recordDisallowedLink - Add a link to DisallowedLinks under its document node
        %
        %   The reason names the target by the identifier of the stub,
        %   which is the identifier the link has in the document. An
        %   instance taken from the library for an IRI of another schema
        %   version has the library's identifier instead.

            reason = sprintf("the property ""%s"" of %s links to ""%s"", an " + ...
                "instance of %s. The property accepts: %s", ...
                propertyName, class(parentNode), stub.id, class(target), ...
                strjoin(acceptedClassNames, ', '));
            obj.addLinkReason("DisallowedLinks", reason)
        end

        function addLinkReason(obj, listName, reason)
        % addLinkReason - Add a reason to a list of links under the current document node
        %
        %   listName is "DisallowedLinks" or "UnresolvedLinks". A list has
        %   one entry per document node, so the reasons of several links
        %   held by one node are joined.

            identifier = obj.DocumentNodeIds(end);
            links = obj.(listName);
            isSameNode = string({links.Identifier}) == identifier;
            if any(isSameNode)
                entry = find(isSameNode, 1);
                links(entry).Reason = links(entry).Reason + "; " + string(reason);
            else
                links(end+1) = struct('Identifier', identifier, 'Reason', string(reason));
            end
            obj.(listName) = links;
        end
    end
end

function tf = isAcceptedBy(instance, acceptedClassNames)
% True if the instance is of one of the classes a linked property accepts.

    tf = any(arrayfun(@(className) isa(instance, className), acceptedClassNames));
end

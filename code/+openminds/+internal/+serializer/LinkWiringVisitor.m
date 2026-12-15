classdef LinkWiringVisitor < openminds.base.Visitor
% LinkWiringVisitor - Replaces reference stubs with the instances they name
%
%   After a document is parsed, each node is built on its own and its
%   linked properties hold stubs carrying an identifier and nothing else.
%   This visitor walks the instances and swaps each stub for the instance
%   with that identifier, so the separate nodes of a document become one
%   connected graph.
%
%   A stub naming a controlled instance that is not part of the document
%   is resolved from the local instance library instead. A stub naming an
%   instance the library does not have stays a stub and is written back as
%   a link. When the library has other instances of that type, the warning
%   openMINDS:LinkWiringVisitor:ControlledInstanceNotFound says so.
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
        %   isDisallowed is true when the stub is kept because the
        %   instance it names is of a type the property does not accept.

            isDisallowed = false;

            if ~child.isReference()
                return
            end

            target = obj.findTarget(child);
            if isempty(target)
                return
            end

            if obj.CheckLinkTypes
                acceptedClassNames = string(parentNode.LINKED_PROPERTIES.(propertyName));
                isAccepted = any(arrayfun(@(className) isa(target, className), acceptedClassNames));
                if ~isAccepted
                    obj.recordDisallowedLink(parentNode, propertyName, child, target, acceptedClassNames)
                    isDisallowed = true;
                    return
                end
            end

            child = target;
        end

        function target = findTarget(obj, stub)
        % findTarget - The instance a stub names, or [] if it is not known

            identifier = char(stub.id);

            if obj.InstancesById.isKey(identifier)
                target = obj.InstancesById(identifier);

            % Not part of the document. A controlled instance can still be
            % resolved from the local library; anything else stays a stub
            % for the caller to resolve.
            elseif openminds.utility.isInstanceIRI(stub.id)
                target = takeFromLibrary(stub.id);
            else
                target = [];
            end
        end

        function recordDisallowedLink(obj, parentNode, propertyName, stub, target, acceptedClassNames)
        % recordDisallowedLink - Add a link to DisallowedLinks under its document node
        %
        %   The reason names the target by the identifier of the stub,
        %   which is the identifier the link has in the document. An
        %   instance looked up for a term the instance library does not
        %   hold has a generated identifier.

            reason = string(sprintf(['the property "%s" of %s links to "%s", an ', ...
                'instance of %s. The property accepts: %s'], ...
                propertyName, class(parentNode), stub.id, class(target), ...
                strjoin(acceptedClassNames, ', ')));

            identifier = obj.DocumentNodeIds(end);
            isSameNode = string({obj.DisallowedLinks.Identifier}) == identifier;
            if any(isSameNode)
                entry = find(isSameNode, 1);
                obj.DisallowedLinks(entry).Reason = ...
                    obj.DisallowedLinks(entry).Reason + "; " + reason;
            else
                obj.DisallowedLinks(end+1) = struct( ...
                    'Identifier', identifier, ...
                    'Reason', reason);
            end
        end
    end
end

function instance = takeFromLibrary(identifier)
% takeFromLibrary - The library instance an instance IRI names, or [] if the library has none
%
%   A document can link to an instance IRI the local library does not
%   have: the IRI names no openMINDS type, names a type without library
%   instances, or names an instance the library lacks, as for an instance
%   added to openMINDS after the library was downloaded. Collection keeps
%   such a link as a reference when it saves, so the link stays a stub
%   here and is written back unchanged. Any other error is rethrown.
%
%   A link warns when its IRI names no openMINDS type, or names a type
%   that has library instances but not this one: the IRI is then likely
%   misspelled or newer than the library. A type without
%   library instances, such as SingleColor, is linked by IRI in ordinary
%   documents (one atlas version links 88 colours over 1,287 links), so a
%   warning per link would bury the ones that matter.
%
%   A controlled term whose name the library does not have is still
%   built from the IRI, with the warning
%   openMINDS:ControlledTerm:UnknownInstanceName, as before.

    notFoundIdentifiers = [ ...
        "openMINDS:ParseInstanceIRI:UnresolvedType", ...
        "openMINDS:HasControlledInstance:UnknownInstanceName"];

    instance = [];

    try
        [instanceType, ~] = openminds.utility.parseInstanceIRI(identifier);
        % instanceFromIRI calls fromName on the type's class, which only
        % a type with library instances has.
        if isempty(openminds.internal.listControlledInstances(instanceType))
            return
        end
        instance = openminds.instanceFromIRI(identifier);
        return
    catch ME
        if ~ismember(ME.identifier, notFoundIdentifiers)
            rethrow(ME)
        end
        reason = ME.message;
    end

    warning('openMINDS:LinkWiringVisitor:ControlledInstanceNotFound', ...
        ['The instance library has no instance with the identifier "%s", ', ...
        'so the link is kept as a reference to a node that is not in the ', ...
        'document. %s'], identifier, reason)
end

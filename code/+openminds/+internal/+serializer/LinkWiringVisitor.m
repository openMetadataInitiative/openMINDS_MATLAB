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
%   is resolved from the local instance library instead.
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
        % the property does not accept. One entry per link, naming the
        % node that holds it. Filled only when CheckLinkTypes is true.
        DisallowedLinks = struct('Identifier', {}, 'Reason', {})
    end

    properties (Access = private)
        % Identifier to instance, for everything in the document
        InstancesById containers.Map

        % Whether to compare the type of a link target with the types its
        % property accepts before wiring it
        CheckLinkTypes (1,1) logical = false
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

                % A child left in place carries the identifier of a node in
                % the document. Visiting it would hand back that node,
                % which the property does not accept.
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
    end

    methods (Access = private)
        function [child, isDisallowed] = wireChild(obj, parentNode, propertyName, child)
        % wireChild - Swap a stub for the instance it names
        %
        %   isDisallowed is true when the child is kept because the
        %   instance it names is of a type the property does not accept.

            isDisallowed = false;

            target = obj.findTarget(child);
            if isempty(target)
                return
            end

            % The check covers every child, not only stubs: a controlled
            % term built from an identifier that is not in the instance
            % library is not marked as a reference, yet names a node.
            if obj.CheckLinkTypes && ~isAcceptedBy(parentNode, propertyName, target)
                obj.recordDisallowedLink(parentNode, propertyName, target)
                isDisallowed = true;
                return
            end

            if child.isReference()
                child = target;
            end
        end

        function target = findTarget(obj, child)
        % findTarget - The instance a child names, or [] if it is not known

            identifier = char(child.id);

            if obj.InstancesById.isKey(identifier)
                target = obj.InstancesById(identifier);

            % Not part of the document. A controlled instance can still be
            % resolved from the local library; anything else stays a stub
            % for the caller to resolve. A child that is not a stub is
            % already the instance.
            elseif child.isReference() && openminds.utility.isInstanceIRI(child.id)
                target = openminds.instanceFromIRI(child.id);
            else
                target = [];
            end
        end

        function recordDisallowedLink(obj, parentNode, propertyName, target)
            acceptedClassNames = string(parentNode.LINKED_PROPERTIES.(propertyName));
            reason = sprintf(['the property "%s" of %s links to "%s", an ', ...
                'instance of %s. The property accepts: %s.'], ...
                propertyName, class(parentNode), target.id, class(target), ...
                strjoin(acceptedClassNames, ', '));

            obj.DisallowedLinks(end+1) = struct( ...
                'Identifier', string(parentNode.id), ...
                'Reason', string(reason));
        end
    end
end

function tf = isAcceptedBy(parentNode, propertyName, target)
% Whether a property of parentNode accepts target as a linked instance.

    acceptedClassNames = string(parentNode.LINKED_PROPERTIES.(propertyName));
    tf = any(arrayfun(@(className) isa(target, className), acceptedClassNames));
end

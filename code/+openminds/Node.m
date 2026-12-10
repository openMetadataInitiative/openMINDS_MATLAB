classdef (Abstract) Node < handle & matlab.mixin.SetGet & ...
                  openminds.internal.mixin.StructAdapter & ...
                  openminds.internal.mixin.CustomInstanceDisplay
% Node - Base class shared by every openMINDS metadata type
%
%   A node of a metadata graph. It carries an identifier, the properties
%   its type declares, and the edges to other nodes that those properties
%   represent. Every generated type class derives from this.
%
%   Methods:
%       isReference - Whether this stands for a node rather than being one
%       resolve     - Replace unresolved references with the nodes they name
%       serialize   - Serialize this node and the graph below it
%       save        - Write this node to a metadata store
%
%   Inherited, and no less part of this class:
%       string, char  - The instance's display label
%       DisplayString - The same label, as a property
%       toStruct      - The instance as a struct
%       fromStruct    - Populate the instance from a struct
%       toTable       - The instance as a table
%       fromTable     - Populate the instance from a table
%
%   Events:
%       InstanceChanged                   - a plain property was assigned
%       PropertyWithLinkedInstanceChanged - a linked property was assigned,
%                                           or one of a linked instance
%
%   See also openminds.Collection, openminds.introspection.MetaType

% Todo:
%   [ ] Validate schema. I.e are all required variables filled out
%   [ ] Should controlled term instances be coded as enumeration classes?
%   [ ] Implement ismember and other methods doing "logic" on sets?

    properties (Constant, Hidden) % Move to instance/serializer
        VOCAB = "https://openminds.ebrains.eu/vocab/"
    end

    properties (SetAccess = protected, Hidden) % Todo: SetAccess = immutable
        id string = ""
    end

    properties (Abstract, Access = protected)
        Required
    end
    
    properties (Abstract, Constant, Hidden)
        X_TYPE (1,1) string
    end

    properties (Abstract, Constant, Hidden)
        LINKED_PROPERTIES struct
        EMBEDDED_PROPERTIES struct
    end

    properties (Hidden)
        % IsReference - Whether this instance stands for a node that is
        % not here, rather than being a node.
        %
        %   Set at construction with IsReference=true together with an id
        %   and nothing else, or by the deserializer for a stub read from
        %   a document. Cleared when the reference is resolved. Hidden,
        %   and public only so the generated type constructors accept it
        %   as a name-value argument; it is not meant to be set afterwards.
        IsReference (1,1) logical = false
    end
    
    events
        % InstanceChanged - A plain property of this instance was assigned.
        %
        %   Raised on the instance that owns the property. Not raised for
        %   linked or embedded properties; those raise
        %   PropertyWithLinkedInstanceChanged instead.
        %
        %   The listener is passed event data carrying these four
        %   properties, which are the contract:
        %       NewValue         - the value assigned
        %       OldValue         - the value it replaced
        %       IsLinkedProperty - false for this event
        %       IsPropertyOf     - the instance the property belongs to
        %
        %   Read the fields rather than testing the class of the event
        %   data; the class itself is an implementation detail.
        InstanceChanged

        % PropertyWithLinkedInstanceChanged - A linked property was assigned,
        % or a property of a linked instance was assigned through this one.
        %
        %   Raised on the instance the assignment was addressed to, not on
        %   the linked instance that ultimately changed.
        %
        %   Carries the same four properties as InstanceChanged, with
        %   IsLinkedProperty true.
        PropertyWithLinkedInstanceChanged
    end

    methods % Constructor
        function obj = Node(instance, name, value)
            arguments
                instance (1,:) {mustBeA(instance, "struct")} = struct.empty     % Use mustBeA instead of type specification (e.g., 'instance struct') to avoid MATLAB's forced conversion of input arguments to 'struct'. Using 'mustBeA' only validates the type without attempting conversion, which prevents unexpected behavior if a non-struct is passed.
            end
            arguments (Repeating)
                name (1,1) string
                value
            end

            obj.id = obj.generateInstanceId();

            if isempty(instance)
                % IsReference is not a property of the type. It marks the
                % instance as standing for a node that is not here, and is
                % only accepted with an id and nothing else.
                [name, value, isReference] = extractIsReference(name, value);
                nvPairs = [name; value];
                if ~isempty(nvPairs)
                    obj.set(nvPairs{:});
                end
                obj.IsReference = isReference;
            else
                if ~isscalar(instance) % Preallocate object array
                    obj(1, numel(instance)) = feval( class(obj) );
                    % Growing the array fills the elements in between with
                    % copies of one default object, so those copies share
                    % the id that object generated. Every element gets its
                    % own blank node id here; fromStruct replaces it when
                    % the struct carries an identifier.
                    for i = 1:numel(obj)
                        obj(i).id = obj(i).generateInstanceId();
                    end
                end
                for i = 1:numel( instance )
                    % Todo: Separate method to handle reference structure.
                    obj(i) = obj(i).fromStruct(instance(i)); %#ok<AGROW>
                    fields = fieldnames(instance(i));
                    if isscalar(fields) && ismember(fields, ["x_id", "at_id"])
                        obj(i).IsReference = true; %#ok<AGROW>
                    end
                end
                % Initializing from struct and name-value pairs should be
                % mutually exclusive. Warn if name-value pairs were given.
                obj.warnIfPropValuesSupplied(name)
            end

            % An empty id, given by name-value (id="") or as an empty
            % string identifier in a struct, is replaced by a blank node id.
            for i = 1:numel(obj)
                if isempty(char(obj(i).id))
                    obj(i).id = obj(i).generateInstanceId(); %#ok<AGROW>
                end
            end
        end
    end

    methods % Methods accepting visitors
        function instance = resolve(obj, options)
        % resolve - Resolve a reference node/instance based on it's identifier (IRI)
        %
        % Syntax:
        %   instance = instance.resolve(Name, Value)
        %
        % Input Arguments:
        %  - instance (openminds.Node) - 
        %    an openMINDS typed metadata instance
        %
        % Output Arguments:
        %  - instance - the resolved instance or instances. Resolving a
        %    reference whose type was not known produces an instance of a
        %    different class, so the result is returned rather than
        %    assigned in place. If an array resolves to more than one
        %    class, the result is a cell array.
        %
        %  - options (name-value pairs) -
        %    Optional name-value pairs. Available options:
        %
        %    - NumLinksToResolve (numeric) -
        %      Number of links to resolve (Default = 0)
        %
        %    - Resolver (resolver) - 
        %      An instance of a Resolver. By default, a resolver is
        %      selected from a registry of link resolvers based on the IRI
        %      of the instance to be resolved.
        %
        % See also: openminds.registerLinkResolver

            arguments
                obj (1,:) openminds.Node
                options.NumLinksToResolve = 0
                options.LinkResolver openminds.interface.LinkResolver
                % options.IsEmbedded = false - Todo?
            end

            if isempty(obj)
                instance = obj; % Nothing to resolve; keep the class of the empty array
                return
            end

            visitorOptions = {"RemainingLinkDepth", options.NumLinksToResolve};
            if isfield(options, 'LinkResolver')
                visitorOptions = [visitorOptions, {"LinkResolver", options.LinkResolver}];
            end

            % Results are collected in a cell array rather than assigned
            % back into obj, because resolving a reference whose type was
            % unknown produces an instance of a different class, which
            % cannot be stored in an array of the original class.
            resolved = cell(1, numel(obj));
            for i = 1:numel(obj)
                % A fresh visitor per element, so the visited registry of
                % one element does not stop a shared node from being
                % resolved for the next.
                visitor = openminds.internal.resolver.ResolvingVisitor(visitorOptions{:});
                resolved{i} = visitor.visit(obj(i));
            end

            resolvedClasses = cellfun(@class, resolved, 'UniformOutput', false);
            if isscalar(unique(resolvedClasses))
                instance = [resolved{:}];
            else
                % Instances of different types cannot form an object array
                instance = resolved;
            end
        end

        function str = serialize(obj, options)
        % serialize - Serialize this node and the graph below it
        %
        %   Syntax:
        %       str = serialize(instance)
        %       str = serialize(instance, Name=Value)
        %       str = serialize(instance, Serializer=serializer)
        %
        %   Description:
        %       With no arguments the instance is serialized to JSON-LD with
        %       default settings. Name-value arguments configure that default
        %       serializer; the options are RecursionDepth, PropertyNameSyntax,
        %       IncludeIdentifier, IncludeEmptyProperties, PropertyFilter,
        %       EnableCaching, EnableValidation, OutputEncoding, PrettyPrint
        %       and OutputMode.
        %
        %       Pass Serializer to use one built elsewhere, such as for a
        %       different format. A serializer already carries its own
        %       configuration, so it cannot be combined with the options
        %       above.
        %
        %   Example:
        %       % Emit only the properties being changed
        %       str = subject.serialize(PropertyFilter=["lookupLabel" "species"]);
            arguments
                obj
                options.Serializer openminds.base.Serializer {mustBeScalarOrEmpty} = ...
                    openminds.internal.serializer.JsonLdSerializer.empty
                options.?openminds.internal.serializer.SerializationConfig
            end

            configOptions = rmfield(options, "Serializer");

            if isempty(options.Serializer)
                nvPairs = namedargs2cell(configOptions);
                serializer = openminds.internal.serializer.JsonLdSerializer(nvPairs{:});
            else
                if ~isempty(fieldnames(configOptions))
                    error("openMINDS:Node:SerializerAndOptions", ...
                        ['A serializer carries its own configuration, so it ', ...
                         'cannot be combined with serialization options. ', ...
                         'Configure the serializer when constructing it, or ', ...
                         'omit Serializer and pass the options here.'])
                end
                serializer = options.Serializer;
            end

            str = serializer.serialize(obj);
        end
    
        function savedIdentifier = save(obj, metadataStore, options)
            arguments
                obj (1,:) openminds.Node
                metadataStore openminds.interface.MetadataStore
                options.IsEmbedded (1,1) logical = false
            end
            savedIdentifier = strings(size(obj));
            for i = 1:numel(obj)
                savedIdentifier(i) = metadataStore.save(obj(i), "IsEmbedded", options.IsEmbedded);
                if ~strcmp(obj(i).id, savedIdentifier(i))
                    obj(i).id = savedIdentifier(i); % Update identifier of object
                end
            end
        end
    end

    methods

        function tf = isReference(obj)
        % isReference - Whether this instance stands for a node rather than being one
        %
        %   Syntax:
        %       tf = isReference(instance)
        %
        %   Description:
        %       A reference carries an identifier and nothing else, and names
        %       a node that is not present: a stub read from a document, a
        %       placeholder created with only an IRI, or a link that has not
        %       been resolved. A node that merely has no properties set is
        %       not a reference. A reference is never written as a document
        %       of its own and is not counted as a node of a collection.
        %
        %       Returns one logical per element, so it works on an array.
        %
        %   See also openminds.Node/resolve

            tf = false(1, numel(obj));
            for i = 1:numel(obj)
                tf(i) = obj(i).IsReference;
            end
        end
    end

    methods (Access = public, Hidden)

        function typeName = getTypeName(obj)
            typeName = openminds.internal.utility.getTypeName(class(obj));
        end

        function tf = isUnresolved(obj)
        % isUnresolved - Deprecated, use isReference
        %
        %   Kept so existing callers keep working. Warns once per session.

            persistent hasWarned
            if isempty(hasWarned)
                hasWarned = true;
                warning('openMINDS:Schema:IsUnresolvedDeprecated', ...
                    ['isUnresolved is deprecated and will be removed in a ', ...
                    'future release. Use isReference instead.'])
            end

            tf = obj.isReference();
        end
    end

    methods (Access = public, Hidden) % Todo: Access = ?visitor
        function linkedInstances = getLinkedInstances(obj)
        % getLinkedInstances - Get all linked instances as a cell array

            arguments
                obj (1,1) openminds.Node % Currently only support scalar
            end

            linkedInstances = {};
            linkedPropertyNames = fieldnames(obj.LINKED_PROPERTIES);
            
            for propName = string( row(linkedPropertyNames) )
                propValue = obj.(propName);
                if ~isempty( propValue ) % Todo: Add method for checking if node is empty
                    % Concatenate instances in a cell array
                    if openminds.utility.isMixedInstance(propValue)
                        linkedInstances = [linkedInstances, {propValue.Instance}]; %#ok<AGROW>
                    elseif openminds.utility.isInstance(propValue)
                        linkedInstances = [linkedInstances, num2cell(propValue)]; %#ok<AGROW>
                    end
                end
            end
        end

        function embeddedInstances = getEmbeddedInstances(obj)
        % getEmbeddedInstances - Get all embedded instances as a cell array
           
            arguments
                obj (1,1) openminds.Node % Currently only support scalar
            end

            embeddedInstances = {};
            embeddedPropertyNames = fieldnames(obj.EMBEDDED_PROPERTIES);
            
            for propName = string( row(embeddedPropertyNames) )
                propValue = obj.(propName);
                if ~isempty( propValue )
                    if openminds.utility.isMixedInstance(propValue)
                        embeddedInstances = [embeddedInstances, {propValue.Instance}]; %#ok<AGROW>
                    elseif openminds.utility.isInstance(propValue)
                        embeddedInstances = [embeddedInstances, num2cell(propValue)]; %#ok<AGROW>
                    end
                end
            end
        end
    
        function linkedIdentifiers = getUnresolvedLinkIdentifiers(obj)
        % getUnresolvedLinkIdentifiers - Retrieve identifiers of unresolved links
        %
        % Syntax:
        %   linkedIdentifiers = getUnresolvedLinkIdentifiers(obj) retrieves the identifiers 
        %   of instances that are not resolved.
        %
        % Input Arguments:
        %   obj - An object containing linked instances to be checked for 
        %   resolution status.
        %
        % Output Arguments:
        %   linkedIdentifiers - A cell array (1xN) containing identifiers of
        %   unresolved linked instances.

            arguments
                obj (1,1) openminds.Node % Currently only support scalar
            end

            linkedInstances = obj.getLinkedInstances();
            
            numInstances = numel(linkedInstances);
            isUnresolved = false(1, numInstances);
            for i = 1:numInstances
                isUnresolved(i) = linkedInstances{i}.isReference();
            end

            unresolvedInstances = linkedInstances(isUnresolved);
            numUnresolvedInstances = numel(unresolvedInstances);
            linkedIdentifiers = cell(1, numUnresolvedInstances);
            for i = 1:numUnresolvedInstances
                linkedIdentifiers{i} = unresolvedInstances{i}.id;
            end
        end
        
    end

    methods (Hidden) % Todo: remove?
        function str = char(obj)
            str = obj.getDisplayLabel();
        end
    end

    methods (Hidden) % Overrides subsref & subsasgn (seal?)

        function obj = subsasgn(obj, subs, value)
            
            import openminds.internal.event.PropertyValueChangedEventData
            import openminds.internal.utility.getTypeDocLink

            if isequal(obj, [])
                % As far as I understand, this only occurs during property
                % initialization of properties with a defined class, in
                % which case the obj has to be assigned with an instance of
                % the correct class.
                obj = eval(sprintf('%s.empty', class(value)));
            end

            if obj.isSubsForLinkedProperty(subs) || obj.isSubsForEmbeddedProperty(subs)
                propName = subs(1).subs;

                if isscalar(subs)
                    propName = subs(1).subs;
                    className = class(obj.(propName));
                
                    % Get the actual instance from a MixedTypeSet subclass.
                    if contains(className, 'openminds.internal.mixedtype')
                        try
                            % Place the openMINDS instance object in a
                            % MixedTypeSet wrapper class
                            classFcn = str2func(className);
                            value = classFcn(value);
                        catch MECause
                            msg = sprintf("Error setting instance of linked type '%s' of class '%s'. ", propName, class(obj));
                            errorStruct.identifier = 'LinkedProperty:CouldNotRetrieveInstance';
                            errorStruct.message = msg + MECause.message;
                            errorStruct.stack = struct('file', '', 'name', class(obj), 'line', 0);
                            error(errorStruct)
                        end
                    end
                elseif numel(subs) > 1
                    % Pass for now.
                    % This case should be handled below? What if multiple
                    % instances should be placed in the mixedtype wrapper?
                end

                try
                    if isscalar(subs)
                        % Assigning a linked property
                        oldValue = obj.subsref(subs);

                        obj = builtin('subsasgn', obj, subs, value);

                        % Assign new value and trigger event
                        evtData = PropertyValueChangedEventData(value, oldValue, true, obj); % true for linked prop
                        obj.notify('PropertyWithLinkedInstanceChanged', evtData)

                    elseif numel(subs) > 1 && strcmp(subs(2).type, '.')
                        % Modifying a linked property
                        
                        linkedObj = obj.subsref(subs(1));
                        if isa(linkedObj, 'cell')
                            className = class(obj.(subs(1).subs));
                            if contains(className, 'openminds.internal.mixedtype')
                                % Todo: Check if instances in cell array
                                % are of different types.
                                error('Can not use indexing assignment for instances of different types')
                            else
                                error('Unexpected error occurred, please report')
                            end
                        end
                        oldValue = linkedObj.subsref(subs(2:end));

                        % Assign new value and trigger event
                        linkedObj.subsasgn(subs(2:end), value);
                        evtData = PropertyValueChangedEventData(value, oldValue, true, obj); % true for linked prop
                        obj.notify('PropertyWithLinkedInstanceChanged', evtData)

                    elseif numel(subs) > 1 && strcmp(subs(2).type, '()')
                        try
                            % linkedObj = obj.subsref(subs(1:2));
                            obj = builtin('subsasgn', obj, subs, value);

                        catch MECause

                            switch MECause.identifier
                                case 'MATLAB:badsubscript'
                                    % Bad subscript might occur when
                                    % someone tries to assign a value to a
                                    % part of the array that does not exist
                                    % yet. Use builtin subasgn to deal with
                                    % this... This should be improved, as
                                    % empty values default to empty double,
                                    % but should be empty object of correct
                                    % instance type.
                                    try
                                        if obj.isSubsForMixedTypePropertyValue(subs)
                                            className = class( obj.(subs(1).subs) );
                                            value = feval(className, value);
                                        end
                                        obj = builtin('subsasgn', obj, subs, value);
                                    catch ME
                                        errorStruct.identifier = ME.identifier;
                                        errorStruct.message = ME.message;
                                        errorStruct.stack = struct('file', '', 'name', class(obj), 'line', 0);
                                        error(errorStruct)
                                    end

                                    % obj.subsasgn(subs, value);
                                otherwise
                                    ME = MException('OPENMINDS_MATLAB:UnhandledIndexAssignment', ...
                                        'Unhandled index assignment, please report');
                                    ME.addCause(MECause)
                                    throw(ME)
                            end
                        end

                    else
                        error('Unhandled indexing assignment')
                    end
                catch ME
                    errorStruct.identifier = 'LinkedProperty:InvalidType';
                    if contains(ME.message, 'Error setting property')
                        errorStruct.message = ME.message;
                    else
                        classDocLink = getTypeDocLink(class(obj), 'Help popup'); % Todo: Dataset or openminds.core.Dataset?
                        msg = sprintf("Error setting property '%s' of class '%s'. ", propName, classDocLink);
                        errorStruct.message = msg + ME.message;
                    end
                    errorStruct.stack = struct('file', '', 'name', class(obj), 'line', 0);
                    error(errorStruct)
                end
                
                % fprintf('set linked property of %s\n', class(obj))
            else
                if ~isempty(obj)
                    try
                        oldValue = builtin('subsref', obj, subs);
                    catch MECause
                        switch MECause.identifier
                            case 'MATLAB:badsubscript'
                                % Old value was not assigned, expanding array
                                obj = builtin('subsasgn', obj, subs, value);
                        end
                    end
                else
                    oldValue = [];
                end
                
                obj = builtin('subsasgn', obj, subs, value);

                if ~isempty(obj)
                    if obj.isSubsForPublicPropertyValue(subs)
                        if isscalar(obj)
                            evtSource = obj;
                        else
                            if strcmp(subs(1).type, '()')
                                evtSource = builtin('subsref', obj, subs(1));
                            else
                                error('Unexpected error. Please report')
                            end
                        end
                        evtData = PropertyValueChangedEventData(value, oldValue, false, evtSource); % false for property which is not embedded or linked
                        evtSource.notify('InstanceChanged', evtData)
                        % fprintf('Set "primitive" property type of %s\n', class(obj))
                    end
                end
            end

            if ~nargout
                clear obj
            end
        end

        function varargout = subsref(obj, subs)
        % subsref - Overrides subsref for customized indexing on properties

            numOutputs = nargout;
            varargout = cell(1, numOutputs);
                            
% %             if numel(obj) > 1
% %                 if obj.isSubsForProperty(subs)
% %                     varargout = cell(numel(obj), 1);
% %                     for i = 1:numel(obj)
% %                         varargout{i} = obj(i).subsref(subs);
% %                     end
% %                     return
% %                 end
% %             end

            if obj.isSubsForLinkedProperty(subs) || obj.isSubsForEmbeddedProperty(subs)
                
                if numel(obj) > 1
                    linkedTypeValues = cell(size(obj));
                    for ii = 1:numel(obj)
                        linkedTypeValues{ii} = builtin('subsref', obj(ii), subs(1));
                    end
                    try
                        linkedTypeValues = [linkedTypeValues{:}];
                    catch concatenationError
                        % Values of different classes cannot form one
                        % array, and the code below needs one array to
                        % dispatch further indexing. Report this instead
                        % of returning a cell.
                        heterogeneousError = MException( ...
                            'openMINDS:Node:HeterogeneousPropertyValues', ...
                            ['Property "%s" holds values of different types ', ...
                            'across the instances, so they cannot be returned ', ...
                            'as one array. Index one instance at a time.'], ...
                            subs(1).subs);
                        throw(heterogeneousError.addCause(concatenationError))
                    end
                else
                    linkedTypeValues = builtin('subsref', obj, subs(1));
                end

                if openminds.utility.isMixedInstance(linkedTypeValues)

                    % Specify special handling when calling methods of a
                    % mixed type instance.

                    % method fallback
                    if numel(subs) >= 2
                        if strcmp( subs(2).type, '.' ) && ismethod(linkedTypeValues, subs(2).subs)
                            if nargout == 0
                                % Todo: need try/catch in case method does not return
                                res = builtin('subsref', linkedTypeValues, subs(2:end));
                                varargout = {res};
                            else
                                [varargout{:}] = builtin('subsref', linkedTypeValues, subs(2:end));
                            end
                            return
                        end
                    end

                    % Todo: Is this necessary, resolve is a method, and this
                    % should not be reached. Is there any situation, where we
                    % call resolve and should moved on with further subsref of
                    % resolved instances, i.e support chained indexing?
                    if strcmp( subs(end).subs, 'resolve')
                        if numel(subs) == 2
                            if strcmp(subs(end).type, '.') && strcmp(subs(end).subs, 'resolve')
                                linkedTypeValues.resolve()
                                subs(end) = [];
                                % return
                            end
                        elseif numel(subs) == 3
                            if strcmp(subs(end).type, '.') && strcmp(subs(end).subs, 'resolve')
                                linkedTypeValues = builtin('subsref', linkedTypeValues, subs(2));
                                linkedTypeValues.resolve()
                                subs(end) = [];
                                % return
                            end
                        elseif numel(subs) == 4
                            error('Internal error: Not implemented')
                        end
                    end

                    % linkedTypeValues is an array of mixed types. The
                    % actual object(s) need to be retrieved from an
                    % "Instance" property.
                    mixedTypeCellArray = {linkedTypeValues.Instance};
                    instanceType = cellfun(@(c) class(c), mixedTypeCellArray, 'uni', false);

                    if numel(subs) > 1 && numel( unique(instanceType) ) > 1
                        % If nested indexing is performed, proceed with the
                        % cell array of mixed types.
                        values = mixedTypeCellArray;
                    else
                        % Otherwise, resolve "unmixed" or "mixed" type
                        % output now.
                        mixedTypeClassName = class(linkedTypeValues);
                        values = obj.resolveMixedTypeOutput(mixedTypeCellArray, mixedTypeClassName);
                    end
                else
                    values = linkedTypeValues;
                end
                
                if numel(subs) > 1
                    % Todo: Remove as this appears to be unused
                    if strcmp( subs(2).type, '()' ) && iscell(values)
                        % subs(2).type = '{}';
                    end

                    if numOutputs > 0
% % %                         if isequal(subs(2).type, '()') || isequal(subs(2).type, '{}')
% % %                             numInstances = numel(values);
% % %                             if ~ismember([subs(2).subs{:}], 1:numInstances)
% % %                                 [varargout{:}] = deal([]);
% % %                             else
% % %                                 [varargout{:}] = builtin('subsref', values, subs(2:end));
% % %                             end
% % %                         else
% % %
% % %                         end
                        if openminds.utility.isInstance(values)
                            if numel(values) == numOutputs
                                for i = 1:numel(values)
                                    varargout{i} = values(i).subsref(subs(2:end));
                                end
                            else
                                varargout = cell(1, numOutputs);
                                [varargout{:}] = values.subsref(subs(2:end));
                            end
                        else
                            varargout = cell(1, numOutputs);
                            [varargout{:}] = builtin('subsref', values, subs(2:end));
                        end
                    else
                        if openminds.utility.isMixedInstance(linkedTypeValues)
                            % Takes care of nested indexing into a property
                            % with mixed types.
                            res = builtin('subsref', values, subs(2:end));
                            outValue = obj.resolveMixedTypeOutput(res, class(linkedTypeValues));
                            varargout = {outValue};
                        else
                            builtin('subsref', values, subs(2:end))
                        end
                    end
                else
                    if numOutputs > 0
                        if numel(values) == numOutputs
                            for i = 1:numel(values)
                                varargout{i} = values(i);
                            end
                        else
                            varargout = cell(1, numOutputs);
                            [varargout{:}] = values;
                        end
                    else
                        varargout = values;
                    end
                end
            else
                if numOutputs > 0
                    varargout = cell(1, numOutputs);
                    [varargout{:}] = builtin('subsref', obj, subs);
                else
                    try
                        % First we try to collect output(s) using builtin assign
                        varargout = builtin('subsref', obj, subs);
                        if ~iscell(varargout)
                            varargout = {varargout};
                        end
                    catch ME
                        % If the assignment/method does not have any return
                        % arguments, we fall back to using builtin without
                        % collecting / requiring any outputs.
                        if strcmp(ME.identifier, 'MATLAB:TooManyOutputs')
                            builtin('subsref', obj, subs);
                        else
                            % If assignment failed for any other reason, we
                            % rethrow the exception.
                            rethrow(ME)
                        end
                    end
                end
            end
        end

        function n = numArgumentsFromSubscript(obj, s, indexingContext)
            if (obj(1).isSubsForLinkedProperty(s) || obj(1).isSubsForEmbeddedProperty(s)) && numel(s) > 1
                
                % if strcmp(s(1).type, '.') && strcmp(s(2).type, '()')
                %     %linkedTypeValues = builtin('subsref', obj, s(1:2));
                %     linkedTypeValues = obj.subsref(s(1:2));
                %
                % elseif strcmp(s(1).type, '.')
                %     linkedTypeValues = builtin('subsref', obj, s(1));
                % end

                linkedTypeValues = builtin('subsref', obj, s(1));

                if openminds.utility.isMixedInstance(linkedTypeValues)
                    linkedTypeValues = {linkedTypeValues.Instance};
                end

                if strcmp( s(2).type, '()' ) && iscell(linkedTypeValues)
                    s(2).type = '{}';
                end
                try
                    n = builtin('numArgumentsFromSubscript', [linkedTypeValues{:}], s(2:end), indexingContext);
                catch
                    n = builtin('numArgumentsFromSubscript', linkedTypeValues, s(2:end), indexingContext);
                end
            else
                n = builtin('numArgumentsFromSubscript', obj, s, indexingContext);
            end
        end
    end

    methods (Access = private) % Introspective utility methods
        
        function tf = isSubsForProperty(obj, subs)
            tf = strcmp( subs(1).type, '.' ) && isprop(obj(1), subs(1).subs);
        end

        function tf = isSubsForLinkedProperty(obj, subs)
        % Return true if subs represent dot-indexing on a linked property
            
            if numel(obj) >= 1
                tf = strcmp( subs(1).type, '.' ) && isfield(obj(1).LINKED_PROPERTIES, subs(1).subs);
            else
                linkedProps = eval( sprintf( '%s.LINKED_PROPERTIES', class(obj) ));
                tf = strcmp( subs(1).type, '.' ) && isfield(linkedProps, subs(1).subs);
            end
        end

        function tf = isSubsForEmbeddedProperty(obj, subs)
        % Return true if subs represent dot-indexing on a linked property
            
            if numel(obj)>=1
                tf = strcmp( subs(1).type, '.' ) && isfield(obj(1).EMBEDDED_PROPERTIES, subs(1).subs);
            else
                embeddedProps = eval( sprintf( '%s.EMBEDDED_PROPERTIES', class(obj) ));
                tf = strcmp( subs(1).type, '.' ) && isfield(embeddedProps, subs(1).subs);
            end
        end

        function tf = isSubsForMixedTypePropertyValue(obj, subs)
            
            tf = false;
            if strcmp( subs(1).type, '.' )
                if contains( class( obj.(subs(1).subs) ), 'mixedtype' )
                    tf = true;
                end
            end
        end

        function tf = isSubsForPublicPropertyValue(obj, subs)
        % Return true if subs represent dot-indexing on a public property
            
            tf = false;

            tempSubs = subs;

            % If we are indexing into a subset of the objects, lets strip
            % of the first subs element.
            if strcmp( tempSubs(1).type, '()' )
                if isscalar(tempSubs) % i.e instance() or instance(2) 
                    return
                else
                    tempSubs = tempSubs(2:end);
                end
            end
    
            % If subs represent dot-indexing, check if it is for a public
            % property
            if strcmp( tempSubs(1).type, '.' )
                propNames = properties(obj);
                tf = any( strcmp(tempSubs.subs, propNames) );
            end
        end
    end

    methods (Access = private)
                      
        function outValues = resolveMixedTypeOutput(~, values, mixedTypeClassName)
        % resolveMixedTypeOutput - Resolve how to output mixed type array
        %
        %   Inputs:
        %       values             : cell array of instances
        %       mixedTypeClassName : name of the mixed type class for
        %                            elements of values
        %
        %   If all instances have the same type, the output will be an
        %   array of objects of that type, otherwise return instances as a
        %   mixed type array

            if isa(values, 'cell')
                instanceType = cellfun(@(c) class(c), values, 'uni', false);
            else
                instanceType = string(class(values));
            end
            if isscalar( unique(instanceType) )
                if iscell(values)
                    outValues = [values{:}];
                else
                    outValues = values;
                end
            else
                outValues = feval(mixedTypeClassName, values);
            end
        end
    end

    methods (Access = protected) % Methods related to setting new values
        function instanceId = generateInstanceId(obj) %#ok<MANU>
        %generateInstanceId Generate a unique instance id.

        % Todo/idea: Specify custom identifier generator
            
            uuidStr = openminds.internal.utility.string.getUUID();
            
            % Use type prefix (currently inactive)
            % schemaName = obj.getTypeName( class(obj) );
            % instanceId = sprintf('%s/%s', schemaName, uuidStr);
            
            % Use blank node identifier prefix
            instanceId = "_:" + uuidStr;
        end
    
        function warnIfPropValuesSupplied(~, name)
            if ~isempty(name)
                nameStr = strjoin("  - " + string(name), newline);
                warning('openMINDS:InstanceConstructor:NameValuePairsIgnored', ...
                    ['The following name-value pairs were ignored when ', ...
                    'creating an instance using a struct:\n%s'], nameStr)
            end
        end
    end

    methods (Access = protected) % Methods related to object display
        function displayLabel = getDisplayLabel(obj)
            %schemaShortName = obj.getTypeName(class(obj));

            % Use regexp to extract to schema name and the first part
            % of the uuid
            str = regexp(obj.id, '^\w*-\w*(?=-)', 'match', 'once');
            displayLabel = sprintf("%s", str);
        end

        function str = createLabelForMissingLabelDefinition(obj)
            % Note: Currently not in use.
            classNames = split( class(obj), '.');
            str = sprintf('<Unlabeled %s>', classNames{end});
        end

        function annotation = getAnnotation(obj, ~)
        % getAnnotation - Get annotation for type
            import openminds.internal.utility.getTypeDocLink
            annotation = getTypeDocLink( class(obj) );
        end

        function requiredProperties = getRequiredProperties(obj)
            requiredProperties = obj.Required;
        end
    end

    methods (Access = ?openminds.internal.mixin.StructAdapter)
        function assignInstanceId(obj, id)
            obj.id = id;
        end
    end

    methods % Property set methods
        function set.IsReference(obj, value)
            % A reference is an id and nothing else. Marking a populated
            % node as a reference would make a collection skip it, so the
            % next save would drop it without a word. That is refused.
            if value && obj.hasPropertyValues()
                error('openMINDS:Schema:ReferenceWithProperties', ...
                    ['A populated instance cannot be marked as a reference. ', ...
                    'A reference is an id and nothing else.'])
            end
            obj.IsReference = value;
        end
    end

    methods (Access = private)
        function tf = hasPropertyValues(obj)
        % hasPropertyValues - Whether any property of the type holds a value
        %
        %   The id is not a property of the type and does not count.

            tf = false;
            propertyNames = setdiff(string(obj.PropertyNames), "id");
            for i = 1:numel(propertyNames)
                if hasValue(obj.(propertyNames(i)))
                    tf = true;
                    return
                end
            end
        end
    end

    methods (Access = ?openminds.internal.resolver.ResolvingVisitor)
        function markResolved(obj)
        % markResolved - Record that this node is no longer a reference
            obj.IsReference = false;
        end
    end

    methods
        function typeIRI = getTypeIRI(obj)
        % getTypeIRI - IRI of this node's openMINDS type

            % Using eval to ensure it also works for empty objects:
            typeIRI = eval(sprintf('%s.X_TYPE', class(obj)));
        end
    end

    methods (Access = ?openminds.internal.mixin.CustomInstanceDisplay)
        function iri = getHeaderIRI(obj)
            iri = obj.getTypeIRI();
        end
    end
    
end

function x = row(x)
    assert(isrow(x) || iscolumn(x), 'Input must be a vector')
    if ~isrow(x)
        x = transpose(x);
    end
end

function [name, value, isReference] = extractIsReference(name, value)
% Split the IsReference flag from the property name-value pairs.
%
%   A reference carries an identifier and nothing else, so the flag is
%   accepted only together with an id and no other property. Without the
%   flag an instance is a node, whatever its id looks like.

    isFlag = cellfun(@(n) n == "IsReference", name);
    isReference = false;

    if ~any(isFlag)
        return
    end

    flagValue = value{isFlag};
    if ~(islogical(flagValue) && isscalar(flagValue))
        error('openMINDS:Schema:InvalidIsReference', ...
            'IsReference must be a scalar logical.')
    end
    isReference = flagValue;
    name(isFlag) = [];
    value(isFlag) = [];

    if isReference
        isId = cellfun(@(n) n == "id", name);
        if ~any(isId) || ~all(isId)
            error('openMINDS:Schema:ReferenceWithProperties', ...
                ['A reference is created from an id and nothing else. ', ...
                'Give IsReference=true together with an id and no other property.'])
        end
    end
end

function tf = hasValue(propertyValue)
% Whether a property value is set, by the same rule the serializer uses
% to decide what to write.

    if isempty(propertyValue)
        tf = false;
    elseif isstring(propertyValue) && isscalar(propertyValue)
        tf = ~(propertyValue == "" || ismissing(propertyValue));
    elseif isdatetime(propertyValue)
        tf = ~all(isnat(propertyValue));
    else
        tf = true;
    end
end

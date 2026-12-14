classdef Collection < handle
%Collection A collection of openMINDS instances that can be saved to and
% loaded from disk.
%
% Syntax:
%   collection = openminds.Collection() creates a new empty collection
%
%   collection = openminds.Collection(instanceA, instanceB, ...) creates a
%   new collection and populates with instances. instanceA, instanceB etc
%   can be instances of openMINDS metadata or files holding serialized
%   openMINDS metadata (jsonlds)
%
% Methods highlights:
%   - add           Add instances to collection
%   - updateLinks   Update collection
%   - save          Save instances of collection to file
%   - load          Load instances from file and add to collection
%
% Examples:
%
%   collection.add(instanceC, instanceD) adds more instances to the
%   collection.
%
%   collection.updateLinks() updates the collection by checking if any of
%   the instances in the collection has linked types that are not added to
%   the collection yet.
%
%   collection.save(filePath) saves a collection to a jsonld file. Please
%   specify the filePath including the file extension.
%
%   collection.load(filePath) loads metadata instances from a file and adds
%   them to the collection.
%
%   For more details on how to create a new Collection:
%   See also openminds.Collection/Collection

%   Todo: Validation.
%   - Linked subject states should have same subject
%   - Add method to update links for specified instances

% Need mechanism to check if embedded nodes are added to the collection

    properties
        % Name of the metadata collection
        Name (1,1) string

        % Description of the metadata collection
        Description (1,1) string
    end

    properties (Dependent, Access = private)
        NumNodes
        NumTypes
    end

    properties (SetAccess = protected)
        % Nodes - Dictionary storing instances as values with identifiers
        % as keys
        Nodes {mustBeA(Nodes, ["dictionary", "containers.Map"])} = containers.Map %#ok<MCHDP> Constructor will overwrite
    end

    properties (SetAccess = protected, Hidden)
        % TypeMap - Keeps a map/dictionary of types and instance ids to
        % efficiently extract instances of a specific type.
        TypeMap {mustBeA(TypeMap, ["dictionary", "containers.Map"])} = containers.Map %#ok<MCHDP> Constructor will overwrite
    end

    properties (Access = private, Transient)
        % NodesBeingAdded - Nodes that addNode has started adding but not
        % yet registered in Nodes. addNode adds a node's linked nodes
        % before it registers the node itself, so when a chain of links
        % leads back to that node, Nodes does not contain it yet. addNode
        % finds it here instead and returns without following its links
        % again. Entries are matched by object identity (==), not by
        % identifier, because two different node objects can carry the
        % same identifier.
        NodesBeingAdded (1,:) cell = {}
    end

    properties (SetAccess = protected)
        % MetadataStore - Optional metadata store for saving/loading
        MetadataStore openminds.interface.MetadataStore = openminds.internal.FileMetadataStore.empty
    end

    properties (Access = private)
        % LibraryLookups - Map from the class and identifier of a
        % reference to a controlled instance to the library instance that
        % is its node, or [] when the reference stays a link
        LibraryLookups containers.Map

        % NumBlankNodeIdentifiers - Number of blank node identifiers that
        % getBlankNodeIdentifier has given out. A node is given its
        % identifier before it is registered in Nodes, so the number of
        % nodes does not tell how many identifiers are taken.
        NumBlankNodeIdentifiers (1,1) double = 0
    end

    methods % Constructor
        function obj = Collection(instance, options)
        % Create an instance of an openMINDS collection
        %
        %   USAGE:
        %
        %   collection = openminds.Collection() creates a collection for
        %   adding metadata instances
        %
        %   collection = openminds.Collection(instanceA, instanceB, ...)
        %   creates a collection and populates it with the provided
        %   instances. Note: Linked types of the provided instances will be
        %   added automatically.
        %
        %   collection = openminds.Collection(filepathA, filePathB, ...)
        %   creates a collection and loads instances from files. Note:
        %   Currently supports metadata instances saved as jsonld files.
        %
        %   collection = openminds.Collection(rootFolderPath)
        %   creates a collection and loads instances from files in a root
        %   folder.
        %
        %   collection = openminds.Collection(..., 'MetadataStore', store)
        %   creates a collection with the specified metadata store. If no
        %   instances are provided, the collection will automatically load
        %   instances from the store.

        %   collection = openminds.Collection(..., NameA, ValueA, ... )
        %   also specifies optional name value pairs when creating the
        %   collection.
        %
        %   Name-Value Pairs:
        %       - Name : A name for the collection
        %       - Description : A description of the collection
        %       - MetadataStore : A metadata store for saving/loading instances

            arguments (Repeating)
                instance % openminds.Node
            end
            arguments
                options.Name (1,1) string = ""
                options.Description (1,1) string = ""
                options.MetadataStore openminds.interface.MetadataStore = openminds.internal.FileMetadataStore.empty
            end

            % Initialize protected maps
            if exist("isMATLABReleaseOlderThan", "file") ...
                    && not(isMATLABReleaseOlderThan("R2022b"))
                obj.Nodes = dictionary;
                obj.TypeMap = dictionary;
            else % Backwards compatibility
                obj.Nodes = containers.Map;
                obj.TypeMap = containers.Map;
            end
            obj.LibraryLookups = containers.Map('KeyType', 'char', 'ValueType', 'any');

            obj.initializeFromInstances(instance)

            obj.Name = options.Name;
            obj.Description = options.Description;
            obj.MetadataStore = options.MetadataStore;

            % Auto-load from MetadataStore if provided and no instances given
            if isempty(instance) && ~isempty(obj.MetadataStore)
                obj.load();
            end
        end
    end

    methods
        function numNodes = get.NumNodes(obj)
            if isa(obj.Nodes, 'dictionary')
                numNodes = numEntries(obj.Nodes);
            elseif isa(obj.Nodes, 'containers.Map')
                numNodes = length(obj.Nodes);
            end
        end

        function numTypes = get.NumTypes(obj)
            if isa(obj.TypeMap, 'dictionary')
                numTypes = numEntries(obj.TypeMap);
            elseif isa(obj.TypeMap, 'containers.Map')
                numTypes = length(obj.TypeMap);
            end
        end
    end

    methods
        function len = length(obj)
            len = obj.NumNodes;
        end

        function tf = isKey(obj, identifier)
        % isKey - Check if collection has a node with the given key / identifier
            tf = false;
            if obj.NumNodes > 0
                if isKey(obj.Nodes, identifier)
                    tf = true;
                end
            end
        end

        function add(obj, instance, options)
        % add - Add single or multiple metadata instances to the collection.
        %
        %   Example usage:
        %
        %       myCollection.add(personInstance)
        %
        %       myCollection.add(personInstanceA, personInstanceB, ...)

            arguments
                obj openminds.Collection % Object of this class
            end
            arguments (Repeating)
                instance % openminds.Node
            end
            arguments
                options.AddSubNodesOnly = false;
                options.AbortIfNodeExists = true;
            end

            for i = 1:numel(instance)
                thisInstance = instance{i};
                for j = 1:numel(thisInstance) % If thisInstance is an array
                    obj.addNode(thisInstance(j), ...
                        "AddSubNodesOnly", options.AddSubNodesOnly, ...
                        "AbortIfNodeExists", options.AbortIfNodeExists);
                end
            end
        end

        function tf = contains(obj, instance)
            % Todo:work for arrays
            tf = false;

            if obj.NumNodes > 0
                if isKey(obj.Nodes, instance.id)
                    tf = true;
                end
            end
        end

        function remove(obj, instance)
        % remove - Remove metadata instance from the collection

            if isstring(instance) || ischar(instance)
                instanceId = instance;
            elseif openminds.utility.isInstance(instance)
                instanceId = instance.id;
            else
                error('Unexpected type "%s" for instance argument', class(instance))
            end

            if obj.NumNodes > 0 && isKey(obj.Nodes, instanceId)
                try
                    instanceType = class( obj.Nodes{instanceId} );
                catch % < R2023a
                    instance = obj.Nodes(instanceId);
                    instanceType = class( instance{1} );
                end
                if isa(obj.Nodes, "dictionary")
                    obj.Nodes(instanceId) = [];
                else
                    obj.Nodes.remove(instanceId);
                end

                allIds = obj.TypeMap(instanceType);
                obj.TypeMap(instanceType) = { setdiff( allIds{1}, instanceId ) };
            else
                error('Instance with id %s is not found in collection', instanceId)
            end
        end

        function instance = get(obj, nodeKey)
            if exist("isMATLABReleaseOlderThan", "file") && not( isMATLABReleaseOlderThan("R2023b") )
                instance = obj.Nodes{nodeKey};
            else
                instance = obj.Nodes(nodeKey);
                instance = instance{1};
            end
        end

        function instances = getAll(obj)
        % getAll - Get all instances of collection
            % An unconfigured dictionary cannot return its values
            if obj.NumNodes == 0
                instances = {};
                return
            end

            instances = obj.Nodes.values();

            % For older MATLAB releases, the instances might be nested a
            % cell array, need to unnest if that's the case:
            if iscell(instances{1})
                instances = [instances{:}];
            end
        end

        function tf = hasType(obj, type)
            arguments
                obj
                type (1,1) string
            end

            tf = false;

            if obj.NumNodes == 0
                return
            end

            typeKeys = obj.TypeMap.keys;
            tf = any( endsWith(typeKeys, "."+type) ); %i.e ".Person"
        end

        function instances = list(obj, type, propertyName, propertyValue)
            arguments
                obj
                type (1,1) openminds.enum.Types
            end
            arguments (Repeating)
                propertyName (1,1) string
                propertyValue
            end

            instances = [];

            if obj.NumNodes == 0
                return
            end

            instanceKeys = obj.getInstanceKeysForType(type);
            if isempty(instanceKeys); return; end

            if isa(obj.Nodes, 'dictionary')
                instances = obj.Nodes(instanceKeys);
            else
                instances = cell(1, numel(instanceKeys));
                for i = 1:numel(instanceKeys)
                    instances{i} = obj.Nodes(instanceKeys{i});
                end
                instances = [instances{:}];
            end

            instances = [instances{:}]; % Create non-cell array

            % Filter by property values:
            for i = 1:numel(propertyName)
                thisName = propertyName{i};
                thisValue = propertyValue{i};

                instanceValues = {instances.(thisName)};

                keep = cellfun(@(c) isequal(c, thisValue), instanceValues);
                instances = instances(keep);
            end
        end

        function updateLinks(obj)
            % An empty collection has nothing to link, and an unconfigured
            % dictionary cannot return its values.
            if obj.NumNodes == 0
                return
            end

            allInstances = obj.Nodes.values;
            if isa(obj.Nodes, 'containers.Map')
                allInstances = [allInstances{:}];
            end

            if iscolumn(allInstances)
                allInstances = reshape(allInstances, 1, []);
            end

            for instance = allInstances
                obj.addNode(instance{1}, ...
                    'AddSubNodesOnly', true, ...
                    'AbortIfNodeExists', false);
            end
        end

        function outputPaths = save(obj, savePath, options)
        % save - Save the instance collection to disk.
        %
        %   collection.save(filePath) saves a collection to the specified file.
        %
        %   collection.save(folderPath, "SaveToSingleFile", false) saves a
        %   collection to individual files in a folder.
        %
        %     INPUT
        %     -----
        %
        %     savePath (str):
        %         either a file or a directory into which the metadata will be written.
        %
        %     OPTIONAL INPUT
        %     --------------
        %
        %     SaveToSingleFile (bool):
        %         if true (default), save the entire collection into a single file.
        %         if false, savePath must be a directory, and each node is saved into a
        %         separate file within that directory.
        %
        %     OUTPUT
        %     ------
        %
        %     outputPaths (cell): A list of the file paths created.

            arguments
                obj openminds.Collection
                savePath (1,1) string = ""
                options.MetadataStore openminds.interface.MetadataStore = openminds.internal.FileMetadataStore.empty
                % options.SaveFormat = "jsonld" Implement if more formats are supported
            end

            % Update links before saving
            obj.updateLinks()
            instances = obj.getAll();

            if savePath ~= ""
                tempStore = openminds.internal.store.createTemporaryStore(savePath);
                outputPaths = tempStore.save(instances);

            elseif ~isempty(options.MetadataStore)
                outputPaths = options.MetadataStore.save(instances);

            elseif ~isempty(obj.MetadataStore)
                % Use configured store
                outputPaths = obj.MetadataStore.save(instances);

            else
                error('openminds:Collection:NoSavePath', ...
                    'Either provide savePath or configure a MetadataStore');
            end

            if ~nargout
                clear outputPaths
            end
        end

        function load(obj, loadPath, options)
        %load - Load instances from files on disk or from MetadataStores into the collection
        %
        %   collection.load() loads from the configured MetadataStore
        %   collection.load(filePath) loads metadata from a JSON-LD file
        %   collection.load(folderPath) loads metadata from a folder
        %
        %     INPUT
        %     -----
        %
        %     loadPath (str, optional):
        %         Path to file or directory from which metadata will be read.
        %         If not provided, uses the configured MetadataStore.

            arguments
                obj openminds.Collection
                loadPath (1,1) string = ""
                options.MetadataStore openminds.interface.MetadataStore = openminds.internal.FileMetadataStore.empty
            end

            % Use MetadataStore if no explicit path provided
            if loadPath == ""
                if isempty(obj.MetadataStore) && isempty(options.MetadataStore)
                    error('openminds:Collection:NoLoadPath', ...
                        'Either provide loadPath or configure a MetadataStore');
                end
                if ~isempty(options.MetadataStore)
                    instances = options.MetadataStore.load();
                elseif ~isempty(obj.MetadataStore)
                    instances = obj.MetadataStore.load();
                end
            else
                % Create appropriate temporary store based on path type
                if isfolder(loadPath)
                    tempStore = openminds.internal.FolderMetadataStore(loadPath);
                    instances = tempStore.load();
                elseif isfile(loadPath)
                    tempStore = openminds.internal.FileMetadataStore(loadPath);
                    instances = tempStore.load();
                else
                    error('openminds:Collection:PathNotFound', 'Path not found: %s', loadPath);
                end
            end

            for i = 1:numel(instances)
                if openminds.utility.isInstance(instances{i})
                    obj.addNode(instances{i});
                else
                    warning('openminds:Collection:SkippedNonInstance', ...
                        ['Skipped item %d of %d loaded items because it is a %s, ', ...
                        'not an openMINDS instance.'], i, numel(instances), class(instances{i}))
                end
            end
        end
    end

    methods (Static) % Methods in separate files
        function collection = fromStore(metadataStore, options)
        %fromStore Create a Collection and load instances from a MetadataStore
        %
        %   collection = openminds.Collection.fromStore(store) creates a
        %   collection and loads all instances from the specified metadata store.
        %
        %   collection = openminds.Collection.fromStore(store, options)
        %   also specifies optional name-value pairs.
        %
        %   PARAMETERS:
        %   -----------
        %   metadataStore : openminds.interface.MetadataStore
        %       The metadata store to load instances from
        %   options : name-value pairs (optional)
        %       - Name : A name for the collection
        %       - Description : A description of the collection
        %
        %   RETURNS:
        %   --------
        %   collection : openminds.Collection
        %       A new collection loaded with instances from the store

            arguments
                metadataStore (1,1) openminds.interface.MetadataStore
                options.Name (1,1) string = ""
                options.Description (1,1) string = ""
            end

            % Create collection with the metadata store
            collection = openminds.Collection('MetadataStore', metadataStore, ...
                'Name', options.Name, 'Description', options.Description);
        end
    end

    methods (Access = protected)
        % Add an instance to the Node container.
        function wasAdded = addNode(obj, instance, options)
            arguments
                obj (1,1) openminds.Collection
                instance (1,1) openminds.Node
                options.AddSubNodesOnly = false
                options.AbortIfNodeExists = true;
            end

            wasAdded = false;

            if isempty(instance.id) || isequal(instance.id, "")
                instance.id = obj.getBlankNodeIdentifier();
            end

            % Checked before the library lookup below, so that a
            % reference to a controlled instance that is already a node
            % is not looked up again on every save.
            if obj.NumNodes > 0 && isKey(obj.Nodes, instance.id) && options.AbortIfNodeExists
                return
            end

            if ~openminds.interface.LinkResolver.isTypeKnown(instance)
                % A reference whose type is not known has nothing but its
                % identifier, whatever that identifier looks like. It
                % cannot be a node, and must not be admitted as one through
                % the controlled-instance path below.
                return
            end

            isControlledInstance = ...
                startsWith(instance.id, "https://openminds.ebrains.eu/instances/") ...
                || startsWith(instance.id, "https://openminds.om-i.org/instances/");

            if isControlledInstance
                % An identifier in an openMINDS instances namespace names a
                % controlled instance. Whether it is a node of the
                % collection is a preference.
                if ~openminds.getpref('AddControlledInstanceToCollection')
                    return
                end

                if instance.isReference()
                    % The node for a reference is the instance from the
                    % library, so that it has the properties of the
                    % controlled instance and not only its identifier.
                    instance = obj.takeFromLibrary(instance);
                    if isempty(instance)
                        return
                    end
                end
            elseif instance.isReference()
                % Any other reference, which is of a known type, stands
                % for a node that is not here. It is not a node itself: it
                % stays a reference wherever it is linked, and has nothing
                % that could be saved or listed. Adding it would turn it
                % into a node the next time the collection is saved and
                % loaded.
                return
            end

            % A link back to a node that is still being added is a cycle.
            % That node is not in Nodes yet, so it is recognised here.
            if obj.isBeingAdded(instance)
                return
            end
            obj.NodesBeingAdded{end+1} = instance;
            addingCleanup = onCleanup(@() obj.finishAdding(instance));

            % Subnodes are added before the node. A library instance is
            % added without them: its links name other library instances,
            % which a reader can get from the library by their IRIs.
            % Adding them would make one link to an atlas version add
            % every parcellation entity version it links to. The test is
            % on the instance, not on how it was added, because save adds
            % the nodes again, to a new collection.
            isLibraryInstance = isControlledInstance ...
                && isa(instance, "openminds.internal.mixin.HasControlledInstance");
            if ~isLibraryInstance
                obj.addSubNodes(instance)
            end

            if ~options.AddSubNodesOnly
                obj.Nodes(instance.id) = {instance};
                wasAdded = true;

                % Add to TypeMap: Todo: Separate method
                instanceType = class(instance);
                if obj.NumTypes > 0 && isKey(obj.TypeMap, instanceType)
                    if isMATLABReleaseOlderThan("R2023b")
                        existingInstances = obj.TypeMap(instanceType);
                        obj.TypeMap(instanceType) = {[existingInstances{:}, string(instance.id)]};
                    else
                        obj.TypeMap(instanceType) = {[obj.TypeMap{instanceType}, string(instance.id)]};
                    end
                else
                    obj.TypeMap(instanceType) = {string(instance.id)};
                end
            end

            if ~nargout
                clear wasAdded
            end
        end

        % Add sub node instances (linked types) to the Node container.
        function addSubNodes(obj, instance)
            % Add links.
            linkedInstances = instance.getLinkedInstances();
            for i = 1:numel(linkedInstances)
                if openminds.utility.isInstance(linkedInstances{i})
                    obj.addNode(linkedInstances{i});
                end
            end

            % Add embeddings.
            embeddedInstances = instance.getEmbeddedInstances();
            for i = 1:numel(embeddedInstances)
                obj.addNode(embeddedInstances{i}, 'AddSubNodesOnly', true);
            end
        end

        function tf = isBeingAdded(obj, instance)
        % Whether this node object is one of the nodes being added.
            tf = any(obj.matchNodesBeingAdded(instance));
        end

        function finishAdding(obj, instance)
        % Forget a node once its linked nodes have been added.
            obj.NodesBeingAdded(obj.matchNodesBeingAdded(instance)) = [];
        end

        function isMatch = matchNodesBeingAdded(obj, instance)
        % Mark the entries of NodesBeingAdded that are this node object. The
        % == of handle objects compares identity, not property values.
            isMatch = cellfun(@(node) node == instance, obj.NodesBeingAdded);
        end

        function identifier = getBlankNodeIdentifier(obj)
        % getBlankNodeIdentifier - A blank node identifier no node of the collection has
        %
        %   Each call on a collection object gives a new identifier, also
        %   while the nodes that earlier identifiers were given to are not
        %   yet in Nodes. An identifier of a node in Nodes, such as one
        %   read from a file, or of a node that is being added, is passed
        %   over. A collection loaded from a file starts counting again,
        %   so it can give out the identifier of a node that was removed
        %   before the file was saved.
            identifier = "";
            while identifier == "" || obj.isIdentifierTaken(identifier)
                obj.NumBlankNodeIdentifiers = obj.NumBlankNodeIdentifiers + 1;
                identifier = sprintf("_:%06d", obj.NumBlankNodeIdentifiers);
            end
        end

        function isTaken = isIdentifierTaken(obj, identifier)
        % isIdentifierTaken - Whether a node in Nodes or a node being added has the identifier
            isTaken = (obj.NumNodes > 0 && isKey(obj.Nodes, identifier)) ...
                || any(cellfun(@(node) isequal(node.id, identifier), obj.NodesBeingAdded));
        end
    end

    methods (Access = private)
        function libraryInstance = takeFromLibrary(obj, reference)
        % takeFromLibrary - The library instance to add as the node for a reference
        %
        %   Returns [] when the reference stays a link. The linking
        %   instance keeps the reference, and its link is written with the
        %   reference's identifier, so the library instance can be the
        %   node only when the library has it under that identifier and as
        %   an instance of the reference's class.
        %
        %   addNode runs for every instance that links to a reference, and
        %   again for every node each time the links are updated, as save
        %   does. The outcome is kept in LibraryLookups, so each reference
        %   is looked up, and warned about, once per collection.

            lookupKey = sprintf('%s %s', class(reference), reference.id);
            if isKey(obj.LibraryLookups, lookupKey)
                libraryInstance = obj.LibraryLookups(lookupKey);
                return
            end

            identifier = char(reference.id);
            libraryInstance = getLibraryInstance(identifier);

            if isempty(libraryInstance)
                warning('openMINDS:Collection:ControlledInstanceNotFound', ...
                    ['The instance library has no instance with the identifier ', ...
                    '"%s", so the link is kept as a reference to a node that ', ...
                    'is not in the collection.'], identifier)
            elseif ~isa(libraryInstance, class(reference))
                % The IRI names an instance of another type, which the
                % linking property may not allow.
                warning('openMINDS:Collection:ControlledInstanceTypeMismatch', ...
                    ['The instance library has "%s" as an instance of %s, ', ...
                    'not of %s, so the link is kept as a reference to a node ', ...
                    'that is not in the collection.'], ...
                    identifier, class(libraryInstance), class(reference))
                libraryInstance = [];
            elseif ~strcmp(libraryInstance.id, identifier)
                % The library has the instance under another identifier,
                % as for an IRI in the openminds.ebrains.eu namespace or a
                % name in another case. A node under that identifier is
                % not the node the link names.
                warning('openMINDS:Collection:ControlledInstanceIdentifierMismatch', ...
                    ['The instance library has the controlled instance "%s" ', ...
                    'under the identifier "%s", so the link is kept as a ', ...
                    'reference to a node that is not in the collection. ', ...
                    'Link to "%s" to add the instance from the library.'], ...
                    identifier, libraryInstance.id, libraryInstance.id)
                libraryInstance = [];
            end

            obj.LibraryLookups(lookupKey) = libraryInstance;
        end

        function initializeFromInstances(obj, instance)
        % Initialize collection from a set of metadata instances
            if ~isempty(instance) && ~isempty(instance{1})
                isFilePath = @(x) (ischar(x) || isstring(x)) && isfile(x);
                isFolderPath = @(x) (ischar(x) || isstring(x)) && isfolder(x);
                isMetadata = @(x) openminds.utility.isInstance(x);

                % Initialize from file(s)
                if all( cellfun(isFilePath, instance) )
                    % load accepts a single path, so each is loaded in turn
                    for i = 1:numel(instance)
                        obj.load(instance{i})
                    end

                % Initialize from folder
                elseif all( cellfun(isFolderPath, instance) )
                    for i = 1:numel(instance)
                        obj.load(instance{i})
                    end

                % Initialize from instance(s)
                elseif all( cellfun(isMetadata, instance) )
                    obj.add(instance{:});

                else
                    ME = MException(...
                        'OPENMINDS_MATLAB:Collection:InvalidInstanceSpecification', ...
                        ['Invalid instance specification. Each provided instance must be ', ...
                        'either a valid file path or an object of an openMINDS ', ...
                        'metadata type class.']);

                    throwAsCaller(ME)
                end
            end
        end

        function instanceKeys = getInstanceKeysForType(obj, instanceType)
        % getInstanceKeysForType Get all ids for instances of a given type

            if obj.NumTypes > 0
                typeKeys = obj.TypeMap.keys;

                isMatch = strcmp(typeKeys, instanceType.ClassName);
                if any(isMatch)
                    if isa(obj.TypeMap, 'dictionary')
                        if isMATLABReleaseOlderThan("R2023b")
                            instanceKeys = obj.TypeMap(typeKeys(isMatch));
                            instanceKeys = instanceKeys{1};
                        else
                            instanceKeys = obj.TypeMap{typeKeys(isMatch)};
                        end
                    elseif isa(obj.TypeMap, 'containers.Map')
                        instanceKeys = obj.TypeMap(typeKeys{isMatch});
                        instanceKeys = instanceKeys{1};
                    end
                else
                    instanceKeys = {};
                    return
                end

                existingKeys = obj.Nodes.keys();

                % Sanity check, make sure all keys exist in Nodes dictionary
                assert( all( ismember( instanceKeys, existingKeys ) ), ...
                    'TypeMap has too many keys' )
            else
                instanceKeys = string.empty;
            end
        end

        function refreshTypeKeys(obj, instanceType)
        % Utility method during development. This should ultimately not be needed.

            allIds = obj.TypeMap(instanceType.ClassName);
            existingKeys = obj.Nodes.keys();

            allIds = intersect( existingKeys, allIds{1} );
            obj.TypeMap(instanceType.ClassName) = {allIds};
        end
    end
end

function instance = getLibraryInstance(identifier)
%getLibraryInstance - The instance with an identifier, taken from the instance library
%   Returns [] when the library has no instance for the identifier: its
%   type segment resolves to no openMINDS type, the type has no library
%   instances, or the library has no instance of the type with that name.
%   Any other error is rethrown.
%
%   Constructing a controlled term whose name the library does not have
%   gives a term with a blank-node identifier and the warning
%   openMINDS:ControlledTerm:UnknownInstanceName, because a user may
%   define a term of their own. The warning is turned off for the lookup,
%   and the blank-node identifier marks the instance as not found.

    notFoundIdentifiers = [ ...
        "openMINDS:ParseInstanceIRI:UnresolvedType", ...
        "openMINDS:HasControlledInstance:UnknownInstanceName"];

    instance = [];

    warningState = warning("off", "openMINDS:ControlledTerm:UnknownInstanceName");
    restoreWarning = onCleanup(@() warning(warningState));

    try
        [instanceType, ~] = openminds.utility.parseInstanceIRI(identifier);
        % instanceFromIRI calls fromName on the type's class, which only
        % a type with library instances has.
        if isempty(openminds.internal.listControlledInstances(instanceType))
            return
        end
        libraryInstance = openminds.instanceFromIRI(identifier);
    catch ME
        if ~ismember(ME.identifier, notFoundIdentifiers)
            rethrow(ME)
        end
        return
    end

    if ~startsWith(libraryInstance.id, "_:")
        instance = libraryInstance;
    end
end

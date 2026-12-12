classdef StructAdapter < handle & matlab.mixin.SetGet
%StructAdapter Facility for converting objects to struct
%
%   Inherit from this class to provide your class with methods for
%   converting an object to and from a struct. The options properties of
%   this class can be used to determine what properties to include based on
%   the property attributes.
%
%   Add names of object superclasses in the ExcludeSuperclass property to
%   exclude properties from certain superclasses.

% Todo:
%   - Add filter, i.e propertyIgnoreFilter
%   - Add option to include specific properties

    properties (Hidden) % Options
        IncludeHidden (1,1) logical = false
        IncludeTransient (1,1) logical = false
        IncludeDependent (1,1) logical = false
        IncludePrivate (1,1) logical = false
        ExcludeSuperclass (1,:) cell = {} % Cell array with names of superclasses to exclude (Todo)
    end

    properties (SetAccess = protected, Hidden)
        % EmptyTextPropertyNames - Text properties that fromStruct was given as empty text
        %
        %   A text property that was never set holds empty text, and the
        %   serializer leaves such a property out. The schemas allow empty
        %   text as a value, so a property that a decoded document gives
        %   as "", which decodes to an empty character vector, is listed
        %   here, and the serializer writes it while it holds empty text.
        %   Only a struct that carries a type (an at_type or x_type field)
        %   counts as a decoded document: a decoded node or embedded value
        %   always carries one, and a struct or table built in MATLAB does
        %   not. A listed property is written while it holds "", also
        %   after it was assigned another value and then "" again. A copy
        %   made with toTable and fromTable does not carry the list.
        EmptyTextPropertyNames (1,:) string = string.empty(1, 0)
    end
    
    properties (Access = private)
        % Cache names of properties that should be included in struct
        PropertyNames_ cell
    end

    properties (Hidden, Dependent)
        PropertyNames
    end

    properties (Constant, Access = private)
        PROPERTY_NAMES_SELF = openminds.internal.mixin.StructAdapter.getOwnPropertyNames()
    end
    
    % Public methods for converting object array to/from struct or table
    methods

        function S = toStruct(obj, recursive)

            if nargin < 2
                recursive = false;
            end
            
            % Todo: Does the following support arrays?

            % Get all values for properties that should be retrieved
            values = get(obj, obj(1).PropertyNames);
            
            % Assign names and values to a struct.
            S = cell2struct(values, obj(1).PropertyNames, 2);

            % Check if any of the properties values are themselved objects
            % of the structAdapter class and convertible to structs
            for iProp = 1:numel(obj(1).PropertyNames)
                thisProp = obj(1).PropertyNames{iProp};
                for jInstance = 1:numel(S) % Account for arrays?
                    if isa( S(jInstance).(thisProp), 'openminds.internal.mixin.StructAdapter' ) && recursive
                        if numel( S(jInstance).(thisProp)) == 0
                            S(jInstance).(thisProp) = struct.empty;
                        else
                            S(jInstance).(thisProp) = S(jInstance).(thisProp).toStruct();
                        end
                    end
                end
            end
        end

        function obj = fromStruct(obj, S)
        %Create instance/list of instances from a struct array

            arguments
                obj (1,:) openminds.internal.mixin.StructAdapter
                S (1,:) {mustBeSameLengthAs(S, obj)}
            end

            numInstances = numel(S);
            allowedPropertyNames = [obj(1).PropertyNames];

            % A decoded node or embedded value carries its type. Empty text
            % in a struct without one was not given by a document.
            isDecodedDocument = isfield(S, 'at_type') || isfield(S, 'x_type');
            knownFieldNames = [string(allowedPropertyNames), ...
                openminds.internal.utility.jsonLdKeywordFields()];

            for i = 1:numInstances
                C = struct2cell(S(i));
                fieldNames = reshape(string(fieldnames(S(i))), 1, []);

                % A property whose schema name is not a valid MATLAB
                % identifier arrives under the spelling jsondecode gives
                % that name, not under the property name. Only a field
                % that names no property or keyword can be such a
                % spelling, and describing the type costs a registry
                % lookup per instance, so the type is described only then.
                if ~all(ismember(fieldNames, knownFieldNames))
                    metaType = openminds.introspection.fromClassName(class(obj));
                    fieldNames = metaType.getPropertyNamesFromFieldNames(fieldNames);
                end

                [fieldNames, iA] = intersect(cellstr(fieldNames), allowedPropertyNames, 'stable');

                propertyValues = C(iA);

                % The schemas allow empty text where they allow text, but
                % a text property that was never set holds empty text as
                % well, so setting it would not tell the two apart. The
                % instance records instead which properties the decoded
                % document gives as "", so they are written back.
                if isDecodedDocument
                    isGivenAsEmptyText = false(1, numel(fieldNames));
                    for iProp = 1:numel(fieldNames)
                        isGivenAsEmptyText(iProp) = openminds.internal.utility.isEmptyText(propertyValues{iProp}) ...
                            && isstring(obj(i).(fieldNames{iProp}));
                    end
                    if any(isGivenAsEmptyText)
                        obj(i).EmptyTextPropertyNames = union(obj(i).EmptyTextPropertyNames, ...
                            reshape(string(fieldNames(isGivenAsEmptyText)), 1, []), "stable");
                    end
                end

                % If empty values are not of correct type, setting them
                % will cause error. Therefore we skip setting empty values
                keep = cellfun(@(c) ~isempty(c), propertyValues);
                propertyNames = fieldNames(keep);
                propertyValues = propertyValues(keep);

                % Date and date-time text is read as ISO 8601. Left to
                % itself, datetime does not read a UTC offset, so a
                % date-time written by the reference implementation would
                % make the whole node unreadable.
                for iProp = 1:numel(propertyNames)
                    value = propertyValues{iProp};
                    if isdatetime(obj(i).(propertyNames{iProp})) ...
                            && (ischar(value) || iscellstr(value) || isstring(value))
                        propertyValues{iProp} = ...
                            openminds.internal.utility.parseIsoDateTime(string(value));
                    end
                end

                % A list of objects whose elements do not share the same
                % fields, embedded or linked, decodes to a cell of structs,
                % which a property declared with a single openMINDS type
                % does not accept. Each element is built into an instance
                % of that type.
                isStructCell = cellfun(@(c) iscell(c) && all(cellfun(@isstruct, c)), propertyValues);
                % find returns a column here; for iterates over columns, so make it a row.
                for iProp = reshape(find(isStructCell), 1, [])
                    instances = obj(i).instancesFromStructs(propertyNames{iProp}, propertyValues{iProp});
                    if ~isempty(instances)
                        propertyValues{iProp} = instances;
                    end
                end

                set(obj(i), propertyNames', propertyValues');
                
                identifier = []; % Todo: Should be handled by serializer
                if isfield(S, 'at_id') % Not present for embedded values
                    identifier = S(i).at_id;
                elseif isfield(S, 'x_id') % Not present for embedded values
                    identifier = S(i).x_id;
                end

                if ~isempty(identifier)
                    obj(i).assignInstanceId( identifier );
                end
            end

            if ~nargout
                clear obj
            end
        end
    
        function T = toTable(obj)
            S = obj.toStruct();
            T = struct2table(S, 'AsArray', true);
        end

        function fromTable(obj, T)
            S = table2struct(T);
            obj.fromStruct(S)
        end
    end
    
    methods (Access = protected)
        function instances = instancesFromStructs(obj, propertyName, structs)
        % instancesFromStructs - Build a cell of structs into instances of a property's class
        %
        %   Returns an array of instances of the class the property is
        %   declared with, or empty when the property has no declared
        %   class or the class is not an openMINDS type. A property that
        %   accepts several types is declared with a mixed-type class and
        %   is left to its own conversion.

            arguments
                obj (1,1) openminds.internal.mixin.StructAdapter
                propertyName (1,1) string
                structs (1,:) cell
            end

            instances = [];
            metaProperty = findprop(obj, propertyName);
            if isempty(metaProperty) || isempty(metaProperty.Validation) ...
                    || isempty(metaProperty.Validation.Class)
                return
            end

            className = metaProperty.Validation.Class.Name;
            if ~ismember("openminds.Node", superclasses(className))
                return
            end

            built = cellfun(@(s) feval(className, s), structs, UniformOutput=false);
            instances = [built{:}];
        end
    end

    % Set/get methods
    methods
        
        function set.IncludeHidden(obj, newValue)
            obj.IncludeHidden = newValue;
            obj.updatePropertyNames()
        end
                
        function set.IncludeTransient(obj, newValue)
            obj.IncludeTransient = newValue;
            obj.updatePropertyNames()
        end

        function set.IncludeDependent(obj, newValue)
            obj.IncludeDependent = newValue;
            obj.updatePropertyNames()
        end

        function set.IncludePrivate(obj, newValue)
            obj.IncludePrivate = newValue;
            obj.updatePropertyNames()
        end
        
        function propertyNames = get.PropertyNames(obj)
            if isempty(obj.PropertyNames_)
                propertyNames = initializePropertyNames(obj);
            else
                propertyNames = obj.PropertyNames_;
            end
        end
    end
    
    % Methods for updating list of property names
    methods (Access = private)
        
        function propertyNames = initializePropertyNames(obj)
        %initializePropertyNames Build the cached list of property names
            obj.PropertyNames_ = cell({''}); % Set to non-empty
            obj.updatePropertyNames()
            
            if nargout
                propertyNames = obj.PropertyNames_;
            end
        end

        function updatePropertyNames(obj)
        %updatePropertyNames Update the list of cached property names
            if isempty(obj.PropertyNames_); return; end
            
            mc = metaclass(obj);
            classPropertyList = mc.PropertyList;

            % Get all property names
            propertyNames = {classPropertyList.Name};

            % Exclude all properties that are members of the StructAdapter
            % class.
            [propertyNames, keep] = setdiff(propertyNames, obj.PROPERTY_NAMES_SELF);
            classPropertyList = classPropertyList(keep);

            isHidden = [ classPropertyList.Hidden ];
            isTransient = [ classPropertyList.Transient ];
            isDependent = [ classPropertyList.Dependent ];

            isPrivateGet = ~contains({classPropertyList.GetAccess}, 'public');
            isPrivateSet = ~contains({classPropertyList.SetAccess}, 'public');
            
            % Todo: Refine this
            isPrivate = isPrivateGet | isPrivateSet;

            keep = true(1, numel(propertyNames));

            if ~obj.IncludeHidden
                keep(isHidden) = false;
            end

            if ~obj.IncludeTransient
                keep(isTransient) = false;
            end

            if ~obj.IncludeDependent
                keep(isDependent) = false;
            end

            if ~obj.IncludePrivate
                keep(isPrivate) = false;
            end

            obj.PropertyNames_ = propertyNames(keep);
        end
    end
    
    methods (Static, Access = private)
        function propertyNames = getOwnPropertyNames()
        %getOwnPropertyNames Get list of property names for this superclass
            mc = meta.class.fromName('openminds.internal.mixin.StructAdapter');
            propertyNames = {mc.PropertyList.Name};
        end
    end
end

function mustBeSameLengthAs(S, obj)
%MUSTBESAMELENGTHAS Validate that S has same length as obj
%   Throws an error if the number of elements in S and obj differ.
    if ~isequal(numel(S), numel(obj))
        error("mustBeSameLengthAs:DimensionMismatch", ...
            "The length of struct array must be the same length as the object array.\n" + ...
            "Got %d and %d.", numel(S), numel(obj));
    end
end

classdef (Abstract) MixedTypeSet < openminds.internal.mixin.CustomInstanceDisplay & handle
% MixedTypeSet - Holds a value whose type is one of several allowed types
%
%   Properties:
%       Instance      - The instance held, of one of the allowed types
%       ALLOWED_TYPES - Constant. The types this property accepts
%       IS_SCALAR     - Constant. Whether the property holds a single value
%
%   Inherited, and no less part of this class:
%       string, char  - The held instance's display label
%       DisplayString - The same label, as a property
%
%   Use openminds.utility.isMixedInstance to test whether a value is one of
%   these. The concrete subclasses are generated per property and are an
%   implementation detail; do not name them.
%
%   See also openminds.utility.isMixedInstance, openminds.introspection.MetaType

% Many properties of openMINDS metadata schemas/types can hold linked or
% embedded metadata instances of different types. This class acts as a
% container that can hold a set of instances that can be mixed with instances
% of other types. This provides a way to add instances of different types
% as property values to a property of an openMINDS metadata type even
% though MATLAB does not natively support mixing different class objects in a
% list.
%
% For each openMIDNS property that allows a set of different linked or embedded
% types, the openMINDS_MATLAB build pipeline will generate a subclass of
% the MixedTypeSet and place in the "mixedtypes/" folder

% Developer notes:
%
% The behavior is similar to the matlab.mixin.Heterogeneous, but with some
% key differences. If using matlab.mixin.Heterogeneous, it would need to be
% added as a mixin the the base class of metadata types, i.e
% openminds.Node and as a result any typed instance could be
% mixed with any other typed instance. However, the MixedTypeSet only
% allows mixing a specified subset of instances in a specific context. For
% example, the openminds.internal.mixedtype.datasetversion.Author allows
% instances of types Consortium, Organization and Person to be mixed, and
% the DatasetVersion type specifies that the author property is restricted
% to the "*.Author" mixed type. Therefore mixing instances of these types
% are supported only in a DatasetVersion/author context.
%
% Using the matlab.mixin.Heterogeneous as a mixin on the base class and
% mustBeA for property validation on generated type classes is an an
% alternative option. Need to consider whether it is a benefit to allow all
% metadata types to be represented in array form instead of cell array
% form. Originally in this project, using the Heterogeneous mixin was not
% an option because of the use of enumerations for controlled instances in
% the ControlledTerm subtypes, but this was later removed.
%
% This class is internal and should not be exposed to users.

% TODO:
%  - [ ] Implement subsref in order to get instances out.
%  - [ ] If all requested instances are the same, return an object array
%  - [ ] Consider if we need to define intersect, union etc.
%  - [ ] Any other builtins needed???

    properties (Abstract, Constant)
        % Allowed types for a specific MixedTypeSet instance
        ALLOWED_TYPES
        % Whether a specific MixedTypeSet subclass should be "scalar".
        IS_SCALAR
    end

    properties % Todo: SetAccess = immutable ?
        % The openMINDS instance for an element of a mixed type object array
        Instance {openminds.internal.validator.mustBeInstanceOrEmpty} = []
    end

    methods
        function obj = MixedTypeSet(sourceValue)
        % MixedTypeSet - Constructor for MixedTypeSet

        % Constructor supports many types of input to create instances from:
        %
        %   - char / string : IRI or name of a Controlled Term instance
        %   - openMINDS instance
        %   - mixed type instance
        %   - cell array of openMINDS instances
        %   - Mix of all the above
        %
        % This flexibility is necessary because of how MATLAB's property type
        % validation works. When a class is specified as a property type,
        % any value assigned to that property is automatically passed to
        % the class constructor for conversion. This way a user does not
        % have to explicitly create MixedType instances themselves, but
        % work with more concrete data types.

            if nargin == 0; return; end
           
            if isempty(sourceValue)
                obj(:) = []; % Create empty instance
                return
            end

            if ischar(sourceValue)
                sourceValue = string(sourceValue);
            end

            if ~iscell(sourceValue) % Normalize to cell array
                sourceValue = num2cell(sourceValue);
            end

            % Preallocate object array
            obj(1, numel(sourceValue)) = feval(class(obj));
            
            % Process each instance value
            for i = 1:numel(sourceValue)
                
                if isstring(sourceValue{i}) || ischar(sourceValue{i})
                    sourceValue{i} = obj(i).preprocessFromString(sourceValue{i});
                end

                if isstruct(sourceValue{i}) % Linked or embedded instance
                    obj(i).Instance = obj.initializeFromStructure(sourceValue{i});

                elseif isa(sourceValue{i}, class(obj)) % Already a mixed type instance
                    obj(i) = sourceValue{i};
                
                else % An openMINDS typed instance: validate type, then add
                    if isa(sourceValue{i}, "openminds.internal.MixedTypeReference")
                        obj(i).Instance = sourceValue{i};
                    else
                        mustBeOneOf(sourceValue{i}, obj(i).ALLOWED_TYPES)
                        obj(i).Instance = sourceValue{i};
                    end
                end
            end
        end

        function [lia, locb] = ismember(obj, B)
        %ismember Check if instance is member of group
        
            % Todo: Revisit this. Is it useful. Is it robust?

            % If checking membership for mixedtypes
            if isequal( class(obj), class(B) )
                if nargout > 1
                    [lia,locb] = ismember(obj, B);
                else
                    lia = ismember(obj, B);
                end
                        
            % If checking membership for instance in list of mixedtypes.
            else
                isOfClassB = arrayfun(@(o) isequal(class(o.Instance), class(B)), obj);
                tempA = arrayfun(@(i) feval(class(B)), 1:numel(obj), 'uni', 0 );
                tempA = [tempA{:}];
                tempA(isOfClassB) = [obj(isOfClassB).Instance];

                if nargout > 1
                    [lia,locb] = ismember(tempA, B);
                else
                    lia = ismember(tempA, B);
                end
            end
        end

        function cellArray = cellstr(obj)
            cellArray = cell(1, numel(obj));
            for i = 1:numel(cellArray)
                cellArray{i} = char(obj(i));
            end
        end

        function stringArray = string(obj)
            stringArray = repmat("", 1, numel(obj));
            for i = 1:numel(stringArray)
                stringArray(i) = string(char(obj(i)));
            end
        end

        function cellArrayOfStruct = toStruct(obj)
            cellArrayOfStruct = cell(1, numel(obj));
            for i = 1:numel(cellArrayOfStruct)
                cellArrayOfStruct{i} = obj(i).Instance.toStruct();
            end
        end
    
        function tf = isequal(obj, instance)
            if isempty(obj) && isempty(instance)
                if strcmp( class(obj), class(instance) )
                    tf = true;
                else
                    tf = false;
                end
            elseif isempty(obj) || isempty(instance)
                tf = false;
            else
                tf = builtin('isequal', obj, instance) || ...
                        builtin('isequal', obj.Instance, instance);
            end
        end
    
        function instance = resolve(obj, options)
            arguments
                obj (1,:) openminds.base.MixedTypeSet
                options.NumLinksToResolve = 0
            end
            for i = 1:numel(obj)
                if isa(obj(i).Instance, 'openminds.internal.MixedTypeReference')
                    obj(i).Instance = obj(i).Instance.resolve("NumLinksToResolve", options.NumLinksToResolve);
                else
                    obj(i).Instance.resolve("NumLinksToResolve", options.NumLinksToResolve)
                end
            end
            instance = {obj.Instance};
        end
    end

    methods (Access = private) % Internal utilities
        function tf = isHomogeneous(obj)
            classNames = strings(1, numel(obj));
            for i = 1:numel(obj)
                classNames(i) = class(obj(i).Instance);
            end
            uniqueClassNames = unique(classNames);
            tf = isscalar(uniqueClassNames);
        end

        function instances = getInstances(obj)
            if obj.isHomogeneous()
                instances = [obj.Instance];
            else
                instances = obj;
            end
        end
    end

    methods (Access = private) % Construction helpers
        function instance = preprocessFromString(obj, stringValue)
        % preprocessFromString - Try to initialize an openMINDS instance
        % from a controlled term name or IRI

        % Note: If only a controlled term name is given, this function stops at
        % the first match. If multiple controlled term types contain instances
        % with the same name, the result may be unintended.

            instance = [];

            if openminds.utility.isInstanceIRI(stringValue)
                [typeEnum, ~] = openminds.utility.parseInstanceIRI(stringValue);
                mustBeOneOf(typeEnum.ClassName, obj(1).ALLOWED_TYPES)
                instance = obj.initializeFromIdentifier(stringValue);
            else
                % Check if we can create a controlled instance from it
                for type = obj(1).ALLOWED_TYPES
                    % Todo: Learn from ControlledTerm constructor, trying
                    % more variations of stringValue
                    if contains(type, 'openminds.controlledterms')
                        allInstanceNames = eval(sprintf('%s.CONTROLLED_INSTANCES', type));
                        if contains(stringValue, " ")
                            stringValue = strrep(stringValue, ' ', '');
                        end
                        isMatch = strcmpi(stringValue, allInstanceNames);
    
                        if any( isMatch )
                            instance = feval(type, stringValue);
                            break
                        end
                    end
                end
            end

            % Could not create instance from string: return original string
            if isempty(instance)
                instance = stringValue;
            end
        end
    
        function instance = initializeFromStructure(obj, structure)
        % initializeFromStructure - Initialize an instance from a structure
            arguments
                obj
                structure (1,1) struct
            end

            if isInlineNode(structure) % Linked instance written in place
                instance = obj.initializeInlineNode(structure);

            elseif isfield(structure, 'at_id') || isfield(structure, 'x_id') % Linked instance
                % x_id is the field name a raw jsondecode gives
                identifier = openminds.internal.utility.getStructIdentifier(structure);
                instance = obj.initializeFromIdentifier(identifier, linkTypeName(structure));

            elseif isfield(structure, 'at_type') % Embedded instance
                instance = openminds.fromTypeName(structure.at_type);
                instance = instance.fromStruct(structure);
            else
                error('openminds:MixedTypeSet:UnsupportedStructure', ...
                    ['Cannot create an instance from a structure with the fields [%s]. ', ...
                    'A linked instance needs an "at_id" (or "x_id") field, and an embedded ', ...
                    'instance needs an "at_type" field naming one of: %s.'], ...
                    strjoin(fieldnames(structure), ', '), strjoin(obj(1).ALLOWED_TYPES, ', '))
            end
        end

        function instance = initializeInlineNode(obj, structure)
        % initializeInlineNode - Build a linked node written in place
        %
        %   The node is built by the constructor of its type, as a node in
        %   a linked property that allows one type is, so a controlled term
        %   gets the handling of its own constructor.

            className = obj.allowedClassName(linkTypeName(structure));
            instance = feval(className, structure);
        end

        function className = allowedClassName(obj, typeName)
        % allowedClassName - Class of a linked @type, if the property allows it

            className = openminds.enum.Types.fromAtType(typeName).ClassName;
            if ~any(strcmp(className, obj(1).ALLOWED_TYPES))
                error("OPENMINDS_MATLAB:PropertyValidators:MustBeTypeOf", ...
                    "A link with the @type %s was given where one of these types is allowed: %s", ...
                    className, strjoin(obj(1).ALLOWED_TYPES, ", "))
            end
        end

        function instance = initializeFromIdentifier(obj, identifier, typeName)
        % initializeFromIdentifier - Initialize a linked instance from an identifier alone
        %
        %   typeName is the @type written with the link, or "" when the
        %   link has none. A link to an instance outside the library with a
        %   @type of the active model is a reference of that type, after
        %   the type is checked against the types the property allows.
        %   Without such a @type it is a reference of unknown type.
        %
        %   A link that carries only an identifier names a node that is not
        %   here. When the identifier is a controlled instance IRI, the node
        %   is in the instance library, which every reader has, so it is
        %   taken from there, as a controlled term built from a bare
        %   identifier is. Any other link is held as a reference until it is
        %   resolved externally. So is a controlled instance the library
        %   turns out not to hold, as happens when an IRI and the library
        %   file it points to spell the name differently; the lookup can
        %   fail in several ways, and all of them mean the same thing here,
        %   so the cause is reported rather than matched.

            arguments
                obj
                identifier (1,1) string
                typeName (1,1) string = ""
            end

            if openminds.utility.isInstanceIRI(identifier)
                try
                    instance = openminds.instanceFromIRI(identifier);
                    mustBeOneOf(instance, obj(1).ALLOWED_TYPES)
                    return
                catch cause
                    warning('openMINDS:MixedTypeSet:ControlledInstanceNotFound', ...
                        ['The controlled instance "%s" could not be taken from ', ...
                        'the instance library, so the link is kept as a ', ...
                        'reference. %s'], identifier, cause.message)
                end
            end

            if typeName ~= "" && identifier ~= "" && isModelType(typeName)
                className = obj.allowedClassName(typeName);
                instance = feval(className, struct("at_id", identifier));
            else
                instance = openminds.internal.MixedTypeReference(identifier);
            end
        end
    end
    
    methods
        function tf = isReference(obj)
            tf = isa(obj.Instance, 'struct');
        end
    end

    methods (Access = protected) % Superclass implementations
        function str = getDisplayLabel(obj)
            if isa(obj.Instance, 'struct')
                str = '<unresolved link>';
            elseif openminds.utility.isInstance(obj.Instance)
                str = obj.Instance.getDisplayLabel();
            else
                error('Unsupported type for instance')
            end
        end
    end
    
    methods (Hidden, Access = protected) % Override CustomDisplay methods

        function str = getHeader(obj)
            % Todo: combine with superclass methods.
            import openminds.internal.utility.getTypeDocLink
            docLinkStr = getTypeDocLink(class(obj));
            
            % Todo: Consider indicating that the array has mixed types,
            % i.e is heterogeneous-like...
            % docLinkStr = sprintf('1x%d heterogeneous %s', numel(obj), docLinkStr);

            docLinkStr = sprintf('1x%d %s', numel(obj), docLinkStr);
            if isempty(obj)
                str = sprintf('  %s array\n', docLinkStr);
            else
                str = sprintf('  %s array with elements:\n', docLinkStr);
            end
        end

        function str = getFooter(~)
            str = '';
        end

        function displayEmptyObject(obj)
            str = obj.getHeader;
            if strcmp(str(end-1), ':')
                str(end-1) = [];
            end
            disp(str)
        end

        function displayScalarObject(obj)
            % This should not happen...
            disp(obj.Instance)
            warning('Displaying scalar mixed type object. This is a non-critical bug.')
        end

        function displayNonScalarObject(obj)
            if isstruct(obj(1).Instance)
                stringArray = strjoin( arrayfun(@(o) o.Instance.id, obj, 'UniformOutput', false), newline);
            else
                repArray = arrayfun(@(o) o.Instance.compactRepresentationForSingleLine, obj, 'UniformOutput', false);
                % stringArray = cellfun(@(r) r.Representation, repArray);
                % rep = fullDataRepresentation(obj, displayConfiguration, 'StringArray', stringArray, 'Annotation', annotation');
                stringArray = cellfun(@(r) "    "+ r.PaddedDisplayOutput, repArray);
                stringArray = strrep(stringArray, '[', '');
                stringArray = strrep(stringArray, ']', '');
            end

            str = obj.getHeader;
            disp(str)
            if iscell(stringArray) || isstring(stringArray)
                fprintf( '%s\n\n', strjoin(stringArray, '    \n') );
            else
                fprintf( '%s\n\n', stringArray)
            end
        end
    end

    % Utility methods for CustomCompactDisplayProvider methods
    methods (Access = protected)
        
        function stringArray = getStringArrayForSingleLine(obj, displayConfiguration, width)
            try
                repArray = arrayfun(@(o) o.Instance.compactRepresentationForSingleLine(displayConfiguration, width), obj, 'UniformOutput', false);
            catch
                repArray = arrayfun(@(o) o.compactRepresentationForSingleLine(displayConfiguration, width), obj, 'UniformOutput', false);
            end
            % stringArray = cellfun(@(r) r.Representation, repArray);
            % rep = fullDataRepresentation(obj, displayConfiguration, 'StringArray', stringArray, 'Annotation', annotation');

            stringArray = cellfun(@(r) r.PaddedDisplayOutput, repArray);
            stringArray = strrep(stringArray, '[', '');
            stringArray = strrep(stringArray, ']', '');
        end
    end

    methods (Access = protected) % Get annotations
        function annotation = getAnnotation(obj, width)
            if nargin < 2; width = inf; end
            
            if isempty(obj)
                annotation = obj.getAnnotationForEmptyObject(width);
            
            elseif isscalar(obj)
                if isa(obj.Instance, "openminds.internal.MixedTypeReference")
                    annotation = obj.getAnnotationForEmptyObject(width);
                else
                    annotation = obj.getAnnotationForScalarObject(width);
                end
            else
                annotation = obj.getAnnotationForNonScalarObject(width);
            end
        end
    
        function annotation = getAnnotationForEmptyObject(obj, width)
            import openminds.internal.utility.getTypeDocLink
            if eval( [class(obj), '.IS_SCALAR'] )
                prefix = 'One of';
            else
                prefix = 'Any of';
            end

            availableWidth = width - strlength(prefix) - 2; % 2 = ": "

            allAllowedClasses = eval(sprintf('%s.ALLOWED_TYPES', class(obj)));
            allowedClassesShort = openminds.internal.utility.getTypeName(allAllowedClasses);
            
            annotationWidth = arrayfun(@(x) strlength(x) + 2, allowedClassesShort); % +2 = ", "
            cumWidth = cumsum(annotationWidth);
            
            postFix = '';
            if any(cumWidth > availableWidth) % Truncate annotation
                availableWidth = availableWidth - 10;
                availableWidth = availableWidth - 4; % 4 = " ..." (postfix)
                idx = find(cumWidth > availableWidth, 1, 'first') - 1;
                allowedClasses = allAllowedClasses(1:idx);

                allAllowedClassesStr = strjoin(allAllowedClasses, ',');

                classNameSplit = strsplit(class(obj), '.');
                classShortName = classNameSplit{end};
                postFix = sprintf(...
                    [' <a href="matlab:openminds.internal.display.printTypeLinks(', ...
                    '''%s'', ''prefix'', ''%s'', ''Delimiter'', ''\\n  '')" ', ...
                    'style="font-weight:bold">...</a>'], ...
                    allAllowedClassesStr, ...
                    sprintf('Types for %s can be %s:', classShortName, lower(prefix)));
            else
                allowedClasses = allAllowedClasses;
            end

            annotation = arrayfun(@(s) getTypeDocLink(s), allowedClasses, 'UniformOutput', false);
            annotation = strjoin(annotation, ', ');

            annotation = sprintf('%s: %s%s', prefix, annotation, postFix);
        end
    
        function annotation = getAnnotationForScalarObject(obj, ~)
            import openminds.internal.utility.getTypeDocLink
            annotation = getTypeDocLink(class(obj.Instance));
        end

        function annotation = getAnnotationForNonScalarObject(~, ~)
            annotation = ''; return
            % Each element will be annotated. Todo: Consider, whether we
            % want to show the annotation for all allowed types in addition
            % % import openminds.internal.utility.getTypeDocLink
            % % classNames = arrayfun(@(x) class(x.Instance), obj, "UniformOutput", false);
            % % classNames = unique(classNames);
            % % annotation = arrayfun(@(s) getTypeDocLink(s), ...
            % %     string(classNames), 'UniformOutput', false);
        end
    end

    methods
        function propertyIRI = getPropertyIRI(obj)
        % getPropertyIRI - IRI of the openMINDS property this set of types belongs to

            import openminds.internal.utility.string.packageParts

            iriPrefix = openminds.constant.PropertyIRIPrefix();
            assert(isa(iriPrefix,'string'), 'Internal error: Expected string')

            [~, shortName] = packageParts(class(obj));
            shortName = openminds.internal.utility.string.camelCase(shortName);
            propertyIRI = iriPrefix + shortName;
        end
    end

    methods (Access = ?openminds.internal.mixin.CustomInstanceDisplay)
        function iri = getHeaderIRI(obj)
            iri = obj.getPropertyIRI();
        end
    end

end

function tf = isInlineNode(structure)
% True for a linked node written in place: an identifier, a @type and at
% least one property value. Such a node is built in full, as it is in a
% linked property that allows one type. A structure with an identifier
% and no values, or only null values, is a link.

    hasIdentifier = isfield(structure, 'at_id') || isfield(structure, 'x_id');
    hasType = isfield(structure, 'at_type') || isfield(structure, 'x_type');
    if ~(hasIdentifier && hasType)
        tf = false;
        return
    end

    valueFields = setdiff(string(fieldnames(structure))', ...
        openminds.internal.utility.jsonLdKeywordFields());
    hasValue = arrayfun(@(name) ~isEmptyValue(structure.(name)), valueFields);
    tf = any(hasValue);
end

function typeName = linkTypeName(structure)
% The @type of a decoded link or node, or "" when it names no one type.

    typeName = "";
    if isfield(structure, "at_type")
        value = structure.at_type;
    elseif isfield(structure, "x_type")
        value = structure.x_type;
    else
        return
    end

    % A list of one type, ["..."], decodes to a cell or a string array
    if iscell(value) && isscalar(value)
        value = value{1};
    end
    if (ischar(value) && isrow(value)) || (isstring(value) && isscalar(value))
        typeName = string(value);
    end
end

function tf = isModelType(typeName)
% True if a @type names a type of the active model.

    try
        openminds.enum.Types.fromAtType(typeName);
        tf = true;
    catch ME
        knownIdentifiers = ["OPENMINDS_MATLAB:Types:UnknownAtType", ...
            "OPENMINDS_MATLAB:Types:InvalidAtType"];
        if ~any(ME.identifier == knownIdentifiers)
            rethrow(ME)
        end
        tf = false;
    end
end

function tf = isEmptyValue(value)
% A decoded document gives "" as '', which is a value; null and an absent
% property are empty.

    if ischar(value)
        tf = false;
    elseif isstring(value)
        tf = all(ismissing(value));
    else
        tf = isempty(value);
    end
end

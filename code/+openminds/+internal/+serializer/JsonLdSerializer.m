classdef JsonLdSerializer < openminds.base.Serializer
%JsonLdSerializer Serializer for JSON-LD format
%
%   This class extends openminds.base.Serializer to provide JSON-LD specific
%   serialization for openMINDS instances.
%
%   USAGE:
%   ------
%   serializer = JsonLdSerializer();
%   result = serializer.serialize(instances);
%
%   FEATURES:
%   ---------
%   - Converts processed structs to JSON-LD strings
%   - Handles vocabulary IRI replacement
%   - Supports single and multiple instance serialization

    properties (Constant)
        DefaultFileExtension = ".jsonld"
    end

    properties (Access = private)
        % Schema name of each renamed property, keyed by the placeholder
        % field that holds it until the JSON text is produced.
        SchemaNameOfPlaceholder struct = struct()
    end

    methods
        function obj = JsonLdSerializer(config)

            arguments
                config.?openminds.internal.serializer.SerializationConfig
            end
            nvPairs = namedargs2cell(config);
            obj = obj@openminds.base.Serializer(nvPairs{:});
        end
    end

    methods (Access = protected)
        function allStructs = postProcessDocuments(obj, allStructs)
        % postProcessDocuments - Processes instances to apply vocabulary
        % mapping or semantic property naming based on the configuration settings.
        %
        % Syntax:
        %   allStructs = postProcessDocuments(obj, allStructs)
        %   This function modifies 'allStructs' by adding vocabulary mapping or
        %   applying semantic property names depending on the object's serialization
        %   configuration.
        %
        % Input Arguments:
        %   obj - An object containing serialization configuration and methods
        %   allStructs - A cell array of structures to be processed
        %
        % Output Arguments:
        %   allStructs - The processed cell array of structures after applying
        %   the necessary transformations
        
            arguments
                obj (1,1) openminds.internal.serializer.JsonLdSerializer
                allStructs (1,:) {mustBeCellOfStructs}
            end
        
            % Drop unwanted properties before any renaming, while the
            % field names are still plain property names.
            allStructs = obj.applyPropertyFilter(allStructs);

            % A property the schema names differently is written under
            % the schema name, carried as a placeholder until the text is
            % produced.
            obj.SchemaNameOfPlaceholder = struct();
            for i = 1:numel(allStructs)
                allStructs{i} = obj.applySchemaPropertyNames(allStructs{i});
            end

            % Normalize empty values to ensure they get encoded to null
            if obj.SerializationConfiguration.IncludeEmptyProperties
                for i = 1:numel(allStructs)
                    allStructs{i} = obj.normalizeEmptyProperties(allStructs{i});
                end
            end
            
            if obj.SerializationConfiguration.OutputMode == "multiple"
                % Add vocabulary mapping to @context if requested.
                if obj.SerializationConfiguration.PropertyNameSyntax == "compact"
                    % Add to each document
                    for i = 1:numel(allStructs)
                        allStructs{i} = obj.addVocabularyMapping(allStructs{i});
                    end
                end
            end
        
            % Apply semantic property naming (expanded json-ld form) if requested
            if obj.SerializationConfiguration.PropertyNameSyntax == "expanded"
                for i = 1:numel(allStructs)
                    allStructs{i} = obj.applySemanticPropertyNames(allStructs{i});
                end
            end
            
            allStructs = obj.sortKeys(allStructs, obj.SchemaNameOfPlaceholder);
        
            if obj.SerializationConfiguration.OutputMode == "single"
                allStructs = obj.createCollectionDocument(allStructs);
                % Need to return cell of structs
                allStructs = {allStructs};
            end
        end

        function result = formatOutput(obj, processedStruct)
        %formatOutput Convert processed struct to JSON-LD string
        %
        %   result = formatOutput(obj, processedStruct, config)
        %   converts the processed struct(s) to JSON-LD formatted string(s)
        %
        %   PARAMETERS:
        %   -----------
        %   processedStruct : cell array of structs with openMINDS fields
        %       (@type, @id, etc.) added
        %
        %   RETURNS:
        %   --------
        %   result : string or cell array of strings
        %       JSON-LD formatted string(s)
            
            arguments
                obj (1,1) openminds.internal.serializer.JsonLdSerializer
                processedStruct (1,:) {mustBeCellOfStructs}
            end
            
            result = cell(1, numel(processedStruct));
            for i = 1:numel(processedStruct)
                result{i} = obj.convertStructToJsonLd(processedStruct{i});
            end

            if iscell(result) && isscalar(result)
                result = result{1};
            end
        end
    end

    methods (Access = private)
        function allStructs = applyPropertyFilter(obj, allStructs)
        % applyPropertyFilter - Keep only the configured properties
        %
        %   The identifier and type keys are kept regardless, so a filtered
        %   document still identifies the node it describes.

            propertyFilter = obj.SerializationConfiguration.PropertyFilter;
            if isempty(propertyFilter)
                return
            end

            IDENTITY_FIELDS = ["at_id", "at_type"];
            keep = unique([propertyFilter, IDENTITY_FIELDS]);

            for i = 1:numel(allStructs)
                presentFields = string( fieldnames(allStructs{i}) );
                allStructs{i} = rmfield(allStructs{i}, setdiff(presentFields, keep));
            end
        end

        function S = addVocabularyMapping(obj, S)
        % addVocabularyMapping - Add vocabulary mapping to json-ld @context key
            arguments
                obj (1,1) openminds.internal.serializer.JsonLdSerializer
                S (1,1) struct
            end
        
            % Ensure @context exists and is a struct
            if ~isfield(S, 'at_context') || ~isstruct(S.('at_context'))
                S.('at_context') = struct();
            end
            
            % Set @vocab (preserve any other context entries)
            S.('at_context').('at_vocab') = obj.DefaultVocabularyIRI;
        end

        function jsonStr = convertStructToJsonLd(obj, structInstance)
        %convertStructToJsonLd Convert a single struct to JSON-LD string
        %
        %   jsonStr = convertStructToJsonLd(obj, structInstance)
        %   converts a single processed struct to a JSON-LD string
            
        % This function converts a structure to a json-ld document,
        % providing workaround for MATLAB limitation that fieldnames of
        % structures can only contain alphanumerics and underscores.

            arguments
                obj (1,1) openminds.internal.serializer.JsonLdSerializer
                structInstance (1,1) struct
            end
            
            config = obj.SerializationConfiguration;

            % Convert to JSON string
            jsonStr = openminds.internal.utility.json.encode(structInstance, ...
                'PrettyPrint', config.PrettyPrint);
        
            % Replace vocabulary URI placeholders if semantic naming was used
            if config.PropertyNameSyntax == "expanded"
                vocabIRI = obj.DefaultVocabularyIRI;
                
                % Pattern matches ONLY JSON object keys of form:
                %   "VOCAB_URI_<word>"   (optional spaces) :
                % Capturing <word> for reinsertion after the vocabulary IRI.
                % We restrict <word> to MATLAB identifier pattern [A-Za-z0-9_]+
                % because applySemanticPropertyNames only ever generates
                % that, and a schema name placeholder is one as well.
                propertyKeyPattern = '"VOCAB_URI_([A-Za-z0-9_]+)"\s*:';
                replacement = ['"' char(vocabIRI) '$1":'];
                jsonStr = regexprep(jsonStr, propertyKeyPattern, replacement);
            end

            % Write a renamed property under its schema name. After the
            % vocabulary IRI, so an expanded key ends with the schema name.
            % Only a key is rewritten: it is preceded by its opening quote
            % or the vocabulary IRI and followed by the closing quote and a
            % colon, a position a string value never takes.
            for placeholder = string(fieldnames(obj.SchemaNameOfPlaceholder))'
                keyPattern = sprintf('(?<=["/])%s(?="\\s*:)', placeholder);
                % In a replacement a dollar sign starts a token and a
                % backslash an escape.
                schemaName = replace(obj.SchemaNameOfPlaceholder.(placeholder), ...
                    ["\", "$"], ["\\", "\$"]);
                jsonStr = regexprep(jsonStr, keyPattern, char(schemaName));
            end
        end

        function S = applySchemaPropertyNames(obj, S)
        % applySchemaPropertyNames - Rename properties the schema names differently
        %
        %   A property whose schema name is not a valid MATLAB identifier
        %   is held under the name its type declares. The document must
        %   use the schema name, which cannot be a field name, so the
        %   field is renamed to a placeholder and the schema name is
        %   recorded for convertStructToJsonLd to write in its place.
        %   Embedded values are renamed for their own types.

            arguments
                obj (1,1) openminds.internal.serializer.JsonLdSerializer
                S (1,1) struct
            end

            metaType = obj.metaTypeOfDocument(S);
            if ~isempty(metaType)
                for propertyName = metaType.RenamedPropertyNames
                    if ~isfield(S, propertyName)
                        continue
                    end
                    placeholder = obj.placeholderForSchemaName( ...
                        metaType.getSchemaPropertyName(propertyName));
                    S.(placeholder) = S.(propertyName);
                    S = rmfield(S, propertyName);
                end
            end

            % An embedded value is a scalar struct; a list of them is a
            % cell, because their types may differ.
            for fieldName = string(fieldnames(S))'
                value = S.(fieldName);
                if isstruct(value) && isscalar(value)
                    S.(fieldName) = obj.applySchemaPropertyNames(value);
                elseif iscell(value)
                    for j = 1:numel(value)
                        if isstruct(value{j}) && isscalar(value{j})
                            value{j} = obj.applySchemaPropertyNames(value{j});
                        end
                    end
                    S.(fieldName) = value;
                end
            end
        end

        function placeholder = placeholderForSchemaName(obj, schemaName)
        % placeholderForSchemaName - The placeholder field that stands for a schema name
        %
        %   The placeholders are shared by every document of one serialize
        %   call, and two types may declare the same property name for
        %   different schema names. A placeholder is therefore numbered per
        %   schema name, not named after the property.

            arguments
                obj (1,1) openminds.internal.serializer.JsonLdSerializer
                schemaName (1,1) string
            end

            placeholders = string(fieldnames(obj.SchemaNameOfPlaceholder));
            recordedNames = string(struct2cell(obj.SchemaNameOfPlaceholder));
            isRecorded = recordedNames == schemaName;

            if any(isRecorded)
                placeholder = placeholders(isRecorded);
            else
                placeholder = "SCHEMA_NAME_" + (numel(placeholders) + 1);
                obj.SchemaNameOfPlaceholder.(placeholder) = schemaName;
            end
        end

        function metaType = metaTypeOfDocument(obj, S)
        % metaTypeOfDocument - Describe the type a document was built from
        %
        %   Returns empty when the document carries no type of the active
        %   model. A reference has no type, and a node that stands for an
        %   unknown type carries a marker rather than a type IRI.

            metaType = [];
            if ~isfield(S, 'at_type') || ~startsWith(S.at_type, obj.NamespaceIRI)
                return
            end

            typeEnum = openminds.enum.Types.fromAtType(S.at_type);
            metaType = openminds.introspection.fromClassName(typeEnum.ClassName);
        end

        function structInstance = applySemanticPropertyNames(obj, structInstance)
        %applySemanticPropertyNames - Apply semantic property naming
        %
        %   structInstance = applySemanticPropertyNames(obj, structInstance)
        %   replaces property names with semantic vocabulary URIs
        %
        %   This function recursively prepends the "VOCAB_URI_" placeholder
        %   to all property names (non -jsonld keywords) of a structure.
        %   After conversion to jsonld, these placeholders will be replaced
        %   with the actual vocabulary IRI.
            
            arguments
                obj (1,1) openminds.internal.serializer.JsonLdSerializer
                structInstance (1,1) struct
            end
            
            fieldNames = fieldnames(structInstance);
            
            for i = 1:numel(fieldNames)
                fieldName = fieldNames{i};
                
                % Skip special JSON-LD fields
                if startsWith(fieldName, 'at_')
                    continue
                end
                
                % Sanity check
                assert(~startsWith(fieldName, 'VOCAB_URI_'), ...
                    ['Internal error: Did not expect property name to ', ...
                    'start with "VOCAB_URI" placeholder'] )

                % Create semantic property name
                semanticName = sprintf('VOCAB_URI_%s', fieldName);
                
                % Rename the field
                structInstance.(semanticName) = structInstance.(fieldName);
                structInstance = rmfield(structInstance, fieldName);
                
                % Recursively apply to nested structs
                if isstruct(structInstance.(semanticName))
                    if isscalar(structInstance.(semanticName))
                        structInstance.(semanticName) = obj.applySemanticPropertyNames(structInstance.(semanticName));
                    else
                        % Handle struct arrays
                        for j = 1:numel(structInstance.(semanticName))
                            structInstance.(semanticName)(j) = obj.applySemanticPropertyNames(structInstance.(semanticName)(j));
                        end
                    end
                elseif iscell(structInstance.(semanticName))
                    % Handle cell arrays of structs
                    for j = 1:numel(structInstance.(semanticName))
                        if isstruct(structInstance.(semanticName){j})
                            structInstance.(semanticName){j} = obj.applySemanticPropertyNames(structInstance.(semanticName){j});
                        end
                    end
                end
            end
        end

        function document = createCollectionDocument(obj, documentList)
        % createCollectionDocument - Combine all documents into a
        % "collection document using the @graph keyword
            arguments
                obj (1,1) openminds.internal.serializer.JsonLdSerializer
                documentList (1,:) cell {mustBeCellOfStructs}
            end

            document = struct();

            if obj.SerializationConfiguration.PropertyNameSyntax == "compact"
                document = obj.addVocabularyMapping(document);
            end
            document.at_graph = obj.sortDocumentsByIdentifier(documentList);
        end
    
        function S = normalizeEmptyProperties(obj, S)
            propNames = fieldnames(S);
            propValues = struct2cell(S);

            for i = 1:numel(propValues)
                iPropertyValue = propValues{i};
                if obj.isEmptyPropertyValue(iPropertyValue)
                    iPropertyName = propNames{i};
                    % This will encode to null in jsonencode
                    S.(iPropertyName) = string(missing);
                end
            end
        end
    end

    methods (Static, Access = private)
        function documentList = sortDocumentsByIdentifier(documentList)
        % sortDocumentsByIdentifier - Order the nodes of a collection document
        %
        %   The nodes otherwise appear in whatever order the collection
        %   returns them, which depends on the container backing the
        %   collection and therefore on the MATLAB release: dictionary
        %   preserves insertion order, while containers.Map returns values
        %   sorted by key. A @graph is an unordered set, so an explicit
        %   order is imposed to make the document identical on every
        %   release.
        %
        %   This applies only to the collection document. Documents
        %   emitted separately are not reordered, because stores pair them
        %   with their instances by position.

            identifiers = strings(1, numel(documentList));
            for i = 1:numel(documentList)
                if isfield(documentList{i}, 'at_id')
                    identifiers(i) = documentList{i}.at_id;
                end
            end

            [~, sortOrder] = sort(identifiers);
            documentList = documentList(sortOrder);
        end

        function allStructs = sortKeys(allStructs, schemaNameOfPlaceholder)
        % sortKeys - Sorts the keys of the given structs based on a predefined order.
        %
        % Sort by placing json-ld keywords first, then property names in
        % alphabetical order
        %
        % Syntax:
        %   allStructs = sortKeys(allStructs, schemaNameOfPlaceholder)
        %
        % Input Arguments:
        %   allStructs              - An array of structures to be sorted by key order.
        %   schemaNameOfPlaceholder - Schema name of each renamed property,
        %                             keyed by its placeholder field name.
        %
        % Output Arguments:
        %   allStructs   - The input structures sorted with keys in a specific order.

            arguments
                allStructs (1,:) cell {mustBeCellOfStructs}
                schemaNameOfPlaceholder (1,1) struct
            end

            jsonLdKeywords = ["at_context", "at_id", "at_type", "at_graph"];
            for i = 1:numel(allStructs)
                allFieldNames = string( fieldnames(allStructs{i}) );
                allFieldNames = reshape(allFieldNames, 1, []); % Ensure row

                jsonLdKeywordFields = intersect(allFieldNames, jsonLdKeywords);
                propertyFields = setdiff(allFieldNames, jsonLdKeywords);

                % A renamed property is ordered by the schema name it will
                % be written under, not by its placeholder. In expanded
                % syntax the placeholder sits behind the vocabulary
                % placeholder that applySemanticPropertyNames prepends.
                sortNames = regexprep(propertyFields, '^VOCAB_URI_', '');
                for j = find(isfield(schemaNameOfPlaceholder, cellstr(sortNames)))
                    sortNames(j) = schemaNameOfPlaceholder.(sortNames(j));
                end
                [~, propertyOrder] = sort(sortNames);

                fieldOrder = [ ...
                    intersect(jsonLdKeywords, jsonLdKeywordFields, "stable"), ...
                    propertyFields(propertyOrder) ];

                fieldOrder = cellstr(fieldOrder);
                
                allStructs{i} = orderfields(allStructs{i}, fieldOrder);
            end
        end
    end
    
    methods (Static)
        function jsonStr = serializeToJsonLd(instances, options)
        %serializeToJsonLd Static convenience method for JSON-LD serialization
        %
        %   jsonStr = JsonLdSerializer.serializeToJsonLd(instances)
        %   serializes instances to JSON-LD using default configuration
        %
        %   jsonStr = JsonLdSerializer.serializeToJsonLd(instances, Name, Value, ...)
        %   serializes instances with custom configuration options
        %
        %   PARAMETERS:
        %   -----------
        %   instances : openminds.Node or cell array
        %       Instance(s) to serialize
        %
        %   Configuration options (Name-Value pairs):
        %   RecursionDepth : integer (default: 1)
        %   PrettyPrint : logical (default: true)
        %   UseSemanticPropertyName : logical (default: false)
        %   IncludeEmptyProperties : logical (default: false)
        %
        %   RETURNS:
        %   --------
        %   jsonStr : string or cell array of strings
        %       JSON-LD formatted string(s)
            
            arguments
                instances % openminds.Node or cell array
                options.RecursionDepth (1,1) {mustBeInteger, mustBeNonnegative} = 1
                options.PrettyPrint (1,1) logical = true
                options.PropertyNameSyntax (1,1) string {mustBeMember(options.PropertyNameSyntax, ["compact","expanded"])} = "compact"
                options.IncludeEmptyProperties (1,1) logical = false
                options.IncludeIdentifier (1,1) logical = true
            end
            
            % Create serializer and serialize
            serializer = openminds.internal.serializer.JsonLdSerializer(...
                'RecursionDepth', options.RecursionDepth, ...
                'PrettyPrint', options.PrettyPrint, ...
                'PropertyNameSyntax', options.PropertyNameSyntax, ...
                'IncludeEmptyProperties', options.IncludeEmptyProperties, ...
                'IncludeIdentifier', options.IncludeIdentifier);
            jsonStr = serializer.serialize(instances);
        end
    end
end

function mustBeCellOfStructs(cellArray)
    arguments
        cellArray (1,:) cell
    end

    if isempty(cellArray), return; end

    isCellOfStruct = cellfun(@isstruct, cellArray);
    assert(all(isCellOfStruct), ...
        "openMINDS_MATLAB:Validator:MustBeCellOfStruct", ...
        'Expected input to be a cell array of structures.')
end

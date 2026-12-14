classdef JsonLdDeserializer < openminds.base.Deserializer
% JsonLdDeserializer - Reads openMINDS instances from JSON-LD
%
%   The counterpart to JsonLdSerializer. Accepts either a single document
%   or several, and both a document holding one instance and a collection
%   document holding an @graph.
%
%   USAGE:
%   ------
%   deserializer = openminds.internal.serializer.JsonLdDeserializer();
%   instances = deserializer.deserialize(jsonText);
%
%   deserializer = openminds.internal.serializer.JsonLdDeserializer( ...
%       UnreadableNodePolicy="error");
%   reads strictly: a node that cannot be read raises
%   openMINDS:Deserializer:UnreadableNodes instead of being left out with
%   a warning. A node is then also unreadable when:
%     - its @id is not an absolute IRI or a blank node identifier
%     - its @type names no type of the active model
%     - it lacks a property its schema requires
%     - a property holds a value of a JSON type the schema does not
%       allow, such as a number for a string property
%     - a property links to a node of a type the property does not accept
%
%   See also openminds.internal.serializer.JsonLdSerializer

    properties (Constant)
        DefaultFileExtension = ".jsonld"
    end

    methods
        function obj = JsonLdDeserializer(options)
            arguments
                options.UnreadableNodePolicy (1,1) string ...
                    {mustBeMember(options.UnreadableNodePolicy, ["warning", "error"])} = "warning"
            end
            obj.UnreadableNodePolicy = options.UnreadableNodePolicy;
        end
    end

    methods (Access = protected)
        function rawStructs = parseToStructs(~, data)
        % parseToStructs - Decode one or more JSON-LD documents

            arguments
                ~
                data (1,:) string
            end

            rawStructs = {};

            for i = 1:numel(data)
                decoded = openminds.internal.serializer.jsonld2struct(data(i));

                if ~iscell(decoded)
                    decoded = num2cell(decoded);
                end

                rawStructs = [rawStructs, reshape(decoded, 1, [])]; %#ok<AGROW>
            end
        end

        function descriptions = findInvalidValues(~, node, className)
        % findInvalidValues - Property values whose JSON type the schema does not allow
        %
        %   See also openminds.internal.serializer.jsonld.findValueTypeMismatches
            descriptions = openminds.internal.serializer.jsonld.findValueTypeMismatches(node, className);
        end
    end
end

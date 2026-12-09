classdef DocumentJsonLdSerializer < openminds.internal.serializer.JsonLdSerializer
%DocumentJsonLdSerializer JSON-LD serializer that starts from documents
%
%   serializer = ommtest.helper.DocumentJsonLdSerializer(Name=Value)
%   accepts the options of openminds.internal.serializer.JsonLdSerializer.
%
%   jsonText = serializer.serializeDocuments(documents) runs the
%   post-processing and text output of JsonLdSerializer on documents given
%   as structs, skipping the step that builds them from instances. A test
%   can then serialize a document shape that no instance of the current
%   model produces, such as a type embedded where no schema embeds it.

    methods
        function obj = DocumentJsonLdSerializer(config)
            arguments
                config.?openminds.internal.serializer.SerializationConfig
            end
            nvPairs = namedargs2cell(config);
            obj = obj@openminds.internal.serializer.JsonLdSerializer(nvPairs{:});
        end

        function jsonText = serializeDocuments(obj, documents)
            arguments
                obj (1,1) ommtest.helper.DocumentJsonLdSerializer
                documents (1,:) cell
            end
            documents = obj.postProcessDocuments(documents);
            jsonText = obj.formatOutput(documents);
        end
    end
end

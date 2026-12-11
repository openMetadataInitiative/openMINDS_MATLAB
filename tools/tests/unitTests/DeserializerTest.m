classdef DeserializerTest < matlab.unittest.TestCase
% DeserializerTest - Unit tests for reading openMINDS instances from JSON-LD
%
%   See also openminds.internal.serializer.JsonLdDeserializer

    properties (Constant, Access = private)
        TypeIRI = "https://openminds.om-i.org/types/"
    end

    methods (Test)
        function testCollectionDocumentIsRead(testCase)
            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:person-1", "Ada"));

            instances = testCase.deserialize(document);

            testCase.assertNumElements(instances, 1)
            testCase.verifyEqual(instances{1}.givenName, "Ada")
        end

        function testLinksBetweenNodesAreWired(testCase)
        % Nodes are built one at a time, so a linked property first holds
        % a stub. Deserialization must swap the stub for the instance.

            document = DeserializerTest.collectionDocument( ...
                sprintf(['{"@id": "_:contact-1", "@type": "%sContactInformation", ', ...
                    '"email": "ada@example.org"}'], DeserializerTest.TypeIRI), ...
                sprintf(['{"@id": "_:person-1", "@type": "%sPerson", ', ...
                    '"givenName": "Ada", "contactInformation": [{"@id": "_:contact-1"}]}'], ...
                    DeserializerTest.TypeIRI));

            instances = testCase.deserialize(document);
            person = DeserializerTest.findByClass(instances, 'openminds.core.actors.Person');

            testCase.assertNotEmpty(person)
            testCase.verifyEqual(person.contactInformation.email, "ada@example.org")
        end

        function testLinksAreWiredAcrossDocuments(testCase)
        % Instances loaded from separate files form one graph, which is
        % what a folder of one file per instance relies on.

            firstDocument = DeserializerTest.collectionDocument( ...
                sprintf(['{"@id": "_:contact-2", "@type": "%sContactInformation", ', ...
                    '"email": "grace@example.org"}'], DeserializerTest.TypeIRI));
            secondDocument = DeserializerTest.collectionDocument( ...
                sprintf(['{"@id": "_:person-2", "@type": "%sPerson", ', ...
                    '"givenName": "Grace", "contactInformation": [{"@id": "_:contact-2"}]}'], ...
                    DeserializerTest.TypeIRI));

            instances = testCase.deserialize([firstDocument, secondDocument]);
            person = DeserializerTest.findByClass(instances, 'openminds.core.actors.Person');

            testCase.assertNotEmpty(person)
            testCase.verifyEqual(person.contactInformation.email, "grace@example.org")
        end

        function testCircularDocumentTerminates(testCase)
        % Two nodes referring to each other must not be wired forever.

            document = DeserializerTest.collectionDocument( ...
                sprintf(['{"@id": "_:type-a", "@type": "%sContentType", ', ...
                    '"name": "a/type", "isBasedOn": [{"@id": "_:type-b"}]}'], ...
                    DeserializerTest.TypeIRI), ...
                sprintf(['{"@id": "_:type-b", "@type": "%sContentType", ', ...
                    '"name": "b/type", "isBasedOn": [{"@id": "_:type-a"}]}'], ...
                    DeserializerTest.TypeIRI));

            instances = testCase.deserialize(document);

            testCase.assertNumElements(instances, 2)
            first = DeserializerTest.findById(instances, "_:type-a");
            testCase.verifyEqual(first.isBasedOn.name, "b/type")
        end

        function testNodeWithoutTypeIsReported(testCase)
        % A node with no @type cannot be turned into an instance. Skipping
        % it silently hides how much of a document was lost.

            document = DeserializerTest.collectionDocument( ...
                '{"@id": "_:untyped-1", "name": "no type here"}', ...
                DeserializerTest.personNode("_:person-3", "Ada"));

            instances = testCase.verifyWarning( ...
                @() testCase.deserialize(document), ...
                'openMINDS:Deserializer:UnreadableNodes');

            testCase.verifyNumElements(instances, 1, ...
                'The readable node should still be returned.')
        end

        function testUnreadableNodesCanBeAnError(testCase)
        % A caller that cannot work with a partial result can ask for the
        % read to fail instead.

            document = DeserializerTest.collectionDocument( ...
                '{"@id": "_:untyped-2", "name": "no type here"}');

            deserializer = openminds.internal.serializer.JsonLdDeserializer( ...
                "UnreadableNodePolicy", "error");

            testCase.verifyError(@() deserializer.deserialize(document), ...
                'openMINDS:Deserializer:UnreadableNodes')
        end
    end

    methods (Test) % Properties the active model does not have

        function testPropertiesUnknownToTheModelAreReported(testCase)
        % A document written for another model version can carry
        % properties the active model does not have. They cannot be kept,
        % but losing them silently would hide that the document was not
        % read in full, so they are reported once, by node, and the
        % known properties are still read.

            document = DeserializerTest.collectionDocument(sprintf( ...
                ['{"@id": "_:person-1", "@type": "%sPerson", "givenName": "Ada", ', ...
                 '"interlexIdentifier": "http://uri.interlex.org/base/ilx_0000000"}'], ...
                DeserializerTest.TypeIRI));

            instances = testCase.verifyWarning(@() testCase.deserialize(document), ...
                'openMINDS:Deserializer:DroppedProperties');

            testCase.assertNumElements(instances, 1)
            testCase.verifyEqual(instances{1}.givenName, "Ada", ...
                'The properties the model does have are still read.')
        end

        function testDocumentWithinTheModelIsReadWithoutReport(testCase)
        % The report fires only when something is lost. A document that
        % uses only properties the active model has produces none.

            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:person-1", "Ada"));

            testCase.verifyWarningFree(@() testCase.deserialize(document));
        end
    end

    methods (Test) % References outside the document

        function testReferenceToBareHostIriIsLeftUnresolved(testCase)
        % A linked property may point outside the document. An identifier
        % with a host and no path is a valid IRI and stays an unresolved
        % reference rather than breaking the read.

            document = DeserializerTest.collectionDocument(sprintf( ...
                ['{"@id": "_:person-1", "@type": "%sPerson", "givenName": "Ada", ', ...
                 '"contactInformation": [{"@id": "https://example.org"}]}'], ...
                DeserializerTest.TypeIRI));

            instances = testCase.deserialize(document);

            testCase.assertNumElements(instances, 1)
            testCase.verifyTrue(instances{1}.contactInformation.isReference(), ...
                'A reference the document does not define stays unresolved.')
        end
    end

    methods (Test) % Embedded lists

        function testEmbeddedListWithUnlikeElementsIsRead(testCase)
        % A list of embedded values whose elements carry different
        % properties decodes to a cell of structs. The node must still be
        % read, with every element.

            typeIRI = "https://openminds.om-i.org/instances/contributionType/acquisition";
            document = DeserializerTest.collectionDocument(sprintf( ...
                ['{"@id": "_:dataset-1", "@type": "%sDatasetVersion", "shortName": "unlike", ', ...
                 '"contribution": [', ...
                 '{"@type": "%sContribution", "type": [{"@id": "%s"}]}, ', ...
                 '{"@type": "%sContribution"}]}'], ...
                DeserializerTest.TypeIRI, DeserializerTest.TypeIRI, typeIRI, DeserializerTest.TypeIRI));

            instances = testCase.verifyWarningFree(@() testCase.deserialize(document));

            testCase.assertNumElements(instances, 1)
            testCase.assertNumElements(instances{1}.contribution, 2)
            testCase.verifyNotEmpty(instances{1}.contribution(1).type)
            testCase.verifyEmpty(instances{1}.contribution(2).type)
        end

        function testLinkedListWithUnlikeElementsIsRead(testCase)
        % A list of links whose elements carry different keys decodes to
        % a cell of structs. Each link must still be wired to its node.

            document = DeserializerTest.collectionDocument( ...
                sprintf(['{"@id": "_:funding-1", "@type": "%sFunding", ', ...
                    '"awardTitle": "First award"}'], DeserializerTest.TypeIRI), ...
                sprintf(['{"@id": "_:funding-2", "@type": "%sFunding", ', ...
                    '"awardTitle": "Second award"}'], DeserializerTest.TypeIRI), ...
                sprintf(['{"@id": "_:dataset-1", "@type": "%sDatasetVersion", "shortName": "unlike", ', ...
                    '"funding": [{"@id": "_:funding-1"}, {"@id": "_:funding-2", "@type": "%sFunding"}]}'], ...
                    DeserializerTest.TypeIRI, DeserializerTest.TypeIRI));

            instances = testCase.verifyWarningFree(@() testCase.deserialize(document));
            dataset = DeserializerTest.findByClass(instances, 'openminds.core.products.DatasetVersion');

            testCase.assertNotEmpty(dataset)
            testCase.assertNumElements(dataset.funding, 2)
            testCase.verifyEqual(dataset.funding(1).awardTitle, "First award")
            testCase.verifyEqual(dataset.funding(2).awardTitle, "Second award")
        end

        function testConstructorReadsCellOfStructs(testCase)
        % A struct whose list property holds a cell of structs, as
        % jsondecode gives for unlike elements, builds an array.

            first = struct("type", struct("at_id", ...
                "https://openminds.om-i.org/instances/contributionType/acquisition"));
            second = struct();

            dataset = openminds.core.DatasetVersion(struct("contribution", {{first; second}}));

            testCase.verifyClass(dataset.contribution, 'openminds.core.actors.Contribution')
            testCase.verifySize(dataset.contribution, [1, 2])
        end

        function testEmbeddedMixedTypeListWithUnlikeElementsIsRead(testCase)
        % A list of embedded values of different types decodes to a cell
        % of structs. The property is declared with a mixed-type class,
        % which builds each element into an instance of its own type.
        % This guards that path, which fromStruct leaves to the
        % mixed-type class.

            document = DeserializerTest.collectionDocument(sprintf( ...
                ['{"@id": "_:analysis-1", "@type": "%sDataAnalysis", "lookupLabel": "unlike", ', ...
                 '"resourceUsage": [', ...
                 '{"@type": "%sQuantitativeValue", "value": 2}, ', ...
                 '{"@type": "%sQuantitativeValueRange", "minValue": 1, "maxValue": 5}]}'], ...
                DeserializerTest.TypeIRI, DeserializerTest.TypeIRI, DeserializerTest.TypeIRI));

            instances = testCase.verifyWarningFree(@() testCase.deserialize(document));

            testCase.assertNumElements(instances, 1)
            resourceUsage = instances{1}.resourceUsage;
            testCase.assertNumElements(resourceUsage, 2)
            testCase.verifyClass(resourceUsage(1).Instance, ...
                'openminds.core.miscellaneous.QuantitativeValue')
            testCase.verifyClass(resourceUsage(2).Instance, ...
                'openminds.core.miscellaneous.QuantitativeValueRange')
            testCase.verifyEqual(resourceUsage(2).Instance.maxValue, 5)
        end
    end

    methods (Test) % Properties the schema names differently

        function testRenamedPropertyIsReadBack(testCase)
        % A document carries a renamed property under its schema name,
        % which is not a valid identifier and so does not survive
        % decoding as it is. It must still land in the property the type
        % declares, whichever property name syntax wrote it, and without
        % being reported as a property the model lacks.

            [instance, propertyName, schemaName] = instanceWithRenamedProperty();
            testCase.assumeNotEmpty(instance, ...
                'This model version has no property the schema names differently.')
            expectedDocument = string(instance.serialize());

            for syntax = ["compact", "expanded"]
                serializer = openminds.internal.serializer.JsonLdSerializer( ...
                    "PropertyNameSyntax", syntax);
                document = string(serializer.serialize(instance));
                % In expanded syntax the key carries the vocabulary IRI
                % before the schema name, so only the end of it is known.
                testCase.assertSubstring(document, sprintf('%s":', schemaName), ...
                    "The document written with the " + syntax + " syntax must " + ...
                    "carry the schema name for this test to mean anything.")

                instances = testCase.verifyWarningFree( ...
                    @() testCase.deserialize(document), "Syntax: " + syntax);

                testCase.assertNumElements(instances, 1)
                testCase.verifyNotEmpty(instances{1}.(propertyName), ...
                    "The property is read from the " + syntax + " document.")
                testCase.verifyEqual(string(instances{1}.serialize()), expectedDocument, ...
                    "The instance read from the " + syntax + " document " + ...
                    "writes the same document as the original.")
            end
        end

        function testRenamedPropertyIsReadFromDecodedStruct(testCase)
        % Code that decodes a document itself builds the instance from
        % the decoded struct, without the deserializer. The renamed
        % property arrives under the spelling jsondecode gives the schema
        % name and must still land in the property the type declares.

            [instance, propertyName, schemaName] = instanceWithRenamedProperty();
            testCase.assumeNotEmpty(instance, ...
                'This model version has no property the schema names differently.')
            expectedDocument = string(instance.serialize());

            decoded = openminds.internal.utility.json.decode(expectedDocument);
            testCase.assertTrue(isfield(decoded, matlab.lang.makeValidName(schemaName)), ...
                "The decoded struct must carry the decoded schema name for this test to mean anything.")

            copy = feval(class(instance), decoded);

            testCase.verifyNotEmpty(copy.(propertyName))
            testCase.verifyEqual(string(copy.serialize()), expectedDocument)
        end
    end

    methods (Test) % Empty text

        function testEmptyTextIsWrittenBack(testCase)
        % The schemas allow empty text where they allow text. A property
        % that a document gives as empty text is written back with it,
        % and a property the document does not give stays absent.

            document = DeserializerTest.collectionDocument(sprintf( ...
                ['{"@id": "_:person-1", "@type": "%sPerson", ', ...
                 '"givenName": "", "familyName": "Lovelace"}'], DeserializerTest.TypeIRI));

            instances = testCase.deserialize(document);
            testCase.assertNumElements(instances, 1)

            written = jsondecode(char(instances{1}.serialize()));
            testCase.assertTrue(isfield(written, 'givenName'), ...
                'A property read as empty text is written.')
            testCase.verifyEqual(written.givenName, '')
            testCase.verifyEqual(written.familyName, 'Lovelace')
            testCase.verifyFalse(isfield(written, 'preferredName'), ...
                'A property the document does not give is not written.')
        end

        function testEmptyTextInEmbeddedValueIsWrittenBack(testCase)
        % An embedded value is built from its own struct, and keeps the
        % empty text it is given in the same way.

            document = DeserializerTest.collectionDocument(sprintf( ...
                ['{"@id": "_:file-1", "@type": "%sFile", ', ...
                 '"IRI": "https://example.org/file.txt", "name": "file.txt", ', ...
                 '"hash": [{"@type": "%sHash", "algorithm": "", "digest": "abc"}]}'], ...
                DeserializerTest.TypeIRI, DeserializerTest.TypeIRI));

            instances = testCase.deserialize(document);
            testCase.assertNumElements(instances, 1)

            written = jsondecode(char(instances{1}.serialize()));
            testCase.assertTrue(isfield(written.hash, 'algorithm'), ...
                'A property of an embedded value read as empty text is written.')
            testCase.verifyEqual(written.hash.algorithm, '')
        end

        function testEmptyTextReplacedByValueIsWritten(testCase)
        % A property read as empty text and then assigned a value is
        % written with that value.

            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:person-1", ""));
            instances = testCase.deserialize(document);
            instances{1}.givenName = "Ada";

            written = jsondecode(char(instances{1}.serialize()));
            testCase.verifyEqual(written.givenName, 'Ada')
        end

        function testUnsetTextIsNotWritten(testCase)
        % A text property of an instance created in MATLAB holds empty
        % text until it is set, and is not written.

            person = openminds.core.actors.Person(familyName="Lovelace");

            written = jsondecode(char(person.serialize()));
            testCase.verifyFalse(isfield(written, 'givenName'))
        end

        function testUnsetTextCopiedThroughTableIsNotWritten(testCase)
        % toTable holds "" for a text property that was never set. A copy
        % made with fromTable does not write it.

            person = openminds.core.actors.Person(familyName="Lovelace");
            copied = openminds.core.actors.Person();
            copied.fromTable(person.toTable());

            written = jsondecode(char(copied.serialize()));
            testCase.verifyEqual(written.familyName, 'Lovelace')
            testCase.verifyFalse(isfield(written, 'givenName'))
            testCase.verifyFalse(isfield(written, 'preferredName'))
        end

        function testStringEmptyInStructIsNotWritten(testCase)
        % A struct built in MATLAB holds the string "" for a text property
        % it leaves unset, which is not the "" of a decoded document.

            person = openminds.core.actors.Person( ...
                struct("familyName", "Lovelace", "givenName", ""));

            written = jsondecode(char(person.serialize()));
            testCase.verifyFalse(isfield(written, 'givenName'))
        end

        function testCharEmptyInStructIsNotWritten(testCase)
        % A struct built in MATLAB carries no type, so an empty character
        % vector in it was not given by a document and is not written.

            person = openminds.core.actors.Person( ...
                struct('familyName', 'Lovelace', 'givenName', ''));

            written = jsondecode(char(person.serialize()));
            testCase.verifyFalse(isfield(written, 'givenName'))
        end

        function testBlankCellsOfCharTableAreNotWritten(testCase)
        % readtable gives an empty character vector for a blank text cell
        % by default. Neither fromTable nor a struct made from the table
        % writes those cells.

            T = table({'Lovelace'}, {''}, {''}, ...
                VariableNames=["familyName", "givenName", "preferredName"]);

            copied = openminds.core.actors.Person();
            copied.fromTable(T);
            fromStruct = openminds.core.actors.Person(table2struct(T)');

            for person = {copied, fromStruct}
                written = jsondecode(char(person{1}.serialize()));
                testCase.verifyEqual(written.familyName, 'Lovelace')
                testCase.verifyFalse(isfield(written, 'givenName'))
                testCase.verifyFalse(isfield(written, 'preferredName'))
            end
        end
    end

    methods (Test) % Malformed documents

        function testDuplicateIdentifiersAreReported(testCase)
        % Two nodes with one identifier cannot both be the target of a
        % link. The first is kept and the second reported as unreadable,
        % so a partial read is visible.

            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:duplicate", "First"), ...
                DeserializerTest.personNode("_:duplicate", "Second"));

            instances = testCase.verifyWarning(@() testCase.deserialize(document), ...
                'openMINDS:Deserializer:UnreadableNodes');

            testCase.assertNumElements(instances, 1)
            testCase.verifyEqual(instances{1}.givenName, "First", ...
                'The first node with the identifier is the one kept.')
        end
    end

    methods (Access = private)
        function instances = deserialize(~, documents)
            deserializer = openminds.internal.serializer.JsonLdDeserializer();
            instances = deserializer.deserialize(documents);
        end
    end

    methods (Static, Access = private)
        function document = collectionDocument(varargin)
        % Wrap node documents in a collection document with an @graph.

            document = sprintf( ...
                '{"@context": {"@vocab": "https://openminds.om-i.org/props/"}, "@graph": [%s]}', ...
                strjoin(varargin, ', '));
            document = string(document);
        end

        function node = personNode(identifier, givenName)
            node = sprintf('{"@id": "%s", "@type": "%sPerson", "givenName": "%s"}', ...
                identifier, DeserializerTest.TypeIRI, givenName);
        end

        function instance = findByClass(instances, className)
            instance = [];
            for i = 1:numel(instances)
                if isa(instances{i}, className)
                    instance = instances{i};
                    return
                end
            end
        end

        function instance = findById(instances, identifier)
            instance = [];
            for i = 1:numel(instances)
                if string(instances{i}.id) == identifier
                    instance = instances{i};
                    return
                end
            end
        end
    end
end

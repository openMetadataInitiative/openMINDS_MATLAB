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

    methods (Test) % Types and links the model does not accept, read strictly

        function testUnknownTypeIsUnreadableNodeInStrictMode(testCase)
        % A @type in the openMINDS namespace that names no type of the
        % model makes that node unreadable. A strict read reports it, by
        % identifier, with the other unreadable nodes.

            document = DeserializerTest.collectionDocument( ...
                sprintf('{"@id": "_:unknown-1", "@type": "%sNotAType"}', DeserializerTest.TypeIRI), ...
                DeserializerTest.personNode("_:person-1", "Ada"));

            DeserializerTest.verifyStrictReadFails(testCase, document, ["_:unknown-1", "NotAType"])
        end

        function testLinkToDisallowedTypeIsUnreadableNodeInStrictMode(testCase)
        % contactInformation accepts only ContactInformation. A link from
        % it to a Person node is reported for the node holding the link,
        % naming the property, rather than raised by the property setter.

            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:person-2", "Grace"), ...
                sprintf(['{"@id": "_:person-1", "@type": "%sPerson", "preferredName": "Ada", ', ...
                    '"contactInformation": {"@id": "_:person-2"}}'], ...
                    DeserializerTest.TypeIRI));

            DeserializerTest.verifyStrictReadFails(testCase, document, ...
                ["_:person-1", "contactInformation", "openminds.core.actors.Person"])
        end

        function testNodeWithSeveralDisallowedLinksIsOneNodeInStrictMode(testCase)
        % Each link is named, but the node holding them is counted once.

            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:person-2", "Grace"), ...
                DeserializerTest.personNode("_:person-3", "Alan"), ...
                sprintf(['{"@id": "_:person-1", "@type": "%sPerson", "preferredName": "Ada", ', ...
                    '"contactInformation": {"@id": "_:person-2"}, ', ...
                    '"digitalIdentifier": [{"@id": "_:person-3"}]}'], ...
                    DeserializerTest.TypeIRI));

            DeserializerTest.verifyStrictReadFails(testCase, document, ...
                ["1 of the nodes", "_:person-1", "ContactInformation; the property", ...
                "digitalIdentifier"])
        end

        function testDisallowedLinkOfNodeWithoutIdentifierInStrictMode(testCase)
        % A node written without an @id is given a generated identifier
        % that is not in the document. It is reported as a node without
        % an identifier, as when it cannot be built.

            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:person-2", "Grace"), ...
                sprintf(['{"@type": "%sPerson", "preferredName": "Ada", ', ...
                    '"contactInformation": {"@id": "_:person-2"}}'], ...
                    DeserializerTest.TypeIRI));

            DeserializerTest.verifyStrictReadFails(testCase, document, ...
                ["<node without an identifier>", "contactInformation"])
        end

        function testDisallowedLinkIsReportedUnderLinkingNodeInStrictMode(testCase)
        % The funder of _:funding-1 is _:person-1, an accepted link. The
        % contactInformation of _:person-1 links to another Person. The
        % node holding that link is _:person-1, reached through the
        % funder link, not _:funding-1.

            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:person-2", "Grace"), ...
                sprintf(['{"@id": "_:person-1", "@type": "%sPerson", "preferredName": "Ada", ', ...
                    '"contactInformation": {"@id": "_:person-2"}}'], ...
                    DeserializerTest.TypeIRI), ...
                sprintf(['{"@id": "_:funding-1", "@type": "%sFunding", ', ...
                    '"funder": {"@id": "_:person-1"}}'], DeserializerTest.TypeIRI));

            DeserializerTest.verifyStrictReadFails(testCase, document, ...
                ["_:person-1", "contactInformation"])

            try
                DeserializerTest.deserializeStrictly(document);
            catch exception
                testCase.verifyFalse(contains(exception.message, "_:funding-1"), ...
                    "The accepted link of _:funding-1 is not reported: " + exception.message)
            end
        end

        function testLinkToDisallowedTypeInMixedTypePropertyInStrictMode(testCase)
        % funder accepts an Organization or a Person.

            document = DeserializerTest.collectionDocument( ...
                sprintf(['{"@id": "_:contact-1", "@type": "%sContactInformation", ', ...
                    '"email": ["ada@example.org"]}'], DeserializerTest.TypeIRI), ...
                sprintf(['{"@id": "_:funding-1", "@type": "%sFunding", ', ...
                    '"funder": {"@id": "_:contact-1"}}'], DeserializerTest.TypeIRI));

            DeserializerTest.verifyStrictReadFails(testCase, document, ["_:funding-1", "funder"])
        end

        function testInstanceIriOfDisallowedTypeInMixedTypePropertyInStrictMode(testCase)
        % A link to a controlled instance of the library that the
        % property does not accept is reported for the node holding it.

            document = DeserializerTest.collectionDocument(sprintf( ...
                ['{"@id": "_:funding-1", "@type": "%sFunding", ', ...
                '"funder": {"@id": "https://openminds.om-i.org/instances/unitOfMeasurement/second"}}'], ...
                DeserializerTest.TypeIRI));

            DeserializerTest.verifyStrictReadFails(testCase, document, "_:funding-1")
        end

        function testControlledTermLinkToDisallowedTypeInStrictMode(testCase)
        % countryOfFormation accepts only a SovereignState, a controlled
        % term. A link from it to an IRI that is not an openMINDS
        % instance IRI is read as a term that keeps the IRI as its
        % identifier and is not marked as a reference. It must still be
        % checked against the document node with that identifier.

            personId = "https://kg.ebrains.eu/api/instances/person-1";
            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode(personId, "Ada"), ...
                sprintf(['{"@id": "_:organization-1", "@type": "%sOrganization", ', ...
                    '"name": "Example Org", ', ...
                    '"type": {"@id": "https://openminds.om-i.org/instances/organizationType/legalEntity"}, ', ...
                    '"countryOfFormation": {"@id": "%s"}}'], ...
                    DeserializerTest.TypeIRI, personId));

            DeserializerTest.verifyStrictReadFails(testCase, document, ...
                ["_:organization-1", "countryOfFormation"])
        end

        function testLinkToDisallowedTypeFromEmbeddedInstanceInStrictMode(testCase)
        % An embedded instance holds links of its own. The chemical
        % product of an embedded amount of chemical accepts a chemical
        % mixture, a chemical substance or a molecular entity. The
        % embedded instance is not a node of the document, so the link
        % is reported under the node it is embedded in.

            document = DeserializerTest.collectionDocument( ...
                sprintf(['{"@id": "_:contact-1", "@type": "%sContactInformation", ', ...
                    '"email": ["ada@example.org"]}'], DeserializerTest.TypeIRI), ...
                sprintf(['{"@id": "_:contact-2", "@type": "%sContactInformation", ', ...
                    '"email": ["grace@example.org"]}'], DeserializerTest.TypeIRI), ...
                sprintf(['{"@id": "_:mixture-1", "@type": "%sChemicalMixture", ', ...
                    '"type": {"@id": "https://openminds.om-i.org/instances/chemicalMixtureType/solution"}, ', ...
                    '"hasPart": [', ...
                    '{"@type": "%sAmountOfChemical", "chemicalProduct": {"@id": "_:contact-1"}}, ', ...
                    '{"@type": "%sAmountOfChemical", "chemicalProduct": {"@id": "_:contact-2"}}]}'], ...
                    DeserializerTest.TypeIRI, DeserializerTest.TypeIRI, DeserializerTest.TypeIRI));

            DeserializerTest.verifyStrictReadFails(testCase, document, ...
                ["_:mixture-1", "chemicalProduct", "openminds.chemicals.AmountOfChemical"])
        end

        function testAcceptedLinksAreWiredInStrictMode(testCase)
        % A strict read wires a link to a node of an accepted type, here
        % one of the types of a mixed-type property, and keeps a
        % controlled term that was taken from the instance library when
        % its node was built.

            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:person-1", "Ada"), ...
                sprintf(['{"@id": "_:funding-1", "@type": "%sFunding", ', ...
                    '"funder": {"@id": "_:person-1"}}'], DeserializerTest.TypeIRI), ...
                sprintf(['{"@id": "_:square-1", "@type": "%sSquare", ', ...
                    '"sideLength": {"@type": "%sQuantitativeValue", "value": 2, ', ...
                    '"unit": {"@id": "https://openminds.om-i.org/instances/unitOfMeasurement/second"}}}'], ...
                    DeserializerTest.TypeIRI, DeserializerTest.TypeIRI));

            instances = testCase.verifyWarningFree( ...
                @() DeserializerTest.deserializeStrictly(document));

            funding = DeserializerTest.findById(instances, "_:funding-1");
            testCase.assertNotEmpty(funding)
            testCase.verifyEqual(funding.funder.preferredName, "Ada")

            square = DeserializerTest.findById(instances, "_:square-1");
            testCase.assertNotEmpty(square)
            testCase.verifyEqual(square.sideLength.unit.name, "second", ...
                'The controlled term from the instance library is kept.')
        end

        function testTypeOutsideTheNamespacesRaisesInStrictMode(testCase)
        % A type outside the openMINDS namespaces means the document was
        % written for another model. That is a document-level error, not
        % an unreadable node, under either policy.

            document = DeserializerTest.collectionDocument( ...
                '{"@id": "_:other-1", "@type": "https://example.org/types/Person"}');

            testCase.verifyError(@() DeserializerTest.deserializeStrictly(document), ...
                'OPENMINDS_MATLAB:Types:InvalidAtType')
        end
    end

    methods (Test) % Types and links the model does not accept, default policy

        function testUnknownTypeRaisesTypeErrorByDefault(testCase)
        % Only a strict read reports an unknown type name as an
        % unreadable node. The default policy raises the error of the
        % type lookup rather than return a partial result.

            document = DeserializerTest.collectionDocument( ...
                sprintf('{"@id": "_:unknown-1", "@type": "%sNotAType"}', DeserializerTest.TypeIRI), ...
                DeserializerTest.personNode("_:person-1", "Ada"));

            testCase.verifyError(@() testCase.deserialize(document), ...
                'OPENMINDS_MATLAB:Types:UnknownAtType')
        end

        function testLinkToDisallowedTypeRaisesPropertyErrorByDefault(testCase)
        % Only a strict read checks link types. The default policy wires
        % the link, and the property raises its own error.

            document = DeserializerTest.collectionDocument( ...
                DeserializerTest.personNode("_:person-2", "Grace"), ...
                sprintf(['{"@id": "_:person-1", "@type": "%sPerson", ', ...
                    '"givenName": "Ada", "contactInformation": [{"@id": "_:person-2"}]}'], ...
                    DeserializerTest.TypeIRI));

            testCase.verifyError(@() testCase.deserialize(document), ...
                'LinkedProperty:InvalidType')
        end
    end

    methods (Access = private)
        function instances = deserialize(~, documents)
            deserializer = openminds.internal.serializer.JsonLdDeserializer();
            instances = deserializer.deserialize(documents);
        end
    end

    methods (Static, Access = private)
        function instances = deserializeStrictly(documents)
        % Read JSON-LD text with UnreadableNodePolicy="error".

            deserializer = openminds.internal.serializer.JsonLdDeserializer( ...
                UnreadableNodePolicy="error");
            instances = deserializer.deserialize(documents);
        end

        function verifyStrictReadFails(testCase, documents, expectedText)
        % Verify that a strict read raises openMINDS:Deserializer:UnreadableNodes and that the
        % message contains expectedText (string array: every element must appear).

            exception = MException.empty();
            try
                DeserializerTest.deserializeStrictly(documents);
            catch exception
                % Checked below.
            end

            testCase.assertNotEmpty(exception, 'Reading under the error policy should fail.')
            testCase.verifyEqual(string(exception.identifier), ...
                "openMINDS:Deserializer:UnreadableNodes")
            for expectedPart = reshape(string(expectedText), 1, [])
                testCase.verifySubstring(exception.message, char(expectedPart))
            end
        end

        function document = collectionDocument(varargin)
        % Wrap node documents in a collection document with an @graph.

            document = sprintf( ...
                '{"@context": {"@vocab": "https://openminds.om-i.org/props/"}, "@graph": [%s]}', ...
                strjoin(varargin, ', '));
            document = string(document);
        end

        function node = personNode(identifier, givenName)
            node = sprintf(['{"@id": "%s", "@type": "%sPerson", "givenName": "%s", ', ...
                '"preferredName": "%s"}'], identifier, DeserializerTest.TypeIRI, givenName, givenName);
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

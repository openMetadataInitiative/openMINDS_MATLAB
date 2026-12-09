classdef SerializationTest < matlab.unittest.TestCase
    


    properties

    end


    methods (Test)

        function testScalarInstanceToCollectionDocument(testCase)
            scalarInstanceWithoutLinks = openminds.core.ContactInformation(...
                "email", "test@mail.somewhere");

            serializer = openminds.internal.serializer.JsonLdSerializer(...
                'OutputMode', 'single');
            
            jsonLdDoc = scalarInstanceWithoutLinks.serialize("Serializer", serializer);
            
            % Todo: improve this...
            testCase.verifyTrue(contains(jsonLdDoc, '"@context"'))
            testCase.verifyTrue(contains(jsonLdDoc, '"@graph"'))
        end


        function testVocabularyIriInValueSurvivesDecoding(testCase)
            % The vocabulary prefix is stripped from property names when a
            % document is decoded. A string value that happens to hold a
            % vocabulary IRI must come back unchanged.
            vocabularyIRI = openminds.internal.serializer.jsonld.getVocabularyIRIs();
            literalValue = vocabularyIRI(1) + "notAnEmail";

            instance = openminds.core.ContactInformation("email", literalValue);
            jsonLdDoc = instance.serialize();

            structInstance = openminds.internal.serializer.jsonld2struct( ...
                string(jsonLdDoc));

            testCase.verifyEqual(string(structInstance.email), literalValue);
        end


        function testDatePropertySerializesAsIsoDate(testCase)
            % A property the schema declares as a date is written as
            % "yyyy-MM-dd", the form the reference implementation reads.
            datasetVersion = openminds.core.DatasetVersion( ...
                "releaseDate", datetime(2024, 3, 5));

            jsonLdDoc = string(datasetVersion.serialize());

            testCase.verifyMatches(jsonLdDoc, '"releaseDate":\s*"2024-03-05"');
        end

        function testDateTimePropertySerializesWithOffset(testCase)
            % A date-time with a time zone carries its UTC offset, written
            % as "+00:00" rather than "Z" to match the reference
            % implementation. One without a time zone has no offset.
            withZone = openminds.core.ProtocolExecution( ...
                "startTime", datetime(2023, 2, 7, 16, 0, 0, "TimeZone", "UTC"));
            withoutZone = openminds.core.ProtocolExecution( ...
                "startTime", datetime(2023, 2, 7, 16, 0, 0));

            testCase.verifyMatches(string(withZone.serialize()), ...
                '"startTime":\s*"2023-02-07T16:00:00\+00:00"');
            testCase.verifyMatches(string(withoutZone.serialize()), ...
                '"startTime":\s*"2023-02-07T16:00:00"');
        end

        function testIsoDateTimeWithOffsetDeserializes(testCase)
            % The reference implementation writes date-times with an
            % offset. Both the "+00:00" and the "Z" spelling must load.
            expected = datetime(2023, 2, 7, 16, 0, 0, "TimeZone", "UTC");
            deserializer = openminds.internal.serializer.JsonLdDeserializer();

            for offsetText = ["+00:00", "Z"]
                jsonLdDoc = sprintf(['{"@context":{"@vocab":"https://openminds.om-i.org/props/"},' ...
                    '"@id":"_:1","@type":"https://openminds.om-i.org/types/ProtocolExecution",' ...
                    '"startTime":"2023-02-07T16:00:00%s"}'], offsetText);

                instances = deserializer.deserialize(jsonLdDoc);

                testCase.verifyEqual(instances{1}.startTime, expected, ...
                    "Offset spelling: " + offsetText);
            end
        end

        function testLegacyDateFormatStillDeserializes(testCase)
            % Files written by earlier releases hold dates in the datetime
            % display format. They must keep loading.
            jsonLdDoc = ['{"@context":{"@vocab":"https://openminds.om-i.org/props/"},' ...
                '"@id":"_:1","@type":"https://openminds.om-i.org/types/DatasetVersion",' ...
                '"releaseDate":"05-Mar-2024"}'];
            deserializer = openminds.internal.serializer.JsonLdDeserializer();

            instances = deserializer.deserialize(jsonLdDoc);

            testCase.verifyEqual(instances{1}.releaseDate, datetime(2024, 3, 5));
        end


        function testMultiValuedPrimitiveWithOneValueIsAList(testCase)
            % A property that can hold several values is written as a
            % list even when it holds one, as the reference implementation
            % does. A property that holds at most one value stays a scalar.
            contact = openminds.core.ContactInformation("email", "one@example.org");
            person = openminds.core.Person("givenName", "Solo");

            testCase.verifyMatches(string(contact.serialize()), ...
                '"email":\s*\[\s*"one@example.org"\s*\]');
            testCase.verifyMatches(string(person.serialize()), ...
                '"givenName":\s*"Solo"');
        end


        function testScalarInstanceToDocument(testCase)
            scalarInstanceWithoutLinks = openminds.core.ContactInformation(...
                "email", "test@mail.somewhere");

            serializer = openminds.internal.serializer.JsonLdSerializer(...
                'OutputMode', 'multiple');
            
            jsonLdDoc = scalarInstanceWithoutLinks.serialize("Serializer", serializer);
    
            % Todo: improve this...
            testCase.verifyTrue(contains(jsonLdDoc, '"@context"'))
            testCase.verifyFalse(contains(jsonLdDoc, '"@graph"'))
        end

        function testScalarInstanceToDocumentExpandedPropertySyntax(testCase)
            scalarInstanceWithoutLinks = openminds.core.ContactInformation(...
                "email", "test@mail.somewhere");

            serializer = openminds.internal.serializer.JsonLdSerializer(...
                "PropertyNameSyntax", "expanded", ...
                'OutputMode', 'multiple');
            
            jsonLdDoc = scalarInstanceWithoutLinks.serialize("Serializer", serializer);
    
            % Todo: improve this...
            testCase.verifyFalse(contains(jsonLdDoc, '"@context"'))
            testCase.verifyFalse(contains(jsonLdDoc, '"@graph"'))
        end

        function testScalarInstanceToCollectionDocumentExpandedPropertySyntax(testCase)
            scalarInstanceWithoutLinks = openminds.core.ContactInformation(...
                "email", "VOCAB_URI_test@mail.somewhere");

            serializer = openminds.internal.serializer.JsonLdSerializer(...
                "PropertyNameSyntax", "expanded", ...
                'OutputMode', 'single');
            
            jsonLdDoc = scalarInstanceWithoutLinks.serialize("Serializer", serializer);
    
            % Todo: improve this...
            testCase.verifyFalse(contains(jsonLdDoc, '"@context"'))
            testCase.verifyTrue(contains(jsonLdDoc, '"@graph"'))
        end



        function testInstanceArray(testCase)
            instances = [...
                openminds.core.ContactInformation("email", "test1@mail.somewhere"), ...
                openminds.core.ContactInformation("email", "test2@mail.somewhere") ];

            str = instances.serialize();

            testCase.verifyClass(str, 'cell')
            testCase.verifyLength(str, 2)
            testCase.verifyClass(str{1}, 'char')
        end

        function testInstanceWithLinkedArray(testCase)
            ids = [...
                openminds.core.ORCID("identifier", "https://orcid.org/0000-0000-0000-0000"), ...
                openminds.core.ORCID("identifier", "https://orcid.org/0000-0000-0000-0001")];

            p = openminds.core.Person(...
                "digitalIdentifier", ids);

            str = p.serialize();

            testCase.verifyClass(str, 'cell')
            testCase.verifyLength(str, 3)
            testCase.verifyClass(str{1}, 'char')
        end

        function testCircularGraphSerializesAsReference(testCase)
        % A cycle must close with a reference rather than being followed
        % forever. Two content types referring to each other are the
        % smallest case.

            firstType = openminds.core.data.ContentType();
            firstType.name = "first/type";
            secondType = openminds.core.data.ContentType();
            secondType.name = "second/type";

            firstType.isBasedOn = secondType;
            secondType.isBasedOn = firstType;

            serializer = openminds.internal.serializer.JsonLdSerializer( ...
                'RecursionDepth', 5);
            documents = serializer.serialize(firstType);

            % Each node becomes its own document holding a reference to
            % the other, rather than one being inlined into the other
            % without end.
            testCase.assertNumElements(documents, 2)
            combined = strjoin(documents, newline);
            testCase.verifySubstring(combined, 'first/type')
            testCase.verifySubstring(combined, 'second/type')
            testCase.verifyEqual(count(combined, '"@type"'), 2, ...
                'Each node should appear exactly once, as its own document.')
        end

        function testReferenceInLinkedPropertyGetsNoDocument(testCase)
        % A linked value that is a reference stands for a node that is not
        % here. It is written as a reference in the linking document and
        % gets no document of its own, whether or not its type is known,
        % however deep the serializer is allowed to recurse.

            dataset = openminds.core.Dataset("fullName", "Referencing dataset");
            dataset.digitalIdentifier = openminds.internal.MixedTypeReference( ...
                "https://graph.example/instances/doi-001");
            dataset.documentation = openminds.core.DOI( ...
                "id", "https://graph.example/instances/doi-002", "IsReference", true);

            serializer = openminds.internal.serializer.JsonLdSerializer( ...
                'RecursionDepth', 2);
            documents = string(serializer.serialize(dataset));

            testCase.assertNumElements(documents, 1)
            testCase.verifySubstring(documents, 'instances/doi-001')
            testCase.verifySubstring(documents, 'instances/doi-002')
        end

        function testPropertyHoldingSeveralTypesSerializes(testCase)
        % A property that accepts several types may hold instances of more
        % than one of them at once. Those instances cannot be concatenated
        % into one array, so anything that gathers them has to keep them
        % apart.
        %
        % The round-trip suite does not cover this, because the synthesizer
        % populates such a property with instances of a single allowed
        % type.

            dataset = openminds.core.Dataset();
            dataset.fullName = "Mixed keyword dataset";
            dataset.keyword = { ...
                openminds.controlledterms.AccessChannel("hybridAccess"), ...
                openminds.controlledterms.DataType("associativeArray")};

            documents = openminds.internal.serializer.JsonLdSerializer.serializeToJsonLd( ...
                dataset, 'PrettyPrint', false);

            combined = strjoin(string(documents), newline);
            testCase.verifySubstring(combined, 'instances/accessChannel/hybridAccess')
            testCase.verifySubstring(combined, 'instances/dataType/associativeArray')
        end

        function testEmbeddedScalarIsNotWrappedInAList(testCase)
        % openMINDS documents write an embedded value that can occur only
        % once as a single object. A linked value is written as a list even
        % when there is one of them. Both shapes are pinned here because
        % they are easy to change by accident.

            quantitativeValue = openminds.core.QuantitativeValue();
            quantitativeValue.value = 42;

            specimenAge = openminds.core.SpecimenAge();
            specimenAge.age = quantitativeValue;

            subjectState = openminds.core.SubjectState();
            subjectState.age = specimenAge;

            jsonText = openminds.internal.serializer.JsonLdSerializer.serializeToJsonLd( ...
                subjectState, 'PrettyPrint', false);

            testCase.verifySubstring(jsonText, '"age":{')
            testCase.verifyEmpty(strfind(jsonText, '"age":['), ...
                'An embedded scalar should not be written as a list.')
        end

        function testEmbeddedReferenceOfUnknownTypeKeepsItsIdentifier(testCase)
        % An embedded value is written inline without its identifier. A
        % reference whose type is not known has nothing but its
        % identifier and no type to look up, so in an embedded position
        % it is written as its identifier.

            identifier = "https://kg.ebrains.eu/api/instances/00000000-0000-0000-0000-000000000001";
            subjectState = openminds.core.SubjectState();
            subjectState.relativeTimeIndication = openminds.internal.MixedTypeReference(identifier);

            serializer = openminds.internal.serializer.JsonLdSerializer( ...
                'PrettyPrint', false);
            documents = serializer.serialize(subjectState);

            testCase.verifySubstring(documents, ...
                sprintf('"relativeTimeIndication":{"@id":"%s"}', identifier))
        end

        function testEmbeddedListKeepsIdentifierOfReferenceOnly(testCase)
        % In an embedded list, a value is written inline without its
        % identifier, and a reference of unknown type beside it is written
        % as its identifier.

            identifier = "https://kg.ebrains.eu/api/instances/00000000-0000-0000-0000-000000000001";
            assessment = openminds.sands.miscellaneous.QualitativeRelationAssessment();
            parcellationEntityVersion = openminds.sands.ParcellationEntityVersion();
            parcellationEntityVersion.relationAssessment = { ...
                assessment, openminds.internal.MixedTypeReference(identifier)};

            serializer = openminds.internal.serializer.JsonLdSerializer( ...
                'PrettyPrint', false);
            documents = serializer.serialize(parcellationEntityVersion);

            testCase.verifySubstring(documents, sprintf( ...
                '"relationAssessment":[{"@type":"%s"},{"@id":"%s"}]', ...
                assessment.X_TYPE, identifier))
        end

        function testEmbeddedReferenceKeepsIdentifierInExpandedSyntax(testCase)
        % The expanded property name syntax writes each property under its
        % full IRI. An embedded reference of unknown type is still written
        % as its identifier.

            identifier = "https://kg.ebrains.eu/api/instances/00000000-0000-0000-0000-000000000001";
            subjectState = openminds.core.SubjectState();
            subjectState.relativeTimeIndication = openminds.internal.MixedTypeReference(identifier);

            serializer = openminds.internal.serializer.JsonLdSerializer( ...
                'PropertyNameSyntax', 'expanded', 'PrettyPrint', false);
            documents = serializer.serialize(subjectState);

            expectedPattern = sprintf('"https?://[^"]+/relativeTimeIndication":\\{"@id":"%s"\\}', ...
                regexptranslate('escape', identifier));
            testCase.verifyMatches(documents, expectedPattern)
        end

        function testEmbeddedReferenceSurvivesSaveAndLoad(testCase)
        % A collection holding a node with an embedded reference of
        % unknown type, saved and loaded again, has the same nodes, and
        % the embedded value is again a reference with that identifier.

            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture)

            identifier = "https://kg.ebrains.eu/api/instances/00000000-0000-0000-0000-000000000001";
            subjectState = openminds.core.SubjectState("lookupLabel", "with-reference");
            subjectState.relativeTimeIndication = openminds.internal.MixedTypeReference(identifier);
            collection = openminds.Collection(subjectState);
            filePath = fullfile(pwd, "embedded-reference.jsonld");
            collection.save(filePath)

            loaded = openminds.Collection(filePath);

            testCase.verifyEqual(length(loaded), length(collection))
            loadedSubjectState = loaded.list("SubjectState");
            testCase.assertNumElements(loadedSubjectState, 1)
            relativeTimeIndication = loadedSubjectState.relativeTimeIndication;
            testCase.verifyClass(relativeTimeIndication, "openminds.internal.MixedTypeReference")
            testCase.verifyEqual(string(relativeTimeIndication.id), identifier)
        end

        function testReferenceOfUnknownTypeIsNotADocument(testCase)
        % A document is written under the type of its instance. A
        % reference whose type is not known has none, so passing one to
        % be serialized is an error, alone or among other instances.

            reference = openminds.internal.MixedTypeReference( ...
                "https://kg.ebrains.eu/api/instances/00000000-0000-0000-0000-000000000001");
            person = openminds.core.Person("givenName", "Ada");
            errorId = "openMINDS:Serializer:ReferenceOfUnknownType";

            testCase.verifyError(@() reference.serialize(), errorId)

            serializer = openminds.internal.serializer.JsonLdSerializer( ...
                'OutputMode', 'single');
            testCase.verifyError(@() serializer.serialize({person, reference}), errorId)
        end

        function testRenamedPropertyIsWrittenUnderItsSchemaName(testCase)
        % A schema may spell a property name in a way MATLAB cannot, and
        % the type then declares it under another name. The document must
        % carry the schema name, in both property name syntaxes, or the
        % property is not one the schema has. Keys are ordered by the name
        % they are written under.

            [instance, propertyName, schemaName] = instanceWithRenamedProperty();
            testCase.assumeNotEmpty(instance, ...
                'This model version has no property the schema names differently.')

            compact = string(instance.serialize());
            testCase.verifySubstring(compact, sprintf('"%s":', schemaName))
            testCase.verifyEmpty(strfind(compact, sprintf('"%s"', propertyName)), ...
                'The name the type declares must not appear in the document.')
            SerializationTest.verifyPropertyKeyOrder(testCase, compact, instance, '"')

            serializer = openminds.internal.serializer.JsonLdSerializer( ...
                "PropertyNameSyntax", "expanded");
            expanded = string(serializer.serialize(instance));
            expandedKeyPattern = sprintf('"https?://[^"]+/%s":', ...
                regexptranslate('escape', schemaName));
            testCase.verifyMatches(expanded, expandedKeyPattern)
            SerializationTest.verifyPropertyKeyOrder(testCase, expanded, instance, '/')
        end

        function testFilteredRenamedPropertyIsWrittenUnderSchemaName(testCase)
        % PropertyFilter names properties by their MATLAB names. A renamed
        % property it keeps is still written under its schema name.

            [instance, propertyName, schemaName] = instanceWithRenamedProperty();
            testCase.assumeNotEmpty(instance, ...
                'This model version has no property the schema names differently.')

            jsonText = string(instance.serialize("PropertyFilter", propertyName));

            testCase.verifySubstring(jsonText, sprintf('"%s":', schemaName))
            testCase.verifyEmpty(strfind(jsonText, sprintf('"%s"', propertyName)), ...
                'The name the type declares must not appear in the document.')
        end

        function testEmbeddedRenamedPropertyIsWrittenUnderSchemaName(testCase)
        % An embedded value is written under the property names of its own
        % type, in both property name syntaxes. No schema of the current
        % model embeds a type with a renamed property, so the document is
        % built by hand: one embedded value held alone and one held in a
        % list.

            [instance, propertyName, schemaName] = instanceWithRenamedProperty();
            testCase.assumeNotEmpty(instance, ...
                'This model version has no property the schema names differently.')

            embeddedDocument = struct("at_type", instance.X_TYPE);
            embeddedDocument.(propertyName) = struct("value", 2.5);

            document = struct( ...
                "at_id", "https://example.org/container", ...
                "at_type", openminds.core.DatasetVersion().X_TYPE, ...
                "single", embeddedDocument, ...
                "list", {{embeddedDocument}});

            compactKeyPattern = sprintf('"%s":', regexptranslate('escape', schemaName));
            expandedKeyPattern = sprintf('"https?://[^"]+/%s":', ...
                regexptranslate('escape', schemaName));
            keyPatterns = struct("compact", compactKeyPattern, "expanded", expandedKeyPattern);

            for syntax = ["compact", "expanded"]
                serializer = ommtest.helper.DocumentJsonLdSerializer( ...
                    "PropertyNameSyntax", syntax);
                jsonText = string(serializer.serializeDocuments({document}));

                schemaKeyCount = numel(regexp(jsonText, keyPatterns.(syntax)));
                testCase.verifyEqual(schemaKeyCount, 2, sprintf( ...
                    'Both embedded values should carry the schema name in %s syntax.', syntax))
                testCase.verifyEmpty(regexp(jsonText, sprintf('["/]%s"', propertyName), 'once'), sprintf( ...
                    'The name the type declares must not appear in the document in %s syntax.', syntax))
            end
        end
    end

    methods (Static, Access = private)
        function verifyPropertyKeyOrder(testCase, jsonText, instance, keyPrefix)
        % Verify that the property keys of instance written in jsonText
        % appear in the alphabetical order of their schema names. keyPrefix
        % is the character before a property name in its key: the opening
        % quote in compact syntax, the slash ending the vocabulary IRI in
        % expanded syntax.

            metaType = openminds.introspection.fromInstance(instance);
            schemaNames = string(arrayfun(@(name) metaType.getSchemaPropertyName(name), ...
                metaType.PropertyNames, 'UniformOutput', false));
            keys = keyPrefix + sort(schemaNames) + '":';
            keys = keys(arrayfun(@(key) contains(jsonText, key), keys));

            keyPatterns = regexptranslate('escape', keys);
            testCase.verifyMatches(jsonText, strjoin(keyPatterns, ".*"), ...
                'Property keys should be ordered by the names they are written under.')
        end
    end
end

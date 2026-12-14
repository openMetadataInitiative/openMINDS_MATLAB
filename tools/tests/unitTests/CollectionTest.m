classdef CollectionTest < matlab.unittest.TestCase
% CollectionTest - Unit tests for the openminds metadata collection class

    properties (Constant, Access = private)
        HomoSapiensIRI = "https://openminds.om-i.org/instances/species/homoSapiens"
        MissingLicenseIRI = "https://openminds.om-i.org/instances/licenses/no-such-license"
        AtlasVersionIRI = "https://openminds.om-i.org/instances/anatomicalAtlasVersion/AMBA_CCFv3-2015"
        % One of the parcellation entity versions the atlas version links to
        ParcellationEntityVersionIRI = "https://openminds.om-i.org/instances/parcellationEntityVersion/AMBA_CCFv3-2015_root"
    end

    properties (TestParameter)
        % Identifiers that the instance library resolves to HomoSapiensIRI
        OtherHomoSapiensIRI = struct( ...
            "legacyNamespace", "https://openminds.ebrains.eu/instances/species/homoSapiens", ...
            "otherCase", "https://openminds.om-i.org/instances/species/HomoSapiens")
        % Identifiers of a user-defined term that the instance library
        % cannot look up
        UserTermIdentifier = struct( ...
            "instanceIriWithUnknownName", "https://openminds.om-i.org/instances/subjectAttribute/customTerm", ...
            "noScheme", "my-term-1")
    end

    methods (TestMethodSetup)
        function createTempDir(testCase)
            import matlab.unittest.fixtures.WorkingFolderFixture
            testCase.applyFixture(WorkingFolderFixture)
        end
    end
    
    methods (Test) % Cycles between nodes
        function testCycleBetweenTwoNodesIsAddedOnce(testCase)
        % Two nodes that link each other must both become nodes of the
        % collection, each once. A node is registered after its linked
        % nodes, so the link back to the first node arrives while it is
        % still being added.

            first = openminds.core.ContentType("name", "first/type");
            second = openminds.core.ContentType("name", "second/type");
            first.isBasedOn = second;
            second.isBasedOn = first;

            collection = openminds.Collection(first);

            testCase.verifyEqual(length(collection), 2)
            testCase.verifyTrue(collection.contains(first))
            testCase.verifyTrue(collection.contains(second))
        end

        function testCycleLoadsFromDocument(testCase)
        % The same cycle read from a document, which is how a graph
        % written by another tool arrives. Each node must link the other
        % node of the collection: a link left as a reference would not
        % form a cycle, and the collection would have two nodes without
        % one.

            document = ['{"@context": {"@vocab": "https://openminds.om-i.org/props/"}, ', ...
                '"@graph": [', ...
                '{"@id": "_:type-a", "@type": "https://openminds.om-i.org/types/ContentType", ', ...
                '"name": "a/type", "isBasedOn": [{"@id": "_:type-b"}]}, ', ...
                '{"@id": "_:type-b", "@type": "https://openminds.om-i.org/types/ContentType", ', ...
                '"name": "b/type", "isBasedOn": [{"@id": "_:type-a"}]}]}'];
            filePath = fullfile(pwd, "cycle.jsonld");
            writelines(document, filePath)

            collection = openminds.Collection(filePath);

            testCase.verifyEqual(length(collection), 2)
            contentTypes = collection.list("ContentType");
            testCase.assertNumElements(contentTypes, 2)
            testCase.verifySameHandle(contentTypes(1).isBasedOn, contentTypes(2))
            testCase.verifySameHandle(contentTypes(2).isBasedOn, contentTypes(1))
        end

        function testSavedCycleLoadsWired(testCase)
        % A collection with two nodes that link each other, saved and
        % loaded again, has both nodes, each linking the other. Loading
        % wires the links to the loaded nodes, so adding them walks the
        % cycle.

            first = openminds.core.ContentType("name", "first/type");
            second = openminds.core.ContentType("name", "second/type");
            first.isBasedOn = second;
            second.isBasedOn = first;
            filePath = fullfile(pwd, "cycle.jsonld");
            openminds.Collection(first).save(filePath)

            collection = openminds.Collection(filePath);

            testCase.verifyEqual(length(collection), 2)
            contentTypes = collection.list("ContentType");
            testCase.assertNumElements(contentTypes, 2)
            testCase.verifySameHandle(contentTypes(1).isBasedOn, contentTypes(2))
            testCase.verifySameHandle(contentTypes(2).isBasedOn, contentTypes(1))
        end

        function testSavedSelfLinkLoadsWired(testCase)
        % A node that links itself is the shortest cycle. Saved and
        % loaded again, it is one node whose link is that node.

            node = openminds.core.ContentType("name", "self/type");
            node.isBasedOn = node;
            filePath = fullfile(pwd, "self-link.jsonld");
            openminds.Collection(node).save(filePath)

            collection = openminds.Collection(filePath);

            testCase.verifyEqual(length(collection), 1)
            contentType = collection.list("ContentType");
            testCase.assertNumElements(contentType, 1)
            testCase.verifySameHandle(contentType.isBasedOn, contentType)
        end

        function testCycleOfThreeNodesIsAddedOnce(testCase)
        % A cycle through three nodes returns to the first node two
        % levels below it, while the second node is also being added.

            first = openminds.core.ContentType("name", "first/type");
            second = openminds.core.ContentType("name", "second/type");
            third = openminds.core.ContentType("name", "third/type");
            first.isBasedOn = second;
            second.isBasedOn = third;
            third.isBasedOn = first;

            collection = openminds.Collection(first);

            testCase.verifyEqual(length(collection), 3)
            testCase.verifyTrue(collection.contains(first))
            testCase.verifyTrue(collection.contains(second))
            testCase.verifyTrue(collection.contains(third))
        end

        function testSelfLinkIsAddedOnce(testCase)
        % A node that links itself is one node of the collection.

            node = openminds.core.ContentType("name", "self/type");
            node.isBasedOn = node;

            collection = openminds.Collection(node);

            testCase.verifyEqual(length(collection), 1)
            testCase.verifyTrue(collection.contains(node))
        end

        function testCycleThroughEmbeddedNodeIsAddedOnce(testCase)
        % An embedded node is walked for its links but is not a node of
        % the collection. A membership embedded in an organization that
        % links back to that organization is a cycle through it.

            organization = openminds.core.Organization("name", "Cycle organization");
            membership = openminds.core.Membership("member", organization);
            organization.membership = membership;

            collection = openminds.Collection(organization);

            testCase.verifyEqual(length(collection), 1)
            testCase.verifyTrue(collection.contains(organization))
        end

        function testUpdateLinksCompletesCycle(testCase)
        % updateLinks walks the links of every node of the collection,
        % including links set after the nodes were added. Here those
        % links close a cycle through a node that is new.

            first = openminds.core.ContentType("name", "first/type");
            second = openminds.core.ContentType("name", "second/type");
            third = openminds.core.ContentType("name", "third/type");
            first.isBasedOn = second;
            collection = openminds.Collection(first);
            second.isBasedOn = third;
            third.isBasedOn = first;

            collection.updateLinks()

            testCase.verifyEqual(length(collection), 3)
            testCase.verifyTrue(collection.contains(third))
        end

        function testNodeSharingIdentifierWithNodeBeingAddedIsWalked(testCase)
        % A node is skipped as a cycle only if it is the same object as a
        % node being added. A different object with the same identifier
        % is walked, so the nodes it links are added.

            first = openminds.core.ContentType("name", "first/type");
            second = openminds.core.ContentType("name", "second/type");
            sameIdentifier = openminds.core.ContentType("name", "same-identifier/type");
            last = openminds.core.ContentType("name", "last/type");
            sameIdentifier.id = first.id;
            first.isBasedOn = second;
            second.isBasedOn = sameIdentifier;
            sameIdentifier.isBasedOn = last;

            collection = openminds.Collection(first);

            testCase.verifyTrue(collection.contains(last))
        end

        function testCollectionIsUsableAfterErrorDuringWalk(testCase)
        % An error while the links of a node are added must not leave
        % that node marked as being added: adding it again after the
        % cause is fixed adds it and its linked nodes. A node with two
        % identifiers makes addNode throw.

            first = openminds.core.ContentType("name", "first/type");
            second = openminds.core.ContentType("name", "second/type");
            first.isBasedOn = second;
            second.isBasedOn = first;
            validIdentifier = second.id;
            second.id = ["_:a", "_:b"];
            collection = openminds.Collection();

            testCase.verifyError(@() collection.add(first), ?MException)

            second.id = validIdentifier;
            collection.add(first)

            testCase.verifyEqual(length(collection), 2)
            testCase.verifyTrue(collection.contains(first))
            testCase.verifyTrue(collection.contains(second))
        end
    end

    methods (Test) % References
        function testReferenceWithControlledInstanceIriIsNotANode(testCase)
        % A reference is not a node, whatever its identifier looks like.
        % One that carries a controlled-instance IRI must not be admitted
        % through the controlled-instance path either, which is open only
        % while controlled instances are added to a collection.

            original = openminds.getpref('AddControlledInstanceToCollection');
            testCase.addTeardown(@() openminds.setpref( ...
                'AddControlledInstanceToCollection', original));
            openminds.setpref('AddControlledInstanceToCollection', true);

            datasetVersion = openminds.core.DatasetVersion("shortName", "with-reference");
            datasetVersion.keyword = openminds.internal.MixedTypeReference( ...
                "https://openminds.om-i.org/instances/singleColor/#98D6F9");

            collection = openminds.Collection(datasetVersion);

            testCase.verifyEqual(length(collection), 1)
            testCase.verifyWarningFree(@() collection.save(fullfile(pwd, "with_reference.jsonld")))
        end
    end

    methods (Test)
        function testCreateEmptyCollection(testCase)
            % Test creating an empty collection
            collection = openminds.Collection();
            testCase.verifyEqual(length(collection), 0);
            testCase.verifyEqual(collection.Name, "");
            testCase.verifyEqual(collection.Description, "");
        end
        
        function testCreateCollectionWithNameAndDescription(testCase)
            % Test creating a collection with name and description
            collection = openminds.Collection('Name', "Test Collection", ...
                'Description', "A test collection");
            testCase.verifyEqual(collection.Name, "Test Collection");
            testCase.verifyEqual(collection.Description, "A test collection");
        end
        
        function testCreateCollectionWithInstances(testCase)
            % Test creating a collection with instances
            [person, affiliation] = personWithOneAffiliation();

            if ommtest.oneoffs.currentSchemaMajorVersion() >= 5
                collection = openminds.Collection(person, affiliation);
                expectedNumNodes = 6;
                % Person, ContactInformation, ORCID, Affiliation, Organization, RORID
            else
                collection = openminds.Collection(person);
                expectedNumNodes = 5;
                % Person, ContactInformation, Organization, ORCID, RORID
            end

            testCase.verifyEqual(length(collection), expectedNumNodes);

            testCase.verifyTrue(collection.isKey(person.id));
        end
        
        function testAddNodeWithoutLinks(testCase)
            % Test adding a node without links
            collection = openminds.Collection();
            person = openminds.core.Person(...
                'familyName', "Doe", ...
                'givenName', "Jane");
            
            collection.add(person);
            
            testCase.verifyEqual(length(collection), 1); % Person
            testCase.verifyTrue(collection.isKey(person.id));
        end
        
        function testAddNodeWithLinkedType(testCase)
            % Test adding a node with linked types
            collection = openminds.Collection();
            [person, affiliation] = personWithOneAffiliation();

            if ommtest.oneoffs.currentSchemaMajorVersion() >= 5
                collection.add(affiliation);
                org = affiliation.organization;
            else
                collection.add(person);
                org = person.affiliation.memberOf;
            end
            
            % Verify that the linked nodes are also added to the collection
            testCase.verifyGreaterThan(length(collection), 1);
            testCase.verifyTrue(collection.isKey(person.id));

            testCase.verifyTrue(collection.isKey(org.id));
        end
        
        function testAddNodeWithEmbeddedType(testCase)
            % Test adding a node with embedded types
            collection = openminds.Collection();

            if ommtest.oneoffs.currentSchemaMajorVersion() >= 5
                [dataset, affiliation] = CollectionTest.datasetWithOneContributorAffiliation();
                collection.add(dataset);
            else
                person = personWithOneAffiliation();
                collection.add(person);
                affiliation = person.affiliation;
            end

            % Affiliation is embedded in the containing schema, so the
            % affiliation node itself should not be stored in the collection.
            testCase.verifyFalse(collection.isKey(affiliation.id));
        end
        
        function testLength(testCase)
            % Test the length method
            collection = openminds.Collection();
            testCase.verifyEqual(length(collection), 0);
            
            org = organizationWithOneId();
            collection.add(org);
            testCase.verifyEqual(length(collection), 2); % Organization and RORID
            
            person = personWithOneAffiliation();
            collection.add(person);
            testCase.verifyGreaterThan(length(collection), 2);
        end
        
        function testIsKey(testCase)
            % Test the isKey method
            collection = openminds.Collection();
            org = organizationWithOneId();
            
            testCase.verifyFalse(collection.isKey(org.id));
            
            collection.add(org);
            testCase.verifyTrue(collection.isKey(org.id));
            testCase.verifyFalse(collection.isKey("nonexistent-id"));
        end
        
        function testContains(testCase)
            % Test the contains method
            collection = openminds.Collection();
            org = organizationWithOneId();
            
            testCase.verifyFalse(collection.contains(org));
            
            collection.add(org);
            testCase.verifyTrue(collection.contains(org));
        end
        
        function testRemoveNode(testCase)
            % Test removing a node
            collection = openminds.Collection();
            person = personWithOneAffiliation();
            
            collection.add(person);
            initialLength = length(collection);
            
            % Remove the person
            collection.remove(person);
            
            % Verify that the person is removed
            testCase.verifyEqual(length(collection), initialLength - 1);
            testCase.verifyFalse(collection.isKey(person.id));
            
            % Verify that linked nodes still remain
            contactInfo = person.contactInformation;
            testCase.verifyTrue(collection.isKey(contactInfo.id));
        end
        
        function testRemoveNodeById(testCase)
            % Test removing a node by ID
            collection = openminds.Collection();
            person = personWithOneAffiliation();
            
            collection.add(person);
            initialLength = length(collection);
            
            % Remove the person by ID
            collection.remove(person.id);
            
            % Verify that the person is removed
            testCase.verifyEqual(length(collection), initialLength - 1);
            testCase.verifyFalse(collection.isKey(person.id));
        end
        
        function testGet(testCase)
            % Test getting a node
            collection = openminds.Collection();
            org = organizationWithOneId();
            
            collection.add(org);
            
            % Get the organization
            retrievedOrg = collection.get(org.id);
            
            % Verify that the retrieved organization is the same as the original
            testCase.verifyEqual(retrievedOrg.id, org.id);
            testCase.verifyEqual( ...
                ommtest.oneoffs.organizationName(retrievedOrg), ...
                ommtest.oneoffs.organizationName(org));
        end
        
        function testHasType(testCase)
            % Test the hasType method
            collection = openminds.Collection();
            
            % Verify that the collection does not have any types
            testCase.verifyFalse(collection.hasType("Person"));
            
            % Add a person
            person = personWithOneAffiliation();
            collection.add(person);
            
            % Verify that the collection has the Person type
            testCase.verifyTrue(collection.hasType(openminds.enum.Types.Person));
        end
        
        function testList(testCase)
            % Test the list method
            collection = openminds.Collection();
            
            % Add two persons
            person1 = personWithOneAffiliation();
            person1.familyName = "Smith";
            collection.add(person1);
            
            person2 = personWithOneAffiliation();
            person2.familyName = "Johnson";
            collection.add(person2);
            
            % List all persons
            persons = collection.list("Person");
            testCase.verifyEqual(length(persons), 2);
            
            % List persons with a specific family name
            smiths = collection.list("Person", "familyName", "Smith");
            testCase.verifyEqual(length(smiths), 1);
            testCase.verifyEqual(smiths.familyName, "Smith");
        end
        
        function testUpdateLinks(testCase)
            % Test the updateLinks method
            collection = openminds.Collection();
            person = personWithOneAffiliation();
            
            % Add only the person without linked types
            collection.add(person);
            initialLength = length(collection);
            
            newContact = openminds.core.ContactInformation( ...
                "email", "john.smith@somewhere-else.org");
            person.contactInformation = newContact;
            
            % Update links
            collection.updateLinks();
            
            % Verify that linked types are added
            testCase.verifyGreaterThan(length(collection), initialLength);
            testCase.verifyTrue(collection.isKey(newContact.id));
        end
        
        function testSaveAndLoad(testCase)
            % Test saving and loading a collection
            collection = openminds.Collection();
            person = personWithOneAffiliation();
            org = organizationWithOneId();
            
            collection.add(person, org);
            
            % Save the collection to a file
            filePath = 'collection.jsonld';
            collection.save(filePath);
            
            % Verify that the file exists
            testCase.verifyTrue(isfile(filePath));
            
            % Create a new collection and load the file
            newCollection = openminds.Collection();
            newCollection.load(filePath);
            
            % Verify that the new collection has the same instances
            testCase.verifyEqual(length(newCollection), length(collection));
            testCase.verifyTrue(newCollection.isKey(person.id));
            testCase.verifyTrue(newCollection.isKey(org.id));
        end
        
        function testEmbeddedArrayOfFourSurvivesRoundTrip(testCase)
        % A multi-valued embedded property is saved without identifiers
        % and read back as a struct array. Each value must come back as a
        % node of its own, or the owning node fails the uniqueness check
        % on that property and is dropped from the loaded collection. Four
        % values, so that the array holds more than one element between
        % the first and the last.

            hashes = openminds.core.data.Hash.empty;
            for digest = ["1", "2", "3", "4"]
                hashes(end+1) = openminds.core.data.Hash( ...
                    "algorithm", "SHA-1", "digest", digest); %#ok<AGROW>
            end
            file = openminds.core.data.File("name", "data.bin", ...
                "IRI", "https://example.org/data.bin", "hash", hashes);

            filePath = 'embedded-array.jsonld';
            openminds.Collection(file).save(filePath);
            reloaded = openminds.Collection(filePath);

            testCase.assertTrue(reloaded.isKey(file.id), ...
                'The node holding the embedded values was dropped on load.')
            reloadedFile = reloaded.get(file.id);
            testCase.assertNumElements(reloadedFile.hash, 4)
            identifiers = arrayfun(@(h) string(h.id), reloadedFile.hash);
            testCase.verifyEqual(numel(unique(identifiers)), 4, ...
                'The embedded values share an identifier after loading.')
            testCase.verifyEqual([reloadedFile.hash.digest], ["1", "2", "3", "4"])
        end

        function testSaveWithMetadataStoreOption(testCase)
        % A store passed to save by name-value must be the store used.
        % This went through obj.MetadataStore instead, which is empty
        % unless the collection was constructed with one.

            personInstance = openminds.core.Person('givenName', "Store");
            collection = openminds.Collection(personInstance);

            filePath = fullfile(pwd, "via-option.jsonld"); % WorkingFolderFixture cwd
            fileStore = openminds.internal.FileMetadataStore(filePath);

            collection.save("", "MetadataStore", fileStore);

            testCase.verifyTrue(isfile(filePath), ...
                'The store passed by name-value should have been used to save.')
        end

        function testSaveToMultipleFiles(testCase)
            % Test saving a collection to multiple files
            collection = openminds.Collection();
            person = personWithOneAffiliation();
            org = organizationWithOneId();
            
            collection.add(person, org);
            
            % Save the collection to multiple files
            folderPath = 'collection';
            mkdir(folderPath);
            collection.save(folderPath);
            
            % Verify that files are created
            files = dir(fullfile(folderPath, '**', '*.jsonld'));
            testCase.verifyEqual(length(files), length(collection));
            
            % Create a new collection and load the files
            newCollection = openminds.Collection();
            newCollection.load(folderPath);
            
            % Verify that the new collection has the same instances
            testCase.verifyEqual(length(newCollection), length(collection));
            testCase.verifyTrue(newCollection.isKey(person.id));
            testCase.verifyTrue(newCollection.isKey(org.id));
        end
        
        function testLoadInstances(testCase)
            % Test the loadInstances static method
            collection = openminds.Collection();
            person = personWithOneAffiliation();
            org = organizationWithOneId();
            
            collection.add(person, org);
            expectedNumDocuments = length(collection);
            
            % Save the collection to a file
            filePath = 'collection.jsonld';
            collection.save(filePath);

            % Create a new collection from that file
            fileStore = openminds.internal.FileMetadataStore(filePath);
            newCollection = openminds.Collection.fromStore(fileStore);
            instances = newCollection.getAll();
            
            % Verify that instances are loaded
            testCase.verifyEqual(length(instances), expectedNumDocuments);
        end
        
        function testCreateCollectionFromMultipleFiles(testCase)
            % A collection constructed from several files loads each of
            % them, rather than only the first.
            firstContact = openminds.core.ContactInformation( ...
                "email", "first@example.org");
            secondContact = openminds.core.ContactInformation( ...
                "email", "second@example.org");

            firstFilePath = "first-contact.jsonld";
            secondFilePath = "second-contact.jsonld";
            openminds.internal.FileMetadataStore(firstFilePath).save(firstContact);
            openminds.internal.FileMetadataStore(secondFilePath).save(secondContact);

            collection = openminds.Collection(firstFilePath, secondFilePath);

            testCase.verifyEqual(length(collection), 2);
            testCase.verifyTrue(collection.isKey(firstContact.id));
            testCase.verifyTrue(collection.isKey(secondContact.id));
        end

        function testFolderStoreSavesScalarInstance(testCase)
            % A single instance serializes to one document rather than a
            % cell, which the folder store must still handle.
            contact = openminds.core.ContactInformation( ...
                "email", "scalar@example.org");
            metadataStore = openminds.internal.FolderMetadataStore( ...
                "scalar-folder-store");

            outputPaths = metadataStore.save(contact);

            testCase.verifyEqual(numel(outputPaths), 1);
            testCase.verifyTrue(isfile(outputPaths{1}));
        end

        function testFolderStoreOmitsBlankNodePrefixFromFilename(testCase)
            % A blank node identifier is prefixed with "_:". Both
            % characters would otherwise be sanitized into separators,
            % leaving the type and the identifier three underscores apart.
            contact = openminds.core.ContactInformation( ...
                "email", "prefix@example.org");
            metadataStore = openminds.internal.FolderMetadataStore( ...
                "blank-node-folder-store");

            outputPaths = metadataStore.save(contact);

            [~, fileName] = fileparts(outputPaths{1});
            expectedName = "ContactInformation_" + extractAfter(contact.id, "_:");
            testCase.verifyEqual(string(fileName), expectedName);

            % The identifier lives in the document, so the instance still
            % round-trips regardless of what the file is called.
            reloaded = metadataStore.load();
            testCase.verifyEqual(reloaded{1}.id, contact.id);
        end

        function testFolderStoreSavesEveryLinkedNode(testCase)
            % Saving an instance to a folder also saves everything it
            % links to, each as a file of its own, so the references in
            % the saved documents can be followed when the folder is
            % loaded again.
            identifier = openminds.core.ORCID( ...
                "identifier", "https://orcid.org/0000-0000-0000-0000");
            contact = openminds.core.ContactInformation( ...
                "email", "linked@example.org");
            person = openminds.core.Person( ...
                "digitalIdentifier", identifier, ...
                "contactInformation", contact);

            folderPath = "linked-folder-store";
            metadataStore = openminds.internal.FolderMetadataStore(folderPath);

            outputPaths = metadataStore.save(person);

            files = dir(fullfile(folderPath, "*.jsonld"));
            testCase.verifyEqual(numel(outputPaths), 3);
            testCase.verifyEqual(numel(files), 3);
            testCase.verifyTrue(any(contains(string(outputPaths), "Person_")));
            testCase.verifyTrue(any(contains(string(outputPaths), "ORCID_")));
            testCase.verifyTrue(any(contains(string(outputPaths), "ContactInformation_")));

            reloaded = metadataStore.load();
            isPerson = cellfun(@(x) isa(x, 'openminds.core.Person'), reloaded);
            reloadedPerson = reloaded{isPerson};
            testCase.verifyEqual(reloadedPerson.contactInformation.email, contact.email, ...
                'The saved link was not followed on load.');
        end

        function testFolderStoreRejectsRecursingSerializer(testCase)
            % The store names each file after the instance its document
            % came from, so a serializer that emits extra documents by
            % recursing into links on its own cannot be paired with
            % instances and is refused. Controlled instances are kept
            % out of the collection here so the serializer finds a link
            % the store did not flatten.
            testCase.setControlledInstancePreference(false)

            subject = openminds.core.Subject();
            subject.species = ommtest.helper.controlledInstance( ...
                "openminds.controlledterms.Species", "Homo sapiens");

            metadataStore = openminds.internal.FolderMetadataStore( ...
                "recursing-serializer-folder-store", "Serializer", ...
                ommtest.helper.mock.MockTextSerializer("RecursionDepth", 1));

            testCase.verifyError(@() metadataStore.save(subject), ...
                'openminds:FolderMetadataStore:DocumentCountMismatch');
        end

        function testFolderStoreFilenamesDoNotDependOnJsonLd(testCase)
            % The filename for a document is derived from the instance
            % that produced it, not by decoding the document, so a
            % serializer that is not JsonLdSerializer - such as one
            % written against an external format - still gets sensible,
            % type-based filenames, and the linked node is still saved.
            identifier = openminds.core.ORCID( ...
                "identifier", "https://orcid.org/0000-0000-0000-0000");
            person = openminds.core.Person("digitalIdentifier", identifier);

            metadataStore = openminds.internal.FolderMetadataStore( ...
                "non-jsonld-folder-store", "Serializer", ...
                ommtest.helper.mock.MockTextSerializer("RecursionDepth", 0));

            outputPaths = metadataStore.save(person);

            testCase.verifyEqual(numel(outputPaths), 2);
            testCase.verifyTrue(all(isfile(string(outputPaths))));
            testCase.verifyTrue(all(endsWith(string(outputPaths), ".mocktext")));
            testCase.verifyTrue(any(contains(string(outputPaths), "Person_")));
            testCase.verifyTrue(any(contains(string(outputPaths), "ORCID_")));
        end

        function testFolderStoreSavesColumnOfInstances(testCase)
            % Collection.getAll returns a column cell, so the instances a
            % store is given are often column-shaped. Each, with its
            % links, is saved whatever the shape.
            firstPerson = openminds.core.Person("givenName", "A", ...
                "digitalIdentifier", openminds.core.ORCID( ...
                "identifier", "https://orcid.org/0000-0000-0000-0001"));
            secondPerson = openminds.core.Person("givenName", "B", ...
                "digitalIdentifier", openminds.core.ORCID( ...
                "identifier", "https://orcid.org/0000-0000-0000-0002"));

            metadataStore = openminds.internal.FolderMetadataStore( ...
                "column-folder-store");

            outputPaths = metadataStore.save({firstPerson; secondPerson});

            testCase.verifyEqual(numel(outputPaths), 4);
            testCase.verifyEqual(nnz(contains(string(outputPaths), "Person_")), 2);
            testCase.verifyEqual(nnz(contains(string(outputPaths), "ORCID_")), 2);
        end

        function testFolderStoreWritesUnresolvedLinkAsReference(testCase)
            % A link to a node that is not present, held as an untyped
            % reference, is written as a reference in the linking document
            % and gets no file of its own.
            referenceIRI = "https://graph.example/instances/doi-001";
            dataset = openminds.core.Dataset("fullName", "D");
            dataset.digitalIdentifier = openminds.internal.MixedTypeReference(referenceIRI);

            metadataStore = openminds.internal.FolderMetadataStore( ...
                "unresolved-link-folder-store");

            outputPaths = metadataStore.save(dataset);

            testCase.verifyEqual(numel(outputPaths), 1);
            testCase.verifyTrue(contains(string(outputPaths{1}), "Dataset_"));
            testCase.verifyTrue(contains(fileread(outputPaths{1}), referenceIRI));
        end

        function testUnresolvedLinkIsNotANode(testCase)
            % An untyped reference to a node that is not present is a
            % placeholder, not a node: it is not counted, and saving the
            % collection to a single file writes it as a reference in the
            % linking document rather than failing on it.
            referenceIRI = "https://graph.example/instances/doi-001";
            dataset = openminds.core.Dataset("fullName", "D");
            dataset.digitalIdentifier = openminds.internal.MixedTypeReference(referenceIRI);

            collection = openminds.Collection(dataset);
            testCase.verifyEqual(length(collection), 1);

            filePath = "unresolved-link-collection.jsonld";
            collection.save(filePath);

            document = fileread(filePath);
            testCase.verifyTrue(contains(document, referenceIRI));
            testCase.verifyFalse(contains(document, "MixedTypeReference"));
        end

        function testTypedReferenceInMixedTypePropertyKeepsItsType(testCase)
            % A reference of known type gets no document of its own, so in
            % a property that allows several types the link carries the
            % type, and the reference reloads as a reference of that type.
            referenceIRI = "https://graph.example/instances/doi-001";
            dataset = openminds.core.Dataset("fullName", "D");
            dataset.digitalIdentifier = openminds.core.DOI("id", referenceIRI, "IsReference", true);

            filePath = "typed-reference-collection.jsonld";
            openminds.Collection(dataset).save(filePath);

            document = fileread(filePath);
            testCase.verifyNotEmpty(regexp(document, ...
                '"@type":\s*"https://openminds.om-i.org/types/DOI"', 'once'))

            loaded = openminds.Collection(filePath);
            testCase.verifyEqual(length(loaded), 1)
            value = loaded.list("Dataset").digitalIdentifier;
            testCase.verifyClass(value, "openminds.core.digitalidentifier.DOI")
            testCase.verifyEqual(value.id, referenceIRI)
            testCase.verifyTrue(value.IsReference)
        end

        function testTypedReferenceInSingleTypePropertyIsWrittenWithoutType(testCase)
            % A property that allows one type has the type from its
            % declaration, so the link carries the identifier alone.
            referenceIRI = "https://graph.example/instances/contact-001";
            person = openminds.core.Person("givenName", "Ada");
            person.contactInformation = openminds.core.ContactInformation( ...
                "id", referenceIRI, "IsReference", true);

            filePath = "single-type-reference-collection.jsonld";
            openminds.Collection(person).save(filePath);

            document = fileread(filePath);
            testCase.verifyEmpty(regexp(document, ...
                '"@type":\s*"https://openminds.om-i.org/types/ContactInformation"', 'once'))
        end

        function testUnresolvedControlledInstanceLinkIsNotANode(testCase)
            % A link of unknown type to a controlled instance that the
            % instance library does not have is read as a reference. With
            % controlled instances added to collections, it is still not a
            % node, so saving writes it as a reference instead of failing
            % on it. Reading it warned already, so adding it does not.
            testCase.setControlledInstancePreference(true)
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                "openMINDS:MixedTypeSet:ControlledInstanceNotFound"));

            atlasVersion = openminds.sands.atlas.AnatomicalAtlasVersion();
            atlasVersion.usageCondition = struct("at_id", testCase.MissingLicenseIRI);
            testCase.assertClass(atlasVersion.usageCondition(1), "openminds.internal.MixedTypeReference")

            collection = testCase.verifyWarningFree(@() openminds.Collection(atlasVersion));
            document = testCase.saveCollection(collection, "unresolved-controlled-instance.jsonld");

            testCase.verifyEqual(length(collection), 1);
            testCase.verifyTrue(contains(document, testCase.MissingLicenseIRI));
            testCase.verifyFalse(contains(document, "MixedTypeReference"));
        end

        function testLinkToLibraryInstanceOfDisallowedTypeSurvivesReload(testCase)
            % A link to a library instance of a type the property does not
            % accept is read as a reference and written back as it was.
            speciesIRI = testCase.HomoSapiensIRI;
            document = ['{"@context": {"@vocab": "https://openminds.om-i.org/props/"}, ', ...
                '"@graph": [{"@id": "_:atlas-version-1", ', ...
                '"@type": "https://openminds.om-i.org/types/AnatomicalAtlasVersion", ', ...
                '"shortName": "x", "usageCondition": {"@id": "', char(speciesIRI), '"}}]}'];
            filePath = fullfile(pwd, "disallowed-library-link.jsonld");
            writelines(document, filePath)
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                ["openMINDS:MixedTypeSet:ControlledInstanceNotFound", ...
                "openMINDS:Deserializer:DisallowedLinks"]));

            collection = openminds.Collection(filePath);
            savedDocument = testCase.saveCollection(collection, "disallowed-library-link-saved.jsonld");

            testCase.verifyEqual(length(collection), 1)
            testCase.verifyTrue(contains(savedDocument, speciesIRI))
            testCase.verifyFalse(contains(savedDocument, """Homo sapiens"""))
        end

        function testTypedControlledReferenceBecomesLibraryInstance(testCase)
            % With controlled instances added to collections, a typed
            % reference to one is replaced by the instance from the
            % library, so the saved node has the instance's properties.
            testCase.setControlledInstancePreference(true)
            subject = openminds.core.Subject("lookupLabel", "S");
            subject.species = openminds.controlledterms.Species( ...
                "id", testCase.HomoSapiensIRI, "IsReference", true);

            document = testCase.saveCollection(openminds.Collection(subject), "typed-reference.jsonld");

            testCase.verifyTrue(contains(document, """name"": ""Homo sapiens"""));
        end

        function testLibraryInstanceIsAddedWithoutItsLinks(testCase)
            % The library instance for a reference is the node, but the
            % instances it links to are not: its links are written as
            % identifiers. The atlas version links to 1287 parcellation
            % entity versions through its terminology.
            testCase.setControlledInstancePreference(true)
            atlasVersion = openminds.sands.atlas.AnatomicalAtlasVersion( ...
                "id", testCase.AtlasVersionIRI, "IsReference", true);
            collection = openminds.Collection(atlasVersion);

            document = testCase.saveCollection(collection, "atlas-version.jsonld");

            testCase.verifyEqual(length(collection), 1);
            testCase.verifyTrue(contains(document, """versionIdentifier"": ""CCFv3, 2015"""));
            testCase.verifyTrue(contains(document, testCase.ParcellationEntityVersionIRI));
            testCase.verifyFalse(contains(document, "https://openminds.om-i.org/types/ParcellationEntityVersion"));
        end

        function testTypedControlledTermReferenceNotInLibraryStaysLink(testCase)
            % The library has no controlled term with this name, so the
            % reference stays a link. The collection warns about it once:
            % not again for a second instance linking to it, and not again
            % when the links are updated.
            testCase.setControlledInstancePreference(true)
            referenceIRI = "https://openminds.om-i.org/instances/species/notInTheLibrary";
            firstSubject = openminds.core.Subject("lookupLabel", "S1");
            firstSubject.species = openminds.controlledterms.Species( ...
                "id", referenceIRI, "IsReference", true);
            secondSubject = openminds.core.Subject("lookupLabel", "S2");
            secondSubject.species = openminds.controlledterms.Species( ...
                "id", referenceIRI, "IsReference", true);

            collection = testCase.verifyWarning(@() openminds.Collection(firstSubject), ...
                "openMINDS:Collection:ControlledInstanceNotFound");
            testCase.verifyWarningFree(@() collection.add(secondSubject));
            testCase.verifyWarningFree(@() collection.updateLinks());

            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                "openMINDS:Collection:ControlledInstanceNotFound"));
            document = testCase.saveCollection(collection, "typed-reference-not-in-library.jsonld");

            testCase.verifyEqual(length(collection), 2);
            testCase.verifyTrue(contains(document, referenceIRI));
        end

        function testTypedLibraryReferenceNotInLibraryStaysLink(testCase)
            % A type that is not a controlled term, such as License, is
            % taken from the library by fromName, which errors for a name
            % the library does not have. The reference stays a link, and
            % adding it warns.
            testCase.setControlledInstancePreference(true)
            atlasVersion = openminds.sands.atlas.AnatomicalAtlasVersion();
            atlasVersion.usageCondition = openminds.core.data.License( ...
                struct("at_id", testCase.MissingLicenseIRI));

            collection = testCase.verifyWarning(@() openminds.Collection(atlasVersion), ...
                "openMINDS:Collection:ControlledInstanceNotFound");

            testCase.verifyEqual(length(collection), 1);
        end

        function testUntypedReferenceOfAnotherTypeIsNotANode(testCase)
            % The property allows License and UsageAgreement, and the IRI
            % names a Species, so the link is read as a reference of
            % unknown type. It is not a node, so the saved document holds
            % no Species that the property cannot take.
            testCase.setControlledInstancePreference(true)
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                "openMINDS:MixedTypeSet:ControlledInstanceNotFound"));

            atlasVersion = openminds.sands.atlas.AnatomicalAtlasVersion();
            atlasVersion.usageCondition = struct("at_id", testCase.HomoSapiensIRI);
            testCase.assertClass(atlasVersion.usageCondition(1), "openminds.internal.MixedTypeReference")

            collection = testCase.verifyWarningFree(@() openminds.Collection(atlasVersion));
            document = testCase.saveCollection(collection, "untyped-reference-of-another-type.jsonld");

            testCase.verifyEqual(length(collection), 1);
            testCase.verifyTrue(contains(document, testCase.HomoSapiensIRI));
            testCase.verifyFalse(contains(document, "Homo sapiens"));
        end

        function testTypedReferenceOfAnotherTypeStaysLink(testCase)
            % The reference is a License, and the IRI names a Species in
            % the library. The reference stays a link, so the saved
            % document holds no Species that the property cannot take,
            % and adding it warns.
            testCase.setControlledInstancePreference(true)
            atlasVersion = openminds.sands.atlas.AnatomicalAtlasVersion();
            atlasVersion.usageCondition = openminds.core.data.License( ...
                "id", testCase.HomoSapiensIRI, "IsReference", true);

            collection = testCase.verifyWarning(@() openminds.Collection(atlasVersion), ...
                "openMINDS:Collection:ControlledInstanceTypeMismatch");
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                "openMINDS:Collection:ControlledInstanceTypeMismatch"));
            document = testCase.saveCollection(collection, "typed-reference-of-another-type.jsonld");

            testCase.verifyEqual(length(collection), 1);
            testCase.verifyTrue(contains(document, testCase.HomoSapiensIRI));
            testCase.verifyFalse(contains(document, "Homo sapiens"));
        end

        function testReferenceUnderOtherIdentifierStaysLink(testCase, OtherHomoSapiensIRI)
            % The library holds the instance under HomoSapiensIRI. The
            % subject links to it by another identifier, so a node under
            % the library's identifier is not the node the link names. The
            % reference stays a link, and adding it warns, naming the
            % library's identifier.
            testCase.setControlledInstancePreference(true)
            subject = openminds.core.Subject("lookupLabel", "S");
            subject.species = openminds.controlledterms.Species( ...
                "id", OtherHomoSapiensIRI, "IsReference", true);

            collection = testCase.verifyWarning(@() openminds.Collection(subject), ...
                "openMINDS:Collection:ControlledInstanceIdentifierMismatch");
            warningMessage = lastwarn();
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                "openMINDS:Collection:ControlledInstanceIdentifierMismatch"));
            document = testCase.saveCollection(collection, "reference-under-other-identifier.jsonld");

            testCase.verifySubstring(warningMessage, testCase.HomoSapiensIRI);
            testCase.verifyEqual(length(collection), 1);
            testCase.verifyTrue(contains(document, OtherHomoSapiensIRI));
            testCase.verifyFalse(contains(document, testCase.HomoSapiensIRI));
        end

        function testControlledReferenceStaysLinkWhenPreferenceIsOff(testCase)
            testCase.setControlledInstancePreference(false)
            subject = openminds.core.Subject("lookupLabel", "S");
            subject.species = openminds.controlledterms.Species( ...
                "id", testCase.HomoSapiensIRI, "IsReference", true);

            collection = openminds.Collection(subject);
            document = testCase.saveCollection(collection, "reference-preference-off.jsonld");

            testCase.verifyEqual(length(collection), 1);
            testCase.verifyTrue(contains(document, testCase.HomoSapiensIRI));
            testCase.verifyFalse(contains(document, "Homo sapiens"));
        end

        function testControlledReferenceRoundTripIsStable(testCase)
            % Saving writes the library instance; loading that file and
            % saving again writes the same document.
            testCase.setControlledInstancePreference(true)
            subject = openminds.core.Subject("lookupLabel", "S");
            subject.species = openminds.controlledterms.Species( ...
                "id", testCase.HomoSapiensIRI, "IsReference", true);

            firstDocument = testCase.saveCollection(openminds.Collection(subject), "first.jsonld");
            reloaded = openminds.Collection("first.jsonld");
            secondDocument = testCase.saveCollection(reloaded, "second.jsonld");

            testCase.verifyEqual(sort(splitlines(string(secondDocument))), ...
                sort(splitlines(string(firstDocument))));
        end

        function testReferenceToTermMissingFromLibrarySurvivesReload(testCase)
            % A reference to an openMINDS instance IRI whose name the
            % library lacks, such as a term of a newer library, keeps its
            % identifier on a save and a load, and is still not a node.
            testCase.setControlledInstancePreference(true)
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                ["openMINDS:ControlledTerm:UnknownInstanceName", ...
                "openMINDS:Collection:ControlledInstanceNotFound", ...
                "openMINDS:Deserializer:UnresolvedLinks"]));
            missingTermIRI = "https://openminds.om-i.org/instances/subjectAttribute/notInLibrary";
            state = openminds.core.SubjectGroupState("lookupLabel", "s");
            state.attribute = openminds.controlledterms.SubjectAttribute( ...
                "id", missingTermIRI, "IsReference", true);
            collection = openminds.Collection(state);

            testCase.saveCollection(collection, "missing-term.jsonld");
            reloaded = openminds.Collection("missing-term.jsonld");

            testCase.verifyEqual(length(reloaded), length(collection))
            attribute = reloaded.list("SubjectGroupState").attribute;
            testCase.verifyEqual(attribute.id, missingTermIRI)
            testCase.verifyTrue(attribute.IsReference)
        end

        function testLinkToTermMissingFromLibraryKeepsItsIdentifier(testCase)
            % A link to an openMINDS instance IRI whose name the library
            % lacks, in a property that allows several types, is kept as
            % a reference with that IRI, not replaced by an empty term.
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                "openMINDS:MixedTypeSet:ControlledInstanceNotFound"));
            missingTermIRI = "https://openminds.om-i.org/instances/species/notInTheLibrary";
            subject = openminds.core.Subject();
            subject.species = struct("at_id", missingTermIRI);

            testCase.verifyClass(subject.species(1), "openminds.internal.MixedTypeReference")
            testCase.verifyEqual(subject.species(1).id, missingTermIRI)
        end

        function testLinkToUserDefinedTermIsWiredByItsIdentifier(testCase, UserTermIdentifier)
            % A term a user defined is a node of the document. A link to it
            % by an identifier the library cannot look up, an openMINDS
            % instance IRI with an unknown name or an identifier without a
            % scheme, is wired to that node on reload.
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                "openMINDS:ControlledTerm:UnknownInstanceName"));
            state = openminds.core.SubjectGroupState("lookupLabel", "s");
            state.attribute = openminds.controlledterms.SubjectAttribute( ...
                "name", "customTerm", "id", UserTermIdentifier);
            collection = openminds.Collection(state);

            testCase.saveCollection(collection, "user-term.jsonld");
            reloaded = openminds.Collection("user-term.jsonld");

            testCase.verifyEqual(length(reloaded), length(collection))
            attribute = reloaded.list("SubjectGroupState").attribute;
            term = reloaded.list("SubjectAttribute");
            testCase.verifyEqual(attribute.id, UserTermIdentifier)
            testCase.verifySameHandle(attribute, term)
            testCase.verifyEqual(term.name, "customTerm")
        end

        function testTypedReferenceSurvivesRoundTrip(testCase)
            % A reference whose type is known is still a reference, not a
            % node with no properties. It gets no file of its own, so
            % loading the folder again gives back a reference rather than
            % an empty node that the reference silently turned into.
            referenceIRI = "https://graph.example/instances/contact-001";
            person = openminds.core.Person("givenName", "A");
            person.contactInformation = openminds.core.ContactInformation( ...
                "id", referenceIRI, "IsReference", true);

            metadataStore = openminds.internal.FolderMetadataStore( ...
                "typed-reference-folder-store");

            outputPaths = metadataStore.save(person);
            testCase.verifyEqual(numel(outputPaths), 1);
            testCase.verifyTrue(contains(string(outputPaths{1}), "Person_"));

            reloaded = metadataStore.load();
            testCase.assertEqual(numel(reloaded), 1);
            reloadedLink = reloaded{1}.contactInformation;
            testCase.verifyTrue(reloadedLink.isReference());
            testCase.verifyEqual(string(reloadedLink.id), referenceIRI);
        end

        function testControlledTermReferenceSurvivesRoundTrip(testCase)
            % A reference to a controlled term in another graph is written
            % as a link with only its identifier. Reading that link back
            % gives a reference again, not an empty term that the
            % collection counts as a node.
            referenceIRI = "https://kg.ebrains.eu/api/instances/00000000-0000-4000-8000-000000000000";
            state = openminds.core.SubjectGroupState("lookupLabel", "S");
            state.attribute = openminds.controlledterms.SubjectAttribute( ...
                "id", referenceIRI, "IsReference", true);

            collection = openminds.Collection(state);
            collection.save("term-reference.jsonld");

            reloaded = openminds.Collection("term-reference.jsonld");
            testCase.verifyEqual(length(reloaded), length(collection));

            reloadedState = reloaded.list("SubjectGroupState");
            testCase.verifyTrue(reloadedState.attribute.isReference());
            testCase.verifyEqual(string(reloadedState.attribute.id), referenceIRI);

            reloaded.save("term-reference-resaved.jsonld");
            testCase.verifyEqual( ...
                testCase.readAttributeLink("term-reference-resaved.jsonld"), ...
                testCase.readAttributeLink("term-reference.jsonld"));
        end

        function testLinkToUserDefinedTermIsWiredOnReload(testCase)
            % A term that is not in the instance library is written as a
            % node of the document, and the instance that uses it links to
            % it by its blank node identifier. Reading the document wires
            % the link to that node instead of adding a second, empty term.
            state = openminds.core.SubjectGroupState("lookupLabel", "S");
            state.attribute = openminds.controlledterms.SubjectAttribute("name", "customTerm");

            collection = openminds.Collection(state);
            collection.save("user-defined-term.jsonld");

            reloaded = openminds.Collection("user-defined-term.jsonld");
            testCase.verifyEqual(length(reloaded), length(collection));

            reloadedTerm = reloaded.list("SubjectGroupState").attribute;
            testCase.verifyFalse(reloadedTerm.isReference());
            testCase.verifyEqual(reloadedTerm.name, "customTerm");
            testCase.verifyEqual(string(reloadedTerm.id), string(state.attribute.id));
            testCase.verifyTrue(reloaded.get(reloadedTerm.id) == reloadedTerm);
        end

        function testReferenceIsCreatedExplicitly(testCase)
            % A reference is made by asking for one. An id alone, whatever
            % it looks like, makes a node.
            iri = "https://graph.example/instances/person-001";

            reference = openminds.core.Person("id", iri, "IsReference", true);
            testCase.verifyTrue(reference.isReference());
            testCase.verifyEqual(string(reference.id), iri);

            node = openminds.core.Person("id", iri);
            testCase.verifyFalse(node.isReference());

            testCase.verifyError( ...
                @() openminds.core.Person("id", iri, "givenName", "A", "IsReference", true), ...
                'openMINDS:Schema:ReferenceWithProperties');
            testCase.verifyError( ...
                @() openminds.core.Person("IsReference", true), ...
                'openMINDS:Schema:ReferenceWithProperties');
        end

        function testPopulatedNodeCannotBecomeReference(testCase)
            % The flag can be set after construction, but a node that
            % holds values is refused: marking it would make a collection
            % skip it and the next save drop it silently. An id-only node
            % may still become a reference, and a reference may become a
            % node.
            iri = "https://graph.example/instances/person-001";

            populated = openminds.core.Person("id", iri, "givenName", "Ada");
            testCase.verifyError(@() populated.set("IsReference", true), ...
                'openMINDS:Schema:ReferenceWithProperties');
            testCase.verifyFalse(populated.isReference());

            idOnly = openminds.core.Person("id", iri);
            idOnly.set("IsReference", true);
            testCase.verifyTrue(idOnly.isReference());

            idOnly.set("IsReference", false);
            testCase.verifyFalse(idOnly.isReference());
        end

        function testReferenceToTypeWithScalarNumberProperty(testCase)
            % A scalar number that is not set is empty, so a type that has
            % one is made into a reference from an id alone, by name-value
            % pairs or from a struct.
            iri = "https://graph.example/instances/value-001";
            typeNames = [ ...
                "openminds.core.QuantitativeValue", ...
                "openminds.core.QuantitativeValueRange", ...
                "openminds.core.GeoCoordinates", ...
                "openminds.computation.ModelValidation"];

            for typeName = typeNames
                reference = feval(typeName, "id", iri, "IsReference", true);
                testCase.verifyTrue(reference.isReference(), typeName);
                testCase.verifyEqual(string(reference.id), iri, typeName);
            end

            fromStruct = openminds.computation.ModelValidation(struct("at_id", iri));
            testCase.verifyTrue(fromStruct.isReference());
        end

        function testNodeWithNumberValueCannotBecomeReference(testCase)
            % A scalar number that is set counts as a property value. 0 is
            % a value like any other: only an empty number is unset.
            iri = "https://graph.example/instances/value-001";

            for value = [5, 0]
                quantitativeValue = openminds.core.QuantitativeValue("id", iri);
                quantitativeValue.value = value;

                testCase.verifyError(@() quantitativeValue.set("IsReference", true), ...
                    'openMINDS:Schema:ReferenceWithProperties', ...
                    sprintf("value = %d", value));
            end
        end

        function testNodeCreatedWithAnIriIsSaved(testCase)
            % Creating a node with a chosen IRI and filling it in afterwards
            % is how instances bound for an external graph are made. Such
            % a node must be counted and saved, not mistaken for a
            % reference and dropped.
            person = openminds.core.Person("id", "https://graph.example/instances/person-001");
            person.givenName = "Ada";

            collection = openminds.Collection(person);
            testCase.verifyEqual(length(collection), 1);

            filePath = "iri-node-collection.jsonld";
            collection.save(filePath);
            testCase.verifyTrue(contains(fileread(filePath), "Ada"));
        end

        function testSaveEmptyCollection(testCase)
            % A collection with no nodes still saves, giving an empty
            % collection document.
            collection = openminds.Collection();
            filePath = "empty-collection.jsonld";

            outputPaths = collection.save(filePath);

            testCase.verifyTrue(isfile(filePath));
            testCase.verifyEqual(string(outputPaths{1}), filePath);
        end

        function testFileStoreRoundTripsSupplementaryCharacters(testCase)
            % A character outside the Basic Multilingual Plane is encoded
            % as four bytes in UTF-8 and must survive a write and a read
            % through the store.
            brainEmoji = char([55358 56800]); % U+1F9E0 as a surrogate pair
            givenName = "Mät " + brainEmoji;
            person = openminds.core.Person("givenName", givenName);
            metadataStore = openminds.internal.FileMetadataStore( ...
                "supplementary-characters.jsonld");

            metadataStore.save(person);
            reloaded = metadataStore.load();

            testCase.verifyEqual(reloaded{1}.givenName, givenName);
        end

        function testFileStoreSavesEveryLinkedNode(testCase)
            % Saving an instance to a file also saves everything it links
            % to, as nodes of the same file, so the references in the
            % saved document can be followed when the file is loaded again.
            identifier = openminds.core.ORCID( ...
                "identifier", "https://orcid.org/0000-0000-0000-0000");
            contact = openminds.core.ContactInformation( ...
                "email", "linked@example.org");
            person = openminds.core.Person( ...
                "digitalIdentifier", identifier, ...
                "contactInformation", contact);

            metadataStore = openminds.internal.FileMetadataStore("linked-file-store.jsonld");

            metadataStore.save(person);
            reloaded = metadataStore.load();

            testCase.verifyEqual(numel(reloaded), 3);
            isPerson = cellfun(@(x) isa(x, 'openminds.core.Person'), reloaded);
            reloadedPerson = reloaded{isPerson};
            testCase.verifyEqual(reloadedPerson.contactInformation.email, contact.email, ...
                'The saved link was not followed on load.');
            testCase.verifyClass(reloadedPerson.digitalIdentifier, 'openminds.core.ORCID', ...
                'The saved mixed-type link was not followed on load.');
        end

        function testSaveInstances(testCase)
            % Tests saving instances with MetadataStore
            person = personWithOneAffiliation();
            org = organizationWithOneId();
            collection = openminds.Collection(person, org);
            expectedNumDocuments = length(collection);
            
            % Save instances to a file
            filePath = 'instances.jsonld';
            metadataStore = openminds.internal.FileMetadataStore(filePath);
            metadataStore.save({person, org});
            
            testCase.verifyTrue(isfile(filePath));

            instances = metadataStore.load();
            
            % Verify that instances are loaded
            testCase.verifyEqual(length(instances), expectedNumDocuments);
        end
        
        % % function testGetBlankNodeIdentifier(testCase)
        % %     % Test the getBlankNodeIdentifier method
        % %     collection = openminds.Collection();
        % % 
        % %     % Get a blank node identifier using reflection
        % %     identifier = collection.getBlankNodeIdentifier();
        % % 
        % %     % Verify that the identifier is a string and starts with "_:"
        % %     testCase.verifyTrue(isstring(identifier) || ischar(identifier));
        % %     testCase.verifyTrue(startsWith(char(identifier), '_:'));
        % % end
    end

    methods (Access = private)
        function setControlledInstancePreference(testCase, value)
            % Sets AddControlledInstanceToCollection for one test
            original = openminds.getpref('AddControlledInstanceToCollection');
            testCase.addTeardown(@() openminds.setpref( ...
                'AddControlledInstanceToCollection', original));
            openminds.setpref('AddControlledInstanceToCollection', value);
        end

        function document = saveCollection(~, collection, filePath)
            collection.save(filePath);
            document = fileread(filePath);
        end
    end

    methods (Static, Access = private)
        function [dataset, affiliation] = datasetWithOneContributorAffiliation()
            [person, affiliation] = personWithOneAffiliation();
            contribution = openminds.core.Contribution( ...
                "contributor", person, ...
                "type", openminds.controlledterms.ContributionType( ...
                    [], "name", "authoring"));

            dataset = openminds.core.Dataset( ...
                "contribution", contribution, ...
                "contributorAffiliation", affiliation, ...
                "description", "Test dataset", ...
                "fullName", "Test dataset", ...
                "shortName", "test-dataset");
        end

        function link = readAttributeLink(filePath)
            % The attribute value written for the one SubjectGroupState in
            % a collection document.
            document = jsondecode(fileread(filePath));
            nodes = document.x_graph;
            if isstruct(nodes)
                nodes = num2cell(nodes);
            end
            isState = cellfun(@(node) endsWith(node.x_type, "/SubjectGroupState"), nodes);
            link = nodes{isState}.attribute;
        end
    end
end

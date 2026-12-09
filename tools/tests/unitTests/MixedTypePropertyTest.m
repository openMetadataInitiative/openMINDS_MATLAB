classdef MixedTypePropertyTest < matlab.unittest.TestCase
% MixedTypePropertyTest - How a mixed type property reads, displays, takes
% assignments and raises change events
%
%   A property that allows several types holds a mixed type set. Indexing
%   the set hands out the instances themselves, as one array when they
%   share a type, and dot indexing forwards to them, so the property reads
%   and writes like an array of its instances whatever types it holds.

    properties (Constant)
        PersonClass = "openminds.core.actors.Person"
        OrganizationClass = "openminds.core.actors.Organization"
    end

    methods (Test) % Reading
        function testPropertyHoldsASet(testCase)
            contribution = testCase.contributionWith(testCase.twoPersons());

            testCase.verifyTrue(openminds.utility.isMixedInstance(contribution.contributor))
            testCase.verifyLength(contribution.contributor, 2)
        end

        function testHomogeneousListIndexesAsAnArray(testCase)
            contribution = testCase.contributionWith(testCase.twoPersons());

            testCase.verifyClass(contribution.contributor(:), testCase.PersonClass)
            testCase.verifyClass(contribution.contributor(1), testCase.PersonClass)
            testCase.verifyEqual([contribution.contributor.givenName], ["Ada", "Alan"])
        end

        function testEmptyListIsTheEmptySet(testCase)
            contribution = openminds.core.Contribution();

            testCase.verifyEmpty(contribution.contributor)
            testCase.verifyTrue(openminds.utility.isMixedInstance(contribution.contributor))
        end

        function testHeterogeneousElementIsTheInstance(testCase)
            contribution = testCase.contributionWith(testCase.personAndOrganization());

            testCase.verifyClass(contribution.contributor(1), testCase.PersonClass)
            testCase.verifyClass(contribution.contributor(2), testCase.OrganizationClass)
            testCase.verifyEqual(contribution.contributor(1).givenName, "Ada")
            testCase.verifyEqual(contribution.contributor(2).name, "Bletchley Park")
        end

        function testHeterogeneousSelectionStaysASet(testCase)
            contribution = testCase.contributionWith(testCase.personAndOrganization());

            testCase.verifyTrue(openminds.utility.isMixedInstance(contribution.contributor(1:2)))
            testCase.verifyLength(contribution.contributor(1:2), 2)
        end

        function testHeterogeneousElementMethodIsTheInstanceMethod(testCase)
            contribution = testCase.contributionWith(testCase.personAndOrganization());

            testCase.verifyEqual(contribution.contributor(2).getTypeIRI(), ...
                openminds.core.Organization.X_TYPE)
        end

        function testScalarPropertyIndexesAsTheInstance(testCase)
            datasetVersion = openminds.core.DatasetVersion();
            datasetVersion.digitalIdentifier = openminds.core.DOI( ...
                "identifier", "https://doi.org/10.1234/abc");

            testCase.verifyClass(datasetVersion.digitalIdentifier(1), "openminds.core.digitalidentifier.DOI")
            testCase.verifyEqual(datasetVersion.digitalIdentifier.identifier, ...
                "https://doi.org/10.1234/abc")
        end

        function testReadingThroughEmptyPropertyIsRefused(testCase)
            contribution = openminds.core.Contribution();

            testCase.verifyError(@() readGivenNameThrough(contribution), ...
                'openMINDS:MixedTypeSet:ReadingFromEmptyList')
            testCase.verifyEmpty([contribution.contributor.givenName])
        end

        function testForLoopYieldsInstances(testCase)
            contribution = testCase.contributionWith(testCase.personAndOrganization());

            classes = strings(1, 0);
            for instance = contribution.contributor
                classes(end+1) = class(instance); %#ok<AGROW>
            end
            testCase.verifyEqual(classes, [testCase.PersonClass, testCase.OrganizationClass])
        end
    end

    methods (Test) % Assigning
        function testAppendingAnotherTypeToHomogeneousList(testCase)
            contribution = testCase.contributionWith(testCase.twoPersons());

            contribution.contributor(end+1) = openminds.core.Organization("name", "Bletchley Park");
            testCase.verifyLength(contribution.contributor, 3)
            testCase.verifyClass(contribution.contributor(3), testCase.OrganizationClass)
        end

        function testAppendingToEmptyProperty(testCase)
            contribution = openminds.core.Contribution();

            contribution.contributor(end+1) = openminds.core.Person("givenName", "Ada");
            testCase.verifyLength(contribution.contributor, 1)
            testCase.verifyClass(contribution.contributor(1), testCase.PersonClass)
        end

        function testConcatenatingSetAndInstance(testCase)
            contribution = testCase.contributionWith(testCase.twoPersons());

            contribution.contributor = [contribution.contributor, ...
                openminds.core.Organization("name", "Bletchley Park")];
            testCase.verifyLength(contribution.contributor, 3)
        end

        function testConcatenatingInstanceAndSet(testCase)
            contribution = testCase.contributionWith(testCase.twoPersons());
            organization = openminds.core.Organization("name", "Bletchley Park");

            joined = [organization, contribution.contributor];
            testCase.verifyTrue(openminds.utility.isMixedInstance(joined))
            testCase.verifyLength(joined, 3)
            testCase.verifyClass(joined(1), testCase.OrganizationClass)
            testCase.verifyEqual(joined(3).givenName, "Alan")

            joined = [organization; contribution.contributor];
            testCase.verifyLength(joined, 3)
            testCase.verifyClass(joined(1), testCase.OrganizationClass)
        end

        function testConcatenatingInstancesStaysAnArray(testCase)
            persons = testCase.twoPersons();

            testCase.verifyClass([persons(1), persons(2)], testCase.PersonClass)
            testCase.verifySize([persons; persons], [2, 2])
        end

        function testAssignmentThroughElementReachesInstance(testCase)
            persons = testCase.twoPersons();
            contribution = testCase.contributionWith(persons);

            contribution.contributor(2).givenName = "Changed";
            testCase.verifyEqual(persons(2).givenName, "Changed")
        end

        function testAssignmentThroughHeterogeneousElementReachesInstance(testCase)
            instances = testCase.personAndOrganization();
            contribution = testCase.contributionWith(instances);

            contribution.contributor(2).name = "Changed";
            testCase.verifyEqual(instances{2}.name, "Changed")
        end

        function testDeletingAnElement(testCase)
            contribution = testCase.contributionWith(testCase.twoPersons());

            contribution.contributor(1) = [];
            testCase.verifyLength(contribution.contributor, 1)
            testCase.verifyEqual(contribution.contributor.givenName, "Alan")
        end

        function testElementOfOneSetIsAcceptedByAnother(testCase)
            source = testCase.contributionWith(testCase.personAndOrganization());
            target = openminds.core.Contribution();

            target.contributor = source.contributor(2);
            testCase.verifyClass(target.contributor(1), testCase.OrganizationClass)
        end

        function testEmptyElementOfCellAddsNoInstance(testCase)
            contribution = openminds.core.Contribution();

            contribution.contributor = {openminds.core.Person.empty};
            testCase.verifyEmpty(contribution.contributor)

            contribution.contributor = {openminds.core.Person("givenName", "Ada"), ...
                openminds.core.Organization.empty};
            testCase.verifyLength(contribution.contributor, 1)
            testCase.verifyClass(contribution.contributor(1), testCase.PersonClass)
        end

        function testTypeNotAllowedIsRefused(testCase)
            contribution = openminds.core.Contribution();

            testCase.verifyError(@() assignAt(contribution, 1, openminds.core.Subject()), ...
                'OPENMINDS_MATLAB:PropertyValidators:MustBeTypeOf')
        end

        function testGapInListIsRefused(testCase)
            contribution = testCase.contributionWith(testCase.twoPersons());

            testCase.verifyError(@() assignAt(contribution, 5, openminds.core.Person("givenName", "Grace")), ...
                'openMINDS:MixedTypeSet:GapInList')
        end

        function testSecondDimensionIsRefused(testCase)
            contribution = testCase.contributionWith(testCase.twoPersons());

            testCase.verifyError(@() assignAtRowAndColumn(contribution, 2, 1, ...
                openminds.core.Person("givenName", "Grace")), 'openMINDS:MixedTypeSet:NotAList')
            testCase.verifyLength(contribution.contributor, 2)
        end

        function testStructureWithoutIdOrTypeIsRefused(testCase)
            contribution = openminds.core.Contribution();

            testCase.verifyError(@() assignAt(contribution, 1, struct("name", "x")), ...
                'openMINDS:MixedTypeSet:UnsupportedStructure')
        end

        function testAssigningThroughEmptyPropertyIsRefused(testCase)
            datasetVersion = openminds.core.DatasetVersion();

            testCase.verifyError(@() assignIdentifierThrough(datasetVersion, "https://doi.org/10.1234/abc"), ...
                'openMINDS:MixedTypeSet:AssigningIntoEmptyList')
        end

        function testListOfMixedTypesRefusesDeeperIndexing(testCase)
            % One dot on a list gives one value per element, as for an
            % array. Indexing further into each of them is refused.
            contribution = testCase.contributionWith(testCase.personAndOrganization());

            testCase.verifyError(@() contribution.contributor(1:2).givenName(1), ...
                'openMINDS:MixedTypeSet:IndexingIntoList')
        end
    end

    methods (Test) % Comparing
        function testIsequalComparesEveryArgument(testCase)
            person = openminds.core.Person("givenName", "Ada");
            other = openminds.core.Person("givenName", "Alan");
            contributors = testCase.contributionWith(person).contributor;

            testCase.verifyTrue(isequal(contributors, person, contributors))
            testCase.verifyFalse(isequal(contributors, person, other))
            testCase.verifyTrue(isequal(contributors, contributors))
        end
    end

    methods (Test) % Display
        function testListOfReferencesDisplaysTheirIdentifiers(testCase)
            contribution = testCase.contributionWith({ ...
                openminds.internal.MixedTypeReference("https://example.org/a"), ...
                openminds.internal.MixedTypeReference("https://example.org/b")});

            contributors = contribution.contributor; %#ok<NASGU> displayed by evalc
            output = evalc("disp(contributors)");
            testCase.verifySubstring(output, "https://example.org/a")
            testCase.verifySubstring(output, "https://example.org/b")
        end

        function testListOfReferenceAndInstanceDisplaysBoth(testCase)
            contribution = testCase.contributionWith({ ...
                openminds.internal.MixedTypeReference("https://example.org/a"), ...
                openminds.core.Organization("name", "Bletchley Park")});

            contributors = contribution.contributor; %#ok<NASGU> displayed by evalc
            output = evalc("disp(contributors)");
            testCase.verifySubstring(output, "https://example.org/a")
            testCase.verifySubstring(output, "Bletchley Park")
        end
    end

    methods (Test) % Saving and loading
        function testHeterogeneousListSurvivesSaveAndLoad(testCase)
            contribution = testCase.saveAndLoad( ...
                testCase.contributionWith(testCase.personAndOrganization()));

            testCase.verifyLength(contribution.contributor, 2)
            testCase.verifyClass(contribution.contributor(1), testCase.PersonClass)
            testCase.verifyClass(contribution.contributor(2), testCase.OrganizationClass)
            testCase.verifyEqual(contribution.contributor(1).givenName, "Ada")
            testCase.verifyEqual(contribution.contributor(2).name, "Bletchley Park")
        end

        function testListSavedAsArrayOfSetsLoadsAsOneSet(testCase)
            % The file was written with openMINDS_MATLAB 0.12.0, which
            % stores a mixed type property as an array of sets holding one
            % instance each, by saving these three variables:
            %   heterogeneousContribution - contributor holds the Person
            %       Ada Lovelace and the Organization Bletchley Park
            %   homogeneousContribution - contributor holds the Persons
            %       Grace and Alan
            %   singleContribution - contributor holds the Person Alan
            loaded = load(fullfile(ommtest.helper.fixturePath(), ...
                "mixedTypePropertiesSavedAsArraysOfSets.mat"));

            heterogeneous = loaded.heterogeneousContribution.contributor;
            testCase.verifyTrue(openminds.utility.isMixedInstance(heterogeneous))
            testCase.verifyLength(heterogeneous, 2)
            testCase.verifyClass(heterogeneous(1), testCase.PersonClass)
            testCase.verifyClass(heterogeneous(2), testCase.OrganizationClass)
            testCase.verifyEqual(heterogeneous(1).givenName, "Ada")
            testCase.verifyEqual(heterogeneous(2).name, "Bletchley Park")

            homogeneous = loaded.homogeneousContribution.contributor;
            testCase.verifyClass(homogeneous(:), testCase.PersonClass)
            testCase.verifyEqual([homogeneous.givenName], ["Grace", "Alan"])

            single = loaded.singleContribution.contributor;
            testCase.verifyLength(single, 1)
            testCase.verifyEqual(single.givenName, "Alan")

            % A property that held no instance loads as the empty set.
            testCase.verifyEmpty(heterogeneous(1).digitalIdentifier)
        end
    end

    methods (Test) % Change events
        function testInstanceChangedCarriesOldAndNewValue(testCase)
            person = openminds.core.Person("givenName", "Ada");
            received = testCase.listenTo(person, 'InstanceChanged');

            person.givenName = "Grace";

            eventData = received();
            testCase.assertNotEmpty(eventData)
            testCase.verifyEqual(eventData.OldValue, "Ada")
            testCase.verifyEqual(eventData.NewValue, "Grace")
            testCase.verifyFalse(eventData.IsLinkedProperty)
            testCase.verifySameHandle(eventData.IsPropertyOf, person)
        end

        function testLinkedPropertyChangedOnDirectAssignment(testCase)
            contribution = openminds.core.Contribution();
            received = testCase.listenTo(contribution, 'PropertyWithLinkedInstanceChanged');
            person = openminds.core.Person("givenName", "Ada");

            contribution.contributor = person;

            eventData = received();
            testCase.assertNotEmpty(eventData)
            testCase.verifyTrue(eventData.IsLinkedProperty)
            testCase.verifySameHandle(eventData.NewValue(1), person)
            testCase.verifySameHandle(eventData.IsPropertyOf, contribution)
        end

        function testEmptyAssignedToEmptyLinkedPropertyRaisesNoEvent(testCase)
            contribution = openminds.core.Contribution();
            received = testCase.listenTo(contribution, 'PropertyWithLinkedInstanceChanged');

            contribution.contributor = [];

            testCase.verifyEmpty(received())
        end

        function testClearingLinkedPropertyRaisesEvent(testCase)
            contribution = testCase.contributionWith(testCase.twoPersons());
            received = testCase.listenTo(contribution, 'PropertyWithLinkedInstanceChanged');

            contribution.contributor = [];

            eventData = received();
            testCase.assertNotEmpty(eventData)
            testCase.verifyLength(eventData.OldValue, 2)
            testCase.verifyEmpty(eventData.NewValue)
        end

        function testAssignmentThroughLinkReportedByLinkedInstance(testCase)
            person = openminds.core.Person("givenName", "Ada");
            contribution = testCase.contributionWith(person);
            receivedByParent = testCase.listenTo(contribution, 'PropertyWithLinkedInstanceChanged');
            receivedByPerson = testCase.listenTo(person, 'InstanceChanged');

            contribution.contributor.givenName = "Grace";

            testCase.verifyEmpty(receivedByParent())
            eventData = receivedByPerson();
            testCase.assertNotEmpty(eventData)
            testCase.verifyEqual(eventData.OldValue, "Ada")
            testCase.verifyEqual(eventData.NewValue, "Grace")
        end

        function testAssignmentThroughEmbeddingReportedByEmbeddedInstance(testCase)
            copyright = openminds.core.Copyright("year", "2023");
            datasetVersion = openminds.core.DatasetVersion("copyright", copyright);
            receivedByParent = testCase.listenTo(datasetVersion, 'PropertyWithLinkedInstanceChanged');
            receivedByParentAsPlain = testCase.listenTo(datasetVersion, 'InstanceChanged');
            receivedByCopyright = testCase.listenTo(copyright, 'InstanceChanged');

            datasetVersion.copyright.year = "2024";

            testCase.verifyEmpty(receivedByParent())
            testCase.verifyEmpty(receivedByParentAsPlain())
            eventData = receivedByCopyright();
            testCase.assertNotEmpty(eventData)
            testCase.verifyEqual(eventData.NewValue, "2024")
        end

        function testInstanceChangedAfterLoadingFromMatFile(testCase)
            person = testCase.saveAndLoad(openminds.core.Person("givenName", "Ada"));
            received = testCase.listenTo(person, 'InstanceChanged');

            person.givenName = "Grace";

            eventData = received();
            testCase.assertNotEmpty(eventData)
            testCase.verifyEqual(eventData.OldValue, "Ada")
            testCase.verifyEqual(eventData.NewValue, "Grace")
        end

        function testLinkedPropertyChangedAfterLoadingFromMatFile(testCase)
            contribution = testCase.saveAndLoad(testCase.contributionWith(testCase.twoPersons()));
            received = testCase.listenTo(contribution, 'PropertyWithLinkedInstanceChanged');
            organization = openminds.core.Organization("name", "Bletchley Park");

            contribution.contributor = organization;

            eventData = received();
            testCase.assertNotEmpty(eventData)
            testCase.verifySameHandle(eventData.NewValue(1), organization)
        end

        function testLinkedPropertyChangedAfterLoadingArrayOfSets(testCase)
            loaded = load(fullfile(ommtest.helper.fixturePath(), ...
                "mixedTypePropertiesSavedAsArraysOfSets.mat"));
            contribution = loaded.heterogeneousContribution;
            received = testCase.listenTo(contribution, 'PropertyWithLinkedInstanceChanged');

            contribution.contributor(end+1) = openminds.core.Person("givenName", "Grace");

            eventData = received();
            testCase.assertNotEmpty(eventData)
            testCase.verifyLength(eventData.OldValue, 2)
            testCase.verifyLength(eventData.NewValue, 3)
        end

        function testEveryElementOfStructBuiltArrayRaisesEvents(testCase)
            % Four elements, so that the array holds more than one element
            % between the first and the last.
            persons = openminds.core.Person(struct("givenName", {"A", "B", "C", "D"}));
            received = cell(1, numel(persons));
            for i = 1:numel(persons)
                received{i} = testCase.listenTo(persons(i), 'InstanceChanged');
            end

            for i = 1:numel(persons)
                persons(i).familyName = "Changed";
            end

            for i = 1:numel(persons)
                testCase.verifyNotEmpty(received{i}(), sprintf("No event from element %d", i))
            end
        end

        function testNoEventWithoutListenerLeavesNoTrace(testCase)
            % Assigning with nobody listening must be silent and must not
            % record a stale old value for a later listener to report.
            person = openminds.core.Person("givenName", "Ada");
            person.givenName = "Alan";
            received = testCase.listenTo(person, 'InstanceChanged');

            person.givenName = "Grace";

            testCase.verifyEqual(received().OldValue, "Alan")
        end
    end

    methods (Access = private)
        function contribution = contributionWith(~, contributors)
            contribution = openminds.core.Contribution("contributor", contributors);
        end

        function persons = twoPersons(~)
            persons = [ ...
                openminds.core.Person("givenName", "Ada", "familyName", "Lovelace"), ...
                openminds.core.Person("givenName", "Alan", "familyName", "Turing")];
        end

        function instances = personAndOrganization(~)
            instances = { ...
                openminds.core.Person("givenName", "Ada", "familyName", "Lovelace"), ...
                openminds.core.Organization("name", "Bletchley Park")};
        end

        function loadedNode = saveAndLoad(testCase, node)
        % saveAndLoad - The node as load returns it from a MAT file
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            filePath = fullfile(folder, "node.mat");
            save(filePath, "node")
            loaded = load(filePath, "node");
            loadedNode = loaded.node;
        end

        function received = listenTo(~, node, eventName)
        % listenTo - Record the last event data raised on node, readable
        % through the returned function. The listener lives with the node.
            store = containers.Map('KeyType', 'char', 'ValueType', 'any');
            addlistener(node, eventName, @(~, eventData) recordLast(store, eventData));
            received = @() lastOrEmpty(store);
        end
    end
end

function assignAt(contribution, index, instance)
    contribution.contributor(index) = instance;
end

function givenName = readGivenNameThrough(contribution)
    givenName = contribution.contributor.givenName;
end

function assignAtRowAndColumn(contribution, row, column, instance)
    contribution.contributor(row, column) = instance;
end

function assignIdentifierThrough(datasetVersion, identifier)
    datasetVersion.digitalIdentifier.identifier = identifier;
end

function recordLast(store, eventData)
    store('last') = eventData; %#ok<NASGU> store is a handle, so the caller sees this
end

function eventData = lastOrEmpty(store)
    if store.isKey('last')
        eventData = store('last');
    else
        eventData = [];
    end
end

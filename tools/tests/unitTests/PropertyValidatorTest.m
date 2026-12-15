classdef PropertyValidatorTest < matlab.unittest.TestCase
    % PropertyValidatorTest - Unit tests for property validator functions
    
    properties (TestParameter)
        % ValidDateTimeValue - Values mustBeScalarDateTimeOrText passes
        ValidDateTimeValue = struct( ...
            "scalarDatetime", datetime(2024, 3, 5), ...
            "emptyDatetime", datetime.empty(1, 0), ...
            "dateTimeString", "2023-02-07T16:00:00+00:00", ...
            "dateChar", '2024-03-05')

        % InvalidDateTimeValue - Values mustBeScalarDateTimeOrText refuses
        InvalidDateTimeValue = struct( ...
            "datetimeArray", [datetime(2024, 3, 5), datetime(2024, 3, 6)], ...
            "stringArray", ["2024-03-05", "2024-03-06"], ...
            "cellOfChar", {{'2024-03-05'}}, ...
            "number", 20240305)
    end

    methods (Test)
        function testMustBeListOfUniqueItemsForMixedTypes(testCase)
            import openminds.internal.mixedtype.organization.DigitalIdentifier
            org = organizationWithTwoIds(); % From oneOffs
            
            % Should pass for property value of unique mixed types
            mustBeListOfUniqueItems(org.digitalIdentifier)

            nonUniqueDigitalIdentifiers = [...
                org.digitalIdentifier, org.digitalIdentifier(1)];
            
            testCase.verifyError(...
                @() mustBeListOfUniqueItems(nonUniqueDigitalIdentifiers), ...
                'OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique')

            % Simulate unresolved mixed type references.
            digitalIdentifierA = DigitalIdentifier(struct('at_id', '_:000001'));
            digitalIdentifierB = DigitalIdentifier(struct('at_id', '_:000002'));
            
            uniqueDigitalIdentifiers = [digitalIdentifierA, digitalIdentifierB];

            % Should pass for different ids
            mustBeListOfUniqueItems(uniqueDigitalIdentifiers)
            
            % Verify error for non-unique ids
            digitalIdentifierC = DigitalIdentifier(struct('at_id', '_:000001'));
            nonUniqueDigitalIdentifiers = [uniqueDigitalIdentifiers, digitalIdentifierC];
            testCase.verifyError(...
                @()  mustBeListOfUniqueItems(nonUniqueDigitalIdentifiers), ...
                'OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique')
        end
        
        function testMustBeListOfUniqueItemsForInstances(testCase)
            subjectA = openminds.core.Subject();
            subjectB = openminds.core.Subject();

            % Should pass for unique items
            mustBeListOfUniqueItems([subjectA, subjectB])

            % Should fail for non-unique items
            testCase.verifyError(...
                @() mustBeListOfUniqueItems([subjectA, subjectA]), ...
                'OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique')
        end

        function testMustBeListOfUniqueItemsForStrings(testCase)

            % Should pass for list of unique string
            mustBeListOfUniqueItems({'a', 'b'})

            mustBeListOfUniqueItems(["a", "b"])

            testCase.verifyError(...
                @() mustBeListOfUniqueItems({'a', 'a'}), ...
                'OPENMINDS_MATLAB:PropertyValidator:ValuesMustBeUnique')

            testCase.verifyError(...
                @() mustBeListOfUniqueItems(["a", "a"]), ...
                'OPENMINDS_MATLAB:PropertyValidator:ValuesMustBeUnique')

            testCase.verifyError(...
                @() mustBeListOfUniqueItems(["a", "b", "a"]), ...
                'OPENMINDS_MATLAB:PropertyValidator:ValuesMustBeUnique')
        end

        function testMustBeOneOf(testCase)
            % Verify that validator works for the different alias names
            mustBeOneOf(openminds.core.Person(), 'openminds.Person')
            mustBeOneOf(openminds.core.Person(), 'openminds.core.Person')
            mustBeOneOf(openminds.core.Person(), 'openminds.core.actors.Person')

            % Verify that validator works for lists of types 
            mustBeOneOf(...
                {openminds.core.Person(), openminds.core.Organization}, ...
                {'openminds.Person', 'openminds.Organization'})
            
            % Verify that validator fails is mismatch of given types and allowed types 
            testCase.verifyError( ...
                @() mustBeOneOf({openminds.core.Person(), openminds.core.Organization}, {'openminds.Person'}), ...
                'OPENMINDS_MATLAB:PropertyValidators:MustBeTypeOf')
        end

        function testMustBeMinAndMaxLength(testCase)
            testValue = 1:5;

            mustBeMinLength(testValue, 5)
            mustBeMinLength(testValue, 4)
            mustBeMinLength([], 1)

            testCase.verifyError(...
                @() mustBeMinLength(testValue, 6), ...
                'OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort')

            mustBeMaxLength(testValue, 5)
            mustBeMaxLength(testValue, 6)
            mustBeMaxLength([], 1)

            testCase.verifyError(...
                @() mustBeMaxLength(testValue, 4), ...
                'OPENMINDS_MATLAB:PropertyValidators:ListIsTooLong')
        end

        function testMustBeValidEmail(testCase)
            mustBeValidEmail('eivihe@uio.no')

            testCase.verifyError(...
                @() mustBeValidEmail('eivihe@uio'), ...
                'OPENMINDS_MATLAB:PropertyValidators:InvalidEmail')
        end

        function testMustBeValidStringLength(testCase)
            testValue = "hello";
            
            % Test function when value exactly matches the required length
            mustBeValidStringLength(testValue, 1, 5)
            
            % Test function when value is inside the required length
            % interval
            mustBeValidStringLength(testValue, 0, 6)

            % Test function when value is too long
            testCase.verifyError(...
                @() mustBeValidStringLength(testValue, 1, 4), ...
                'OPENMINDS_MATLAB:PropertyValidators:InvalidStringLength')

            % Test function when value is too long
            testCase.verifyError(...
                @() mustBeValidStringLength(testValue, 10, 15), ...
                'OPENMINDS_MATLAB:PropertyValidators:InvalidStringLength')
        end

        function testMustBeValidTime(testCase)

            validTime = datetime(0,0,0,18,30,10);
            inValidTime =  datetime(2024,1,1,18,30,10);
            inValidTimeNoTime =  datetime(2024,1,1,0,0,0);


            % Test function when value is a valid time
            mustBeValidTime(validTime)

            % Test function when datetime contains a year
            testCase.verifyWarning(...
                @() mustBeValidTime(inValidTime), ...
                'OPENMINDS_MATLAB:PropertyValidators:InvalidTime')

            % Test function when there is no time info
            testCase.verifyWarning(...
                @() mustBeValidTime(inValidTimeNoTime), ...
                'OPENMINDS_MATLAB:PropertyValidators:InvalidTime')
        end

        function testMustBeScalarDateTimeOrTextPasses(testCase, ValidDateTimeValue)
            testCase.verifyWarningFree(@() mustBeScalarDateTimeOrText(ValidDateTimeValue))
        end

        function testMustBeScalarDateTimeOrTextRefuses(testCase, InvalidDateTimeValue)
            testCase.verifyError(@() mustBeScalarDateTimeOrText(InvalidDateTimeValue), ...
                "OPENMINDS_MATLAB:PropertyValidators:InvalidDateTimeValue")
        end

        function testMustBeValidDateReadsText(testCase)
            mustBeValidDate("2024-03-05")

            testCase.verifyError(@() mustBeValidDate("2024-03-05T10:00:00"), ...
                "OPENMINDS_MATLAB:PropertyValidators:InvalidDate")
            testCase.verifyError(@() mustBeValidDate("not a date"), ...
                "OPENMINDS_MATLAB:PropertyValidators:InvalidDateTimeText")
        end

        function testMustBeValidTimeRefusesUnreadableText(testCase)
            testCase.verifyError(@() mustBeValidTime("not a date"), ...
                "OPENMINDS_MATLAB:PropertyValidators:InvalidDateTimeText")
        end
    end

    % fromStruct with KeepInvalidValues keeps a list value that breaks
    % minItems, maxItems or uniqueItems and records the error it would
    % have raised, so such data can be read.
    methods (Test)
        function testFromStructKeepsListShorterThanMinItems(testCase)
        % Project.hasPart has minItems 2.
            S = struct("hasPart", struct("at_id", externalIri(1)));

            project = openminds.core.Project();
            fromStruct(project, S, KeepInvalidValues=true);

            testCase.verifyNumElements(project.hasPart, 1)
            testCase.verifyEqual(project.SchemaViolations, struct( ...
                "Property", "hasPart", ...
                "Identifier", "OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort", ...
                "Message", "Must be an array of minimum 2 items"))
        end

        function testFromStructKeepsRepeatedLinkedInstance(testCase)
        % DatasetVersion.relatedPublication has uniqueItems.
            S = struct("relatedPublication", struct("at_id", {externalIri(1), externalIri(1)}));

            datasetVersion = openminds.core.DatasetVersion();
            fromStruct(datasetVersion, S, KeepInvalidValues=true);

            testCase.verifyNumElements(datasetVersion.relatedPublication, 2)
            testCase.verifyEqual(datasetVersion.SchemaViolations, struct( ...
                "Property", "relatedPublication", ...
                "Identifier", "OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique", ...
                "Message", "Value must be an array of unique instances"))
        end

        function testFromStructKeepsRepeatedValue(testCase)
        % Person.alternateName has uniqueItems.
            person = openminds.core.Person();
            fromStruct(person, struct("alternateName", ["a", "a"]), KeepInvalidValues=true);

            testCase.verifyEqual(person.alternateName, ["a", "a"])
            testCase.verifyEqual(person.SchemaViolations, struct( ...
                "Property", "alternateName", ...
                "Identifier", "OPENMINDS_MATLAB:PropertyValidator:ValuesMustBeUnique", ...
                "Message", "Value must be an array of unique elements"))
        end

        function testFromStructRecordsViolationOnEmbeddedNode(testCase)
        % QuantitativeValue.uncertainty has minItems 2. The violation
        % belongs to the embedded node, not to the node that contains it.
            S = struct("relativeTimeIndication", struct( ...
                "at_type", "https://openminds.om-i.org/types/QuantitativeValue", ...
                "value", 5, "uncertainty", 1));

            state = openminds.core.SubjectState();
            fromStruct(state, S, KeepInvalidValues=true);

            timeIndication = state.relativeTimeIndication;
            testCase.verifyEqual(timeIndication.uncertainty, 1)
            testCase.verifyEmpty(state.SchemaViolations)
            testCase.verifyEqual(timeIndication.SchemaViolations, struct( ...
                "Property", "uncertainty", ...
                "Identifier", "OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort", ...
                "Message", "Must be an array of minimum 2 items"))
        end

        function testFromStructRecordsViolationOnElementOfEmbeddedList(testCase)
        % Contribution.contributor has uniqueItems. Project.contribution
        % receives a struct array, and the violation belongs to the
        % element that repeats a contributor.
            contributions = struct( ...
                "at_type", "https://openminds.om-i.org/types/Contribution", ...
                "contributor", {struct("at_id", {externalIri(1), externalIri(1)}), struct("at_id", externalIri(2))});

            project = openminds.core.Project();
            fromStruct(project, struct("contribution", contributions), KeepInvalidValues=true);

            testCase.verifyNumElements(project.contribution, 2)
            testCase.verifyNumElements(project.contribution(1).contributor, 2)
            testCase.verifyEmpty(project.SchemaViolations)
            testCase.verifyEqual(project.contribution(1).SchemaViolations, struct( ...
                "Property", "contributor", ...
                "Identifier", "OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique", ...
                "Message", "Value must be an array of unique instances"))
            testCase.verifyEmpty(project.contribution(2).SchemaViolations)
        end

        function testFromStructKeepsListLongerThanMaxItems(testCase)
        % QuantitativeValue.uncertainty has maxItems 2.
            S = struct("uncertainty", [1, 2, 3]);

            quantitativeValue = openminds.core.QuantitativeValue();
            fromStruct(quantitativeValue, S, KeepInvalidValues=true);

            testCase.verifyEqual(quantitativeValue.uncertainty, [1, 2, 3])
            testCase.verifyEqual(quantitativeValue.SchemaViolations, struct( ...
                "Property", "uncertainty", ...
                "Identifier", "OPENMINDS_MATLAB:PropertyValidators:ListIsTooLong", ...
                "Message", "Must be an array of maximum 2 items"))

            testCase.verifyError(@() openminds.core.QuantitativeValue(S), ...
                "OPENMINDS_MATLAB:PropertyValidators:ListIsTooLong")
        end

        function testFromStructWithoutOptionRejectsInvalidLists(testCase)
            testCase.verifyError( ...
                @() openminds.core.Project(struct("hasPart", struct("at_id", externalIri(1)))), ...
                "OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort")

            testCase.verifyError( ...
                @() openminds.core.DatasetVersion( ...
                    struct("relatedPublication", struct("at_id", {externalIri(1), externalIri(1)}))), ...
                "OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique")

            testCase.verifyError( ...
                @() fromStruct(openminds.core.Project(), struct("hasPart", struct("at_id", externalIri(1)))), ...
                "OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort")
        end

        function testFromStructRaisesErrorOfEmbeddedNode(testCase)
        % Contribution.contributor has uniqueItems. The error of the
        % embedded Contribution reaches the caller, not a failed
        % conversion of Project.contribution.
            contribution = struct( ...
                "at_type", "https://openminds.om-i.org/types/Contribution", ...
                "contributor", struct("at_id", {externalIri(1), externalIri(1)}));

            testCase.verifyError( ...
                @() openminds.core.Project(struct("contribution", contribution)), ...
                "OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique")
        end

        function testFromStructRaisesErrorOfElementOfEmbeddedList(testCase)
            contributions = struct( ...
                "at_type", "https://openminds.om-i.org/types/Contribution", ...
                "contributor", {struct("at_id", externalIri(2)), ...
                    struct("at_id", {externalIri(1), externalIri(1)})});

            testCase.verifyError( ...
                @() openminds.core.Project(struct("contribution", contributions)), ...
                "OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique")
        end

        function testFromStructRaisesErrorOfEmbeddedNodeInCellOfStructs(testCase)
        % Elements with different fields decode to a cell of structs.
            contributions = { ...
                struct("at_type", "https://openminds.om-i.org/types/Contribution", ...
                    "contributor", struct("at_id", externalIri(2))), ...
                struct("at_type", "https://openminds.om-i.org/types/Contribution", ...
                    "contributor", struct("at_id", {externalIri(1), externalIri(1)}), ...
                    "type", struct("at_id", "https://openminds.om-i.org/instances/contributionType/funding"))};

            testCase.verifyError( ...
                @() openminds.core.Project(struct("contribution", {contributions})), ...
                "OPENMINDS_MATLAB:PropertyValidator:InstancesMustBeUnique")
        end

        function testFromStructBuildsEmbeddedNodeOfMixedTypeProperty(testCase)
        % SpecimenWeight.weight accepts a QuantitativeValue or a
        % QuantitativeValueRange. The error of the embedded node reaches
        % the caller.
            weight = struct( ...
                "at_type", "https://openminds.om-i.org/types/QuantitativeValue", ...
                "value", 5, "uncertainty", 1);

            specimenWeight = openminds.core.SpecimenWeight( ...
                struct("weight", rmfield(weight, "uncertainty")));
            testCase.verifyClass(specimenWeight.weight, "openminds.core.QuantitativeValue")

            testCase.verifyError( ...
                @() openminds.core.SpecimenWeight(struct("weight", weight)), ...
                "OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort")
        end

        function testFromStructWithOptionRejectsPatternMismatch(testCase)
        % Strain.laboratoryCode has a pattern. mustMatchPattern raises its
        % error itself, so the option does not keep the value.
            testCase.verifyError( ...
                @() fromStruct(openminds.core.Strain(), struct("laboratoryCode", "abc"), ...
                    KeepInvalidValues=true), ...
                "OPENMINDS_MATLAB:PropertyValidators:TextDoesNotMatchPattern")
        end

        function testAssignmentAfterLenientReadStillValidates(testCase)
            project = openminds.core.Project();
            fromStruct(project, struct("hasPart", struct("at_id", externalIri(1))), ...
                KeepInvalidValues=true);

            testCase.verifyError(@() set(project, "hasPart", project.hasPart), ...
                "OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort")

            person = openminds.core.Person();
            fromStruct(person, struct("alternateName", ["a", "a"]), KeepInvalidValues=true);
            testCase.verifyError(@() assignProperty(person, "alternateName", ["b", "b"]), ...
                "OPENMINDS_MATLAB:PropertyValidator:ValuesMustBeUnique")
        end

        function testContextIsRestoredAfterErrorInFromStruct(testCase)
        % synonym repeats an item and is recorded first; laboratoryCode
        % then fails, as "abc" does not match the pattern of
        % Strain.laboratoryCode.
            S = struct("synonym", ["a", "a"], "laboratoryCode", "abc");

            testCase.verifyError( ...
                @() fromStruct(openminds.core.Strain(), S, KeepInvalidValues=true), ...
                "OPENMINDS_MATLAB:PropertyValidators:TextDoesNotMatchPattern")

            import openminds.internal.validator.ValidationContext
            testCase.verifyFalse(ValidationContext.isReading())
            testCase.verifyError( ...
                @() ValidationContext.reportViolation("OMMTEST:Violation", "A violation"), ...
                "OMMTEST:Violation", "A frame was left open after the error.")
            testCase.verifyError( ...
                @() openminds.core.Project(struct("hasPart", struct("at_id", externalIri(1)))), ...
                "OPENMINDS_MATLAB:PropertyValidators:ListIsTooShort")
        end
    end
end

function iri = externalIri(number)
% An instance IRI outside openMINDS, which names no controlled instance and is kept as a reference.
    iri = sprintf("https://example.org/instances/00000000-0000-0000-0000-%012d", number);
end

function assignProperty(instance, propertyName, value)
    instance.(propertyName) = value;
end

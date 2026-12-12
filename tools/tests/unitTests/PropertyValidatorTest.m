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
end

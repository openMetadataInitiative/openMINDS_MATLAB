classdef InstanceTest < matlab.unittest.TestCase
% InstanceTest - Unit test for creation and save/load of OpenMINDS instances

    % Automatically generate a test case for each metadata type
    properties (TestParameter)
        MetadataType = cellstr( enumeration('openminds.enum.Types') );
    end

    properties (TestParameter) % Date and date-time properties
        % EntryPath - The ways a value reaches a property
        EntryPath = {'constructor', 'struct', 'assignment'}

        % DateTimeText - ISO 8601 date-time forms that parseIsoDateTime reads
        DateTimeText = struct( ...
            "fractionAndOffset", "2019-06-20T22:31:29.186210+00:00", ...
            "utcDesignator", "2019-06-20T23:00:00Z", ...
            "noZone", "2023-02-07T16:00:00")

        % TextClass - Text arrives as a string from code and as char from jsondecode
        TextClass = {'string', 'char'}
    end

    methods (Test)
    
        function testCreateType(testCase, MetadataType)
            % Get class constructor for metadata type
            metadataType = openminds.enum.Types(MetadataType);
            typeConstructor = str2func( metadataType.ClassName );
            
            % Skip abstract classes
            mc = meta.class.fromName( metadataType.ClassName );
            if isempty(mc) || mc.Abstract
                return;
            end

            % Attempt to create an object of the type class for a metadata schema
            instance = typeConstructor();
            testCase.assertInstanceOf(instance, 'openminds.Node')

            testCase.verifyWarningFree( @(i)dispNoOutput(instance) )

            strRep = string(instance);
            testCase.verifyClass(strRep, 'string')

            % list instances if the type has controlled instances
            superClassNames = superclasses(metadataType.ClassName);

            if any(ismember(superClassNames, ...
                    {'openminds.internal.mixin.HasControlledInstance', ...
                    'openminds.base.ControlledTerm'}))
                instances = feval(sprintf('%s.listInstances', metadataType.ClassName));
                if ~isempty(instances)
                    testCase.verifyClass(instances, 'string')
                end
            end

            function dispNoOutput(instance) %#ok<INUSD>
                c = evalc('disp(instance)'); %#ok<NASGU>
            end
        end

        function testSaveLoadForTypedInstance(testCase, MetadataType)
            % Test saving and loading for a specific metadata type

            if strcmp( MetadataType, "None" ); return; end

            % Get class constructor for metadata type
            metadataType = openminds.enum.Types(MetadataType);
            typeConstructor = str2func( metadataType.ClassName );

            % Skip abstract classes
            mc = meta.class.fromName(metadataType.ClassName);
            if isempty(mc) || mc.Abstract
                return;
            end

            % Attempt to create an object of the type class for a metadata schema
            try
                itemPreSave = typeConstructor();
            catch ME
                testCase.verifyFail(...
                    sprintf('Failed to create object for %s: %s', ...
                    metadataType.ClassName, ME.message));
                return;
            end
            
            % Define a temporary file path for saving the object
            tempsavepath = [tempname, '.mat'];
            cleanupObj = onCleanup(@() delete(tempsavepath)); % Ensure cleanup of the temp file

            % Attempt to save the object
            try
                save(tempsavepath, 'itemPreSave');
            catch ME
                testCase.verifyFail(...
                    sprintf('Failed to save object for %s: %s', ...
                    metadataType.ClassName, ME.message));
                return;
            end

            % Attempt to load the object
            try
                S = load(tempsavepath, 'itemPreSave');
            catch ME
                testCase.verifyFail(...
                    sprintf('Failed to load object for %s: %s', ...
                    metadataType.ClassName, ME.message));
                return;
            end
            
            % Verify that the loaded object matches the original object
            testCase.verifyEqual(S.itemPreSave, itemPreSave, ...
                sprintf('Loaded object does not match the original for %s', metadataType.ClassName));
        end

        function testStructArrayWithoutIdsGetsDistinctIds(testCase)
        % A multi-valued embedded property is read as a struct array with
        % no identifiers, and each element must become a node of its own.
        % Four elements, so that the array holds more than one element
        % between the first and the last.

            structs = struct( ...
                'algorithm', {"SHA-1", "SHA-1", "SHA-1", "SHA-1"}, ...
                'digest', {"1", "2", "3", "4"});

            hashes = openminds.core.data.Hash(structs);

            testCase.assertNumElements(hashes, 4)
            identifiers = arrayfun(@(h) string(h.id), hashes);
            testCase.verifyEqual(numel(unique(identifiers)), 4, ...
                'Elements built from one struct array share an identifier.')
            testCase.verifyTrue(all(startsWith(identifiers, "_:")), ...
                'An element whose struct carries no identifier gets a blank node id.')
            testCase.verifyEqual([hashes.digest], ["1", "2", "3", "4"])
        end
    end

    methods (Test) % Date and date-time properties

        function testDateTimeTextGivenByNameIsRead(testCase)
        % A date-time with fractional seconds and a UTC offset, as the
        % reference implementation writes it, is read in UTC to the
        % microsecond.

            testCase.suppressInvalidTimeWarning()

            instance = openminds.computation.ModelValidation( ...
                "startTime", "2019-06-20T22:31:29.186210+00:00");

            expected = datetime(2019, 6, 20, 22, 31, 29.18621, "TimeZone", "UTC");
            testCase.verifyClass(instance.startTime, "datetime")
            testCase.verifyLessThan(abs(instance.startTime - expected), seconds(1e-6))
            testCase.verifyEqual(instance.startTime.TimeZone, 'UTC')
        end

        function testDateTimeTextIsRead(testCase, EntryPath, DateTimeText, TextClass)
        % Text reaches a date-time property by any path and is read by the
        % same rule as parseIsoDateTime.

            testCase.suppressInvalidTimeWarning()
            text = feval(TextClass, DateTimeText);

            instance = createWithValue("openminds.computation.ModelValidation", ...
                "startTime", text, EntryPath);

            testCase.verifyEqual(instance.startTime, ...
                openminds.internal.utility.parseIsoDateTime(DateTimeText))
        end

        function testDateTextIsReadForDateProperty(testCase, EntryPath, TextClass)
            text = feval(TextClass, "2024-03-05");

            instance = createWithValue("openminds.core.DatasetVersion", ...
                "releaseDate", text, EntryPath);

            testCase.verifyEqual(instance.releaseDate, datetime(2024, 3, 5))
        end

        function testTextIsReadForPropertyWithoutDateOrTimeValidator(testCase, EntryPath)
        % Comment.timestamp is declared with mustBeScalarDateTimeOrText
        % alone, so its set method is the only place the text is read.

            instance = createWithValue("openminds.core.Comment", ...
                "timestamp", "2023-02-07T16:00:00+00:00", EntryPath);

            testCase.verifyEqual(instance.timestamp, ...
                datetime(2023, 2, 7, 16, 0, 0, "TimeZone", "UTC"))
            testCase.verifyEqual(instance.timestamp.TimeZone, 'UTC')
        end

        function testTimeOfDayIsWrittenAndReadBack(testCase)
        % startTime takes a date-time or a time. A time is written as a
        % time and read back as the same time of day.

            instance = testCase.verifyWarningFree(@() openminds.computation.ModelValidation( ...
                "startTime", "16:00:00+00:00"));

            document = openminds.internal.serializer.JsonLdSerializer().serialize(instance);
            instances = openminds.internal.serializer.JsonLdDeserializer().deserialize(document);

            testCase.verifyTrue(contains(document, """startTime"": ""16:00:00+00:00"""))
            testCase.verifyEqual(instances{1}.startTime, ...
                datetime(-1, 1, 1, 16, 0, 0, "TimeZone", "UTC"))
        end

        function testDatetimeValueIsKept(testCase)
            testCase.suppressInvalidTimeWarning()
            value = datetime(2023, 2, 7, 16, 0, 0, "TimeZone", "Europe/Oslo");

            instance = openminds.computation.ModelValidation("startTime", value);

            testCase.verifyEqual(instance.startTime, value)
            testCase.verifyEqual(instance.startTime.TimeZone, 'Europe/Oslo')
        end

        function testUnsetDatePropertyIsEmptyDatetime(testCase)
            instance = openminds.core.DatasetVersion();

            testCase.verifyClass(instance.releaseDate, "datetime")
            testCase.verifySize(instance.releaseDate, [1, 0])
        end

        function testUnreadableDateTimeTextIsAnError(testCase, EntryPath)
            testCase.verifyError( ...
                @() createWithValue("openminds.computation.ModelValidation", ...
                    "startTime", "not a date", EntryPath), ...
                "OPENMINDS_MATLAB:PropertyValidators:InvalidDateTimeText")
        end

        function testUnreadableTextErrorNamesTheProperty(testCase)
        % An error raised in a set method does not name the property by
        % itself, and for Comment.timestamp no validator reads the text
        % before the set method does.

            exception = MException.empty;
            try
                createWithValue("openminds.core.Comment", ...
                    "timestamp", "not a date", "assignment");
            catch exception
                % Inspected below
            end

            testCase.assertNotEmpty(exception)
            testCase.verifyEqual(string(exception.identifier), ...
                "OPENMINDS_MATLAB:PropertyValidators:InvalidDateTimeText")
            testCase.verifySubstring(exception.message, "property ""timestamp""")
        end

        function testDateTimeTextForDatePropertyIsAnError(testCase)
        % Text is checked as the datetime it is read as, so a date-time is
        % refused by a property that holds a date.

            testCase.verifyError( ...
                @() openminds.core.DatasetVersion("releaseDate", "2024-03-05T10:00:00"), ...
                "OPENMINDS_MATLAB:PropertyValidators:InvalidDate")
        end

        function testValueOfOtherClassIsAnError(testCase)
            testCase.verifyError( ...
                @() openminds.core.DatasetVersion("releaseDate", 20240305), ...
                "OPENMINDS_MATLAB:PropertyValidators:InvalidDateTimeValue")
        end
    end

    methods (Access = private)
        function suppressInvalidTimeWarning(testCase)
        % startTime and endTime are declared with mustBeValidTime, which
        % warns for a value that has a date.
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                'OPENMINDS_MATLAB:PropertyValidators:InvalidTime'))
        end
    end
end

function instance = createWithValue(className, propertyName, value, entryPath)
% createWithValue - Create an instance with one property value, by the given path
    switch entryPath
        case "constructor"
            instance = feval(className, propertyName, value);
        case "struct"
            instance = feval(className, struct(propertyName, value));
        case "assignment"
            instance = feval(className);
            instance.(propertyName) = value;
        otherwise
            error("InstanceTest:UnknownEntryPath", "Unknown entry path ""%s"".", entryPath)
    end
end

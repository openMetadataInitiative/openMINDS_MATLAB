classdef EmptyTextTest < matlab.unittest.TestCase
% EmptyTextTest - Tests that unset text and empty text ("") stay distinct
%
%   An unset text property holds an empty string array and is left out
%   when written. "" is a value: it is written as "" and read back as "".

    properties (Constant)
        Context = '{"@context": {"@vocab": "https://openminds.om-i.org/props/"}, "@graph": [%s]}'
    end

    methods (TestClassSetup)
        function useLatestModel(~)
            openminds.startup("latest")
        end
    end

    methods (Test)
        function testUnsetTextIsEmpty(testCase)
            person = openminds.core.Person();

            testCase.verifyClass(person.givenName, "string")
            testCase.verifySize(person.givenName, [1, 0])
        end

        function testEmptyTextIsAValue(testCase)
            person = openminds.core.Person(preferredName="Ada", givenName="");

            testCase.verifyEqual(person.givenName, "")
            node = EmptyTextTest.writtenNode(person);
            testCase.assertTrue(isfield(node, 'givenName'))
            testCase.verifyEqual(node.givenName, '')
        end

        function testUnsetTextIsNotWritten(testCase)
            person = openminds.core.Person(preferredName="Ada");

            node = EmptyTextTest.writtenNode(person);
            testCase.verifyFalse(isfield(node, 'givenName'))
        end

        function testUnsetTextIsWrittenAsNullWhenEmptyPropertiesAreIncluded(testCase)
            person = openminds.core.Person(preferredName="Ada", givenName="");

            node = EmptyTextTest.writtenNode(person, IncludeEmptyProperties=true);
            testCase.verifyEqual(node.givenName, '')
            testCase.assertTrue(isfield(node, 'familyName'))
            testCase.verifyEqual(node.familyName, [])
        end

        function testEmptyTextReadFromDocumentIsKept(testCase)
            document = sprintf(EmptyTextTest.Context, ...
                ['{"@id": "_:person-1", "@type": "https://openminds.om-i.org/types/Person", ' ...
                '"preferredName": "Ada", "givenName": ""}']);

            instances = openminds.internal.serializer.JsonLdDeserializer().deserialize(document);

            testCase.verifyEqual(instances{1}.givenName, "")
            node = EmptyTextTest.writtenNode(instances{1});
            testCase.assertTrue(isfield(node, 'givenName'))
            testCase.verifyEqual(node.givenName, '')
        end

        function testAbsentAndNullTextAreReadAsUnset(testCase)
            document = sprintf(EmptyTextTest.Context, ...
                ['{"@id": "_:person-1", "@type": "https://openminds.om-i.org/types/Person", ' ...
                '"preferredName": "Ada", "familyName": null}']);

            instances = openminds.internal.serializer.JsonLdDeserializer().deserialize(document);

            testCase.verifyEmpty(instances{1}.givenName)
            testCase.verifyEmpty(instances{1}.familyName)
            node = EmptyTextTest.writtenNode(instances{1});
            testCase.verifyFalse(isfield(node, 'givenName'))
            testCase.verifyFalse(isfield(node, 'familyName'))
        end

        function testEmptyTextMustMatchThePattern(testCase)
            identifier = openminds.core.ORCID();

            testCase.verifyEmpty(identifier.identifier)
            testCase.verifyError(@() setIdentifier(identifier, ""), ...
                "OPENMINDS_MATLAB:PropertyValidators:TextDoesNotMatchPattern")

            function setIdentifier(instance, value)
                instance.identifier = value;
            end
        end
    end

    methods (Static, Access = private)
        function node = writtenNode(instance, options)
        % Serialize one instance and return its node as decoded JSON.
            arguments
                instance
                options.IncludeEmptyProperties (1,1) logical = false
            end

            text = openminds.internal.serializer.JsonLdSerializer.serializeToJsonLd( ...
                instance, IncludeEmptyProperties=options.IncludeEmptyProperties);
            node = jsondecode(char(text));
            if isfield(node, 'x_graph')
                node = node.x_graph(1);
            end
        end
    end
end

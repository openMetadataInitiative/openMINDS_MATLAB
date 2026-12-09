classdef NodeTest < matlab.unittest.TestCase
% NodeTest - Unit tests for the behaviour openminds.Node gives every type
%
%   The generated type classes are exercised by InstanceTest. This file
%   covers what Node itself does, using fixtures where no generated type
%   can produce the case.
%
%   See also openminds.Node, ommtest.helper.UntypedLinkNodeFixture

    methods (Test) % Indexing a linked property across an array

        function testLinkedValuesOfOneTypeConcatenate(testCase)
        % Indexing a linked property on an array of nodes returns the
        % values as one array, as it does for a plain property.

            nodes = [ ...
                ommtest.helper.UntypedLinkNodeFixture( ...
                    "link", openminds.core.Person("givenName", "Ada")), ...
                ommtest.helper.UntypedLinkNodeFixture( ...
                    "link", openminds.core.Person("givenName", "Grace"))];

            values = nodes.link;

            testCase.verifyClass(values, 'openminds.core.actors.Person')
            testCase.assertNumElements(values, 2)
            testCase.verifyEqual(values(1).givenName, "Ada")
            testCase.verifyEqual(values(2).givenName, "Grace")
        end

        function testLinkedValuesOfDifferentTypesIsAnError(testCase)
        % Values of different types cannot be concatenated into one
        % array. The error says so and carries the concatenation error
        % as its cause.
        %
        % try/catch instead of verifyError, because verifyError does not
        % give access to the exception and its cause must be inspected.

            nodes = [ ...
                ommtest.helper.UntypedLinkNodeFixture( ...
                    "link", openminds.core.Person("givenName", "Ada")), ...
                ommtest.helper.UntypedLinkNodeFixture( ...
                    "link", openminds.core.ContactInformation("email", "ada@example.org"))];

            try
                values = nodes.link; %#ok<NASGU>
                testCase.verifyFail( ...
                    "Indexing a linked property with values of different types did not throw an error.")
            catch ME
                testCase.assertEqual(ME.identifier, ...
                    'openMINDS:Node:HeterogeneousPropertyValues')
                testCase.assertNotEmpty(ME.cause, ...
                    "The error does not carry the concatenation error as its cause.")
                testCase.verifyEqual(ME.cause{1}.identifier, 'MATLAB:UnableToConvert')
            end
        end
    end
end

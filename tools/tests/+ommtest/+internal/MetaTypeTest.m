classdef MetaTypeTest < matlab.unittest.TestCase
    
    methods (Test)
        function testRegistrySingleton(testCase)
            import openminds.introspection.internal.MetaTypeRegistry

            % Selected rather than assumed: the active version is global to
            % the session, so whatever ran before decides it otherwise.
            testCase.applyFixture(ommtest.helper.ModelVersionFixture("latest"))

            registry = MetaTypeRegistry.getSingleton();
            testCase.verifyClass(registry, 'openminds.introspection.internal.MetaTypeRegistry');
            testCase.verifyEqual(registry.ModelVersion, "latest")

            % Verify that we get the same handle if we ask for the singleton again
            newRegistry = MetaTypeRegistry.getSingleton();
            testCase.verifySameHandle(registry, newRegistry)

            % Change model version
            testCase.applyFixture(ommtest.helper.ModelVersionFixture(3))

            registry = MetaTypeRegistry.getSingleton();
            testCase.verifyClass(registry, 'openminds.introspection.internal.MetaTypeRegistry');
            testCase.verifyEqual(registry.ModelVersion, "v3.0")

            % Test that we get a new object if we reset the singleton
            newRegistry = MetaTypeRegistry.getSingleton("Reset", true);
            testCase.verifyNotSameHandle(registry, newRegistry)
            testCase.verifyTrue(~isvalid(registry))
        end

        function testGetMetatypeFromRegistry(testCase)
            import openminds.introspection.internal.MetaTypeRegistry

            registry = MetaTypeRegistry.getSingleton();
            metaPerson = registry("Person");
            anotherMetaPerson = registry("openminds.core.actors.Person");

            testCase.verifySameHandle(metaPerson, anotherMetaPerson)

            registry.clearCache()
            yetAnotherMetaPerson = registry("Person");
            testCase.verifyNotSameHandle(metaPerson, yetAnotherMetaPerson)

            % Try assigning
            try
                registry('OriginalPerson') = metaPerson;
            catch ME
                testCase.verifyEqual(string(ME.identifier), ...
                    "OPENMINDS_MATLAB:MetaTypeRegistry:UnsupportedIndexingOperation")
            end

            % Try deleting
            try
                registry('Person') = [];
            catch ME
                testCase.verifyEqual(string(ME.identifier), ...
                    "OPENMINDS_MATLAB:MetaTypeRegistry:UnsupportedIndexingOperation")
            end

            % Try getting an invalid key
            testCase.verifyError(...
                @() registry('InvalidType'), ...
                "OPENMINDS_MATLAB:MetaTypeRegistry:InvalidKey")

            % Try using chained indexing
            testCase.verifyEqual( string(registry('Person').Name), "Person")
        end

        function testScalarConstraintFromValidator(testCase)
        % A property restricted to a scalar by mustBeScalarOrEmpty must be
        % reported as scalar even though its size declaration is (1,:).
        % Both the generated type classes and openMINDS itself rely on
        % this, because every linked and embedded property is declared
        % that way.

            metaType = openminds.introspection.MetaType( ...
                'ommtest.helper.PropertyDeclarationFixture');

            testCase.verifyTrue( metaType.isPropertyValueScalar('scalarByValidator') )
            testCase.verifyTrue( metaType.isPropertyValueScalar('scalarBySize') )
            testCase.verifyFalse( metaType.isPropertyValueScalar('unrestrictedList') )
        end

        function testScalarConstraintOnGeneratedType(testCase)
        % The same check against a generated type, so the behaviour is
        % pinned for real properties and not only for the fixture. member
        % is declared with mustBeScalarOrEmpty, and startDate, a date, with
        % mustBeScalarDateTimeOrText.

            metaType = openminds.introspection.fromClassName( ...
                'openminds.core.miscellaneous.Membership');

            testCase.verifyTrue( metaType.isPropertyValueScalar('member') )
            testCase.verifyTrue( metaType.isPropertyValueScalar('startDate') )
        end

        function testPropertyLookupFollowsClassRedefinition(testCase)
        % A class redefined in the session gets a new metaclass. A
        % property is looked up in the property list of that metaclass,
        % by the names in that list. Here the redefinition puts a property
        % first, so the names of the first definition would select the
        % scalar property "second" for "third".

            import matlab.unittest.fixtures.TemporaryFolderFixture
            import matlab.unittest.fixtures.PathFixture
            folder = testCase.applyFixture(TemporaryFolderFixture).Folder;
            className = "RedefinedClassFixture";
            classFile = fullfile(folder, className + ".m");

            % The class file is written before its folder is put on the
            % path, so that MATLAB lists it when the folder is added.
            writeClass(classFile, className, ...
                ["second (1,1) double", "third (1,:) double"])
            testCase.applyFixture(PathFixture(folder));
            testCase.addTeardown(@() clear(className))

            metaType = openminds.introspection.MetaType(className);
            testCase.assertFalse(metaType.isPropertyValueScalar("third"))

            writeClass(classFile, className, ...
                ["first (1,:) double", "second (1,1) double", "third (1,:) double"])
            clear(className)

            testCase.assertNumElements(metaType.MetaClassHandle.PropertyList, 3)
            testCase.verifyFalse(metaType.isPropertyValueScalar("third"))
        end

        function testPropertyWithoutDeclaredClassIsNotMixedType(testCase)
        % Checking a property that has no declared class must answer the
        % question rather than error, and asking for its mixed type must
        % fail with an identified error.

            metaType = openminds.introspection.MetaType( ...
                'ommtest.helper.PropertyDeclarationFixture');

            testCase.verifyFalse( metaType.isPropertyMixedType('withoutDeclaredClass') )

            testCase.verifyError( ...
                @() metaType.getMixedTypeForProperty('withoutDeclaredClass'), ...
                'OPENMINDS_MATLAB:MetaType:NotAMixedType')
        end

        function testSchemaNameOfRenamedProperty(testCase)
        % A property whose schema name is not a valid identifier is
        % declared under another name. The meta type gives its schema
        % name, and leaves every other name alone.

            metaType = openminds.introspection.MetaType( ...
                'ommtest.helper.PropertyDeclarationFixture');

            testCase.verifyEqual( metaType.RenamedPropertyNames, "renamedBySchema" )

            testCase.verifyEqual( ...
                metaType.getSchemaPropertyName("renamedBySchema"), "renamed-by-schema" )
            testCase.verifyEqual( ...
                metaType.getSchemaPropertyName("scalarBySize"), "scalarBySize" )
        end

        function testFieldNamesOfDecodedStruct(testCase)
        % jsondecode rewrites a schema name that is not a valid identifier
        % with makeValidName. That field maps to the property it belongs
        % to, unless the struct also has a field named as the property.

            metaType = openminds.introspection.MetaType( ...
                'ommtest.helper.PropertyDeclarationFixture');

            testCase.verifyEqual( ...
                metaType.getPropertyNamesFromFieldNames(["renamed_by_schema", "scalarBySize"]), ...
                ["renamedBySchema", "scalarBySize"] )

            testCase.verifyEqual( ...
                metaType.getPropertyNamesFromFieldNames(["renamed_by_schema", "renamedBySchema"]), ...
                ["renamed_by_schema", "renamedBySchema"], ...
                'The declared name takes precedence over the decoded schema name.' )

            testCase.verifyEmpty( metaType.getPropertyNamesFromFieldNames(strings(1, 0)) )
        end

        function testTypeWithoutRenamedPropertiesHasNone(testCase)
        % Most generated types carry no name map. Asking is not an error,
        % and every name translates to itself.

            metaType = openminds.introspection.fromClassName( ...
                'openminds.core.actors.Person');

            testCase.verifyEmpty( metaType.RenamedPropertyNames )
            testCase.verifyEqual( metaType.getSchemaPropertyName("givenName"), "givenName" )
        end

        function testRequiredPropertiesOfGeneratedType(testCase)
        % The required properties are those the type class declares in
        % Required, by their MATLAB name, also for a property the schema
        % names differently.

            metaType = openminds.introspection.fromClassName( ...
                'openminds.core.data.GridImageStack');

            testCase.verifyEqual( metaType.RequiredPropertyNames, ...
                ["dataLocation", "dimension", "pixelSize", "zStepSize"] )
        end

        function testClassWithoutRequiredHasNoRequiredProperties(testCase)
            metaType = openminds.introspection.MetaType( ...
                'ommtest.helper.PropertyDeclarationFixture');

            testCase.verifyEqual( metaType.RequiredPropertyNames, strings(1, 0) )
        end

        function testMetaType(testCase)
            testCase.applyFixture(ommtest.helper.ModelVersionFixture(5))
            
            metaDSV = openminds.introspection.fromClassName('DatasetVersion');

            testCase.verifyTrue( metaDSV.isPropertyValueScalar('accessibility') )
            testCase.verifyFalse( metaDSV.isPropertyValueScalar('contribution') )
            
            testCase.verifyTrue( metaDSV.isPropertyWithLinkedType('accessibility') )
            testCase.verifyFalse( metaDSV.isPropertyWithLinkedType('description') )
            testCase.verifyFalse( metaDSV.isPropertyWithLinkedType('copyright') )

            testCase.verifyFalse( metaDSV.isPropertyWithEmbeddedType('accessibility') )
            testCase.verifyFalse( metaDSV.isPropertyWithEmbeddedType('description') )
            testCase.verifyTrue( metaDSV.isPropertyWithEmbeddedType('copyright') )
            testCase.verifyTrue( metaDSV.isPropertyWithEmbeddedType('contribution') )

            testCase.verifyTrue( metaDSV.isPropertyMixedType('digitalIdentifier') )
            testCase.verifyTrue( metaDSV.isPropertyMixedType('usageCondition') )
            testCase.verifyFalse( metaDSV.isPropertyMixedType('accessibility') )
            testCase.verifyFalse( metaDSV.isPropertyMixedType('contribution') )

            testCase.verifyTrue( metaDSV.isLinkedTypeOfAnyProperty("SubjectState") )
            testCase.verifyFalse( metaDSV.isLinkedTypeOfAnyProperty("Person") )

            linkedDigitalIdentifierTypes = metaDSV.listLinkedTypesForProperty('digitalIdentifier');
            testCase.verifyEqual(linkedDigitalIdentifierTypes, ...
                ["openminds.core.digitalidentifier.DOI", ...
                "openminds.core.digitalidentifier.GenericIdentifier", ...
                "openminds.core.digitalidentifier.IdentifiersDotOrgID", ...
                "openminds.core.digitalidentifier.RRID"])

            linkedUsageConditionTypes = metaDSV.listLinkedTypesForProperty('usageCondition');
            testCase.verifyEqual(linkedUsageConditionTypes, ...
                ["openminds.core.data.License", ...
                "openminds.core.data.UsageAgreement"])

            embeddedCopyrightTypes = metaDSV.listEmbeddedTypesForProperty('copyright');
            testCase.verifyEqual(embeddedCopyrightTypes, "openminds.core.data.Copyright")

            embeddedContributionTypes = metaDSV.listEmbeddedTypesForProperty('contribution');
            testCase.verifyEqual(embeddedContributionTypes, "openminds.core.actors.Contribution")
        end
    end
end

function writeClass(classFile, className, propertyDeclarations)
% Write a class with the given property declarations to classFile.
    classLines = ["classdef " + className, "    properties", "        " + propertyDeclarations, ...
        "    end", "end"];
    writelines(classLines, classFile)
end

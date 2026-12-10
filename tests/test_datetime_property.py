"""Tests for how a date or date-time property is declared.

MATLAB converts a value to a property's declared class before the property's
set method runs, and datetime cannot convert ISO 8601 text with a "T",
fractional seconds or a UTC offset. A date or date-time property is therefore
declared without a class, with validators that accept datetime or text, an
empty datetime default, and a set method that reads text as datetime.
"""

import json
import os
import re
import shutil
import tempfile
import unittest

from pipeline.translator import MATLABSchemaBuilder
from pipeline.utils import initialise_jinja_templates

VERSION = "v9.0"
SCHEMA_TYPE = "https://openminds.ebrains.eu/core/sample"
VOCAB_PREFIX = "https://openminds.ebrains.eu/vocab/"

PROPERTY_NAME = "value"
SET_METHOD = (
    f"        function set.{PROPERTY_NAME}(obj, value)\n"
    f"            obj.{PROPERTY_NAME} = openminds.internal.utility.convertToDatetime(value, \"{PROPERTY_NAME}\");\n"
    f"        end\n"
)


class DatetimePropertyTest(unittest.TestCase):

    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.root, ignore_errors=True)
        self.schema_folder = os.path.join(self.root, VERSION, "core")
        os.makedirs(self.schema_folder)

        self.output_directory = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.output_directory, ignore_errors=True)
        self.addCleanup(os.chdir, os.getcwd())

    def generate(self, property_info):
        """Return the class generated for a schema with a property of this shape."""
        payload = {
            "_type": SCHEMA_TYPE,
            "properties": {
                # A name property keeps the class out of the missing display
                # label path; only the property under test is inspected.
                f"{VOCAB_PREFIX}name": {"type": "string"},
                f"{VOCAB_PREFIX}{PROPERTY_NAME}": property_info,
            },
            "required": [],
        }
        path = os.path.join(self.schema_folder, "sample.schema.omi.json")
        with open(path, "w", encoding="utf-8") as schema_file:
            json.dump(payload, schema_file)

        os.chdir(self.output_directory)
        return MATLABSchemaBuilder(
            path,
            self.root,
            {SCHEMA_TYPE: "openminds.core.Sample"},
            initialise_jinja_templates(),
        ).translate()

    def declaration(self, generated):
        """Return the declaration of the property under test, on one line."""
        match = re.search(
            rf"(?m)^        {PROPERTY_NAME} (.*)\n(?:            (\{{.*)\n)?", generated
        )
        self.assertIsNotNone(match, f"no declaration for {PROPERTY_NAME}")
        return " ".join(part for part in match.groups() if part)

    def test_date_property_is_declared_without_a_class(self):
        generated = self.generate({"type": "string", "_formats": ["date"]})
        self.assertEqual(
            self.declaration(generated),
            f"(1,:)  ... {{mustBeScalarDateTimeOrText({PROPERTY_NAME}), "
            f"mustBeValidDate({PROPERTY_NAME})}} = datetime.empty(1,0)",
        )

    def test_date_time_property_is_declared_without_a_class(self):
        generated = self.generate({"type": "string", "_formats": ["date-time", "time"]})
        self.assertEqual(
            self.declaration(generated),
            f"(1,:)  ... {{mustBeScalarDateTimeOrText({PROPERTY_NAME}), "
            f"mustBeValidTime({PROPERTY_NAME})}} = datetime.empty(1,0)",
        )

    def test_date_property_reads_text_in_its_set_method(self):
        generated = self.generate({"type": "string", "_formats": ["date-time"]})
        self.assertIn(SET_METHOD, generated)

    def test_set_method_is_in_a_methods_block_without_attributes(self):
        # MATLAB accepts a set method only in a methods block without attributes.
        generated = self.generate({"type": "string", "_formats": ["date"]})
        block = re.search(r"(?s)\n    methods\n(.*?)\n    end\n", generated)
        self.assertIsNotNone(block, "no methods block without attributes")
        self.assertIn(f"function set.{PROPERTY_NAME}(", block.group(1))

    def test_other_property_keeps_its_class_and_has_no_set_method(self):
        generated = self.generate({"type": "string", "_formats": ["iri"]})
        # The declaration is "<size> <class> ..."; its size is tested elsewhere.
        self.assertEqual(self.declaration(generated).split()[1], "string")
        self.assertNotIn("function set.", generated)


if __name__ == "__main__":
    unittest.main()

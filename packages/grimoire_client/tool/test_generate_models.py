"""Tests for generate_models.py: python3 -m unittest discover -s tool"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import generate_models as gen  # noqa: E402


def obj(props: dict, required: list[str] | None = None, **extra) -> dict:
    return {"type": "object", "properties": props, "required": required or [], **extra}


class FieldNames(unittest.TestCase):
    def test_snake_case_becomes_camel_case(self):
        self.assertEqual(gen.field_name("game_system_id"), "gameSystemId")

    def test_reserved_words_get_a_suffix(self):
        self.assertEqual(gen.field_name("default"), "defaultValue")
        self.assertEqual(gen.field_name("in"), "inValue")

    def test_module_prefixes_are_dropped_from_class_names(self):
        self.assertEqual(gen.class_name("backend__routers__systems___schemas__FactionRef"), "FactionRef")


class Rendering(unittest.TestCase):
    def render(self, schema: dict) -> str:
        return gen.render_class("Thing", schema)

    def test_required_primitive_falls_back_to_empty(self):
        out = self.render(obj({"name": {"type": "string"}}, ["name"]))
        self.assertIn("this.name = '',", out)
        self.assertIn("name: readString(json['name']) ?? '',", out)
        self.assertIn("final String name;", out)

    def test_optional_or_nullable_fields_are_nullable(self):
        out = self.render(obj({
            "a": {"type": "integer"},
            "b": {"anyOf": [{"type": "string"}, {"type": "null"}]},
        }, ["b"]))
        self.assertIn("final int? a;", out)
        self.assertIn("final String? b;", out)

    def test_defaults_are_used(self):
        out = self.render(obj({
            "depth": {"type": "integer", "default": 2},
            "label": {"type": "string", "default": "it's $5"},
            "tags": {"type": "array", "items": {"type": "string"}, "default": []},
        }))
        self.assertIn("this.depth = 2,", out)
        self.assertIn(r"this.label = 'it\'s \$5',", out)
        self.assertIn("this.tags = const [],", out)

    def test_required_reference_defaults_to_an_empty_instance(self):
        out = self.render(obj({"user": {"$ref": "#/components/schemas/LoginUser"}}, ["user"]))
        self.assertIn("this.user = const LoginUser(),", out)
        self.assertIn("'user': user.toJson(),", out)

    def test_nullable_reference_serialises_with_null_aware_call(self):
        out = self.render(obj({"user": {"$ref": "#/components/schemas/LoginUser"}}))
        self.assertIn("'user': user?.toJson(),", out)

    def test_lists_of_references_and_maps(self):
        out = self.render(obj({
            "items": {"type": "array", "items": {"$ref": "#/components/schemas/Item"}},
            "counts": {"type": "object", "additionalProperties": {"type": "integer"}},
        }, ["items", "counts"]))
        self.assertIn("final List<Item> items;", out)
        self.assertIn("readList(json['items'], (e) => readObject(e, Item.fromJson))", out)
        self.assertIn("final Map<String, int> counts;", out)

    def test_mixed_any_of_is_an_object(self):
        out = self.render(obj({"v": {"anyOf": [{"type": "string"}, {"type": "integer"}]}}, ["v"]))
        self.assertIn("final Object? v;", out)


class Collect(unittest.TestCase):
    def test_follows_references_once(self):
        schemas = {
            "A": obj({"b": {"$ref": "#/components/schemas/B"}}),
            "B": obj({"c": {"type": "array", "items": {"$ref": "#/components/schemas/C"}}}),
            "C": obj({"b": {"$ref": "#/components/schemas/B"}}),
            "Unused": obj({}),
        }
        self.assertEqual(gen.collect(schemas, ["A"]), ["A", "B", "C"])

    def test_same_shape_schemas_share_a_class(self):
        shape = {"type": "object", "properties": {"path": {"type": "string"}}}
        schemas = {
            "a__FolderTagsOut": {**shape, "description": "maps"},
            "b__FolderTagsOut": {**shape, "description": "tokens"},
        }
        self.assertEqual(
            gen.dedupe_same_shape(schemas, ["a__FolderTagsOut", "b__FolderTagsOut"]),
            ["a__FolderTagsOut"],
        )

    def test_different_schemas_with_one_class_name_are_an_error(self):
        schemas = {
            "a__StatusResponse": {"type": "object", "properties": {"status": {"type": "string"}}},
            "b__StatusResponse": {"type": "object", "properties": {"ok": {"type": "boolean"}}},
        }
        with self.assertRaises(SystemExit):
            gen.dedupe_same_shape(schemas, ["a__StatusResponse", "b__StatusResponse"])

    def test_unknown_root_is_an_error(self):
        with self.assertRaises(SystemExit):
            gen.collect({}, ["Missing"])


if __name__ == "__main__":
    unittest.main()

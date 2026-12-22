#!/usr/bin/env python3
"""Generate Dart models from Grimoire's OpenAPI schema.

The schema comes from the Grimoire repo's own exporter
(`backend/scripts/export_openapi.py`), the same source the web frontend's
`npm run api:types` uses, so the desktop client is built against the API as it
is today rather than a hand-copied idea of it.

Only the schemas named in `tool/models.txt` are generated, plus everything they
reference. Add a name there when the client starts using a new endpoint.

    python3 tool/generate_models.py            regenerate lib/src/generated/models.g.dart
    python3 tool/generate_models.py --check    fail if the committed file is stale

The schema is read from `--schema FILE` when given; otherwise the exporter is
run in the Grimoire checkout at $GRIMOIRE_REPO (default: ../../../grimoire,
the sibling checkout in the Grimoire workspace). The exporter needs the
backend's dependencies: it runs with $PYTHON, else that checkout's .venv,
else python3.

Parsing is deliberately lenient: a self-hosted server may be older or newer
than this client, so a missing field falls back to an empty value instead of
throwing. Staleness is caught here, by --check, not at runtime.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PACKAGE = os.path.dirname(HERE)
ROOTS_FILE = os.path.join(HERE, "models.txt")
OUT = os.path.join(PACKAGE, "lib", "src", "generated", "models.g.dart")
DEFAULT_REPO = os.path.normpath(os.path.join(PACKAGE, "..", "..", "..", "grimoire"))

DART_RESERVED = {
    "abstract", "as", "assert", "async", "await", "break", "case", "catch", "class",
    "const", "continue", "covariant", "default", "deferred", "do", "dynamic", "else",
    "enum", "export", "extends", "extension", "external", "factory", "false", "final",
    "finally", "for", "function", "get", "hide", "if", "implements", "import", "in",
    "interface", "is", "late", "library", "mixin", "new", "null", "on", "operator",
    "part", "required", "rethrow", "return", "set", "show", "static", "super",
    "switch", "sync", "this", "throw", "true", "try", "typedef", "var", "void",
    "while", "with", "yield", "hashCode", "runtimeType", "toString",
}

HEADER = """// GENERATED FILE - do not edit by hand.
//
// Grimoire's OpenAPI schemas as Dart classes, produced by
// tool/generate_models.py from the schemas listed in tool/models.txt.
// Regenerate after the Grimoire API changes; `--check` fails while stale.

import '../json.dart';
"""


def load_schema(path: str | None) -> dict:
    if path:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    repo = os.environ.get("GRIMOIRE_REPO", DEFAULT_REPO)
    exporter = os.path.join(repo, "backend", "scripts", "export_openapi.py")
    if not os.path.exists(exporter):
        sys.exit(f"Grimoire exporter not found at {exporter}; set GRIMOIRE_REPO or pass --schema")
    venv = os.path.join(repo, ".venv", "bin", "python")
    python = os.environ.get("PYTHON") or (venv if os.path.exists(venv) else "python3")
    out = subprocess.run(
        [python, exporter], cwd=repo, check=True, stdout=subprocess.PIPE, text=True
    ).stdout
    return json.loads(out)


# Class names given in tool/models.txt (`<schema> as <Name>`), for schemas whose
# own names would clash with another of a different shape.
RENAMES: dict[str, str] = {}


def class_name(schema_name: str) -> str:
    """`backend__routers__systems___schemas__FactionRef` -> `FactionRef`."""
    return RENAMES.get(schema_name) or schema_name.split("__")[-1]


def field_name(json_name: str) -> str:
    parts = [p for p in re.split(r"[^0-9a-zA-Z]+", json_name) if p]
    name = parts[0] + "".join(p[:1].upper() + p[1:] for p in parts[1:])
    if name[:1].isdigit():
        name = "f" + name
    if name in DART_RESERVED:
        name += "Value"
    return name


def ref_name(node: dict) -> str | None:
    ref = node.get("$ref")
    return ref.split("/")[-1] if ref else None


def collect(schemas: dict, roots: list[str]) -> list[str]:
    """The roots plus every schema they reference, in first-seen order."""
    seen: list[str] = []

    def walk(node: object) -> None:
        if isinstance(node, dict):
            name = ref_name(node)
            if name and name not in seen:
                seen.append(name)
                walk(schemas[name])
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    for root in roots:
        if root not in schemas:
            sys.exit(f"tool/models.txt names {root!r}, which the schema does not define")
        if root not in seen:
            seen.append(root)
            walk(schemas[root])
    return seen


class Type:
    """A Dart type plus how to read it from, and write it to, decoded JSON."""

    def __init__(self, dart: str, read: str, write: str = "{v}", empty: str = "null"):
        self.dart = dart  # non-nullable spelling
        self.read = read  # expression over {v}, an Object?; must accept null
        self.write = write  # expression over {v}, a non-null value
        self.empty = empty  # value for a required field the server left out


def resolve(node: dict) -> tuple[Type, bool]:
    """Map a schema node to (Type, nullable)."""
    if "anyOf" in node:
        options = [o for o in node["anyOf"] if o.get("type") != "null"]
        nullable = len(options) < len(node["anyOf"])
        if len(options) == 1:
            inner, _ = resolve(options[0])
            return inner, nullable
        return Type("Object", "{v}"), True
    name = ref_name(node)
    if name:
        cls = class_name(name)
        # Every generated class has a const constructor whose fields all have
        # defaults, so `const Cls()` is the empty value of a required object.
        return Type(cls, f"readObject({{v}}, {cls}.fromJson)", "{v}.toJson()", f"const {cls}()"), False
    kind = node.get("type")
    if kind == "string":
        return Type("String", "readString({v})", empty="''"), False
    if kind == "integer":
        return Type("int", "readInt({v})", empty="0"), False
    if kind == "number":
        return Type("double", "readDouble({v})", empty="0"), False
    if kind == "boolean":
        return Type("bool", "readBool({v})", empty="false"), False
    if kind == "array":
        item, item_nullable = resolve(node.get("items", {}))
        item_dart = item.dart + ("?" if item_nullable else "")
        # A list whose items may be null keeps them: they hold places (a
        # comparison's columns), so dropping one would shift the rest.
        # (Unions, read as Object, still drop what doesn't parse.)
        reader = "readNullableList" if item_nullable and item.dart != "Object" else "readList"
        read = f"{reader}({{v}}, (e) => {item.read.format(v='e')})"
        write = f"{{v}}.map((e) => {item.write.format(v='e') if not item_nullable else 'e'}).toList()"
        if item_nullable and item.write != "{v}":
            write = f"{{v}}.map((e) => e == null ? null : {item.write.format(v='e')}).toList()"
        return Type(f"List<{item_dart}>", read, write, "const []"), False
    if kind == "object" and "properties" not in node:
        extra = node.get("additionalProperties")
        if isinstance(extra, dict) and extra:
            value, value_nullable = resolve(extra)
            value_dart = value.dart + ("?" if value_nullable else "")
            read = f"readMap({{v}}, (e) => {value.read.format(v='e')})"
            return Type(f"Map<String, {value_dart}>", read, empty="const {}"), False
        return Type("Map<String, Object?>", "readMap({v}, (e) => e)", empty="const {}"), False
    return Type("Object", "{v}"), True


def default_literal(value: object, typ: Type) -> str | None:
    """A Dart literal for a schema default, or None when it isn't a simple one."""
    if value is None:
        return None
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value) if typ.dart != "double" else str(float(value))
    if isinstance(value, str):
        escaped = (
            value.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$").replace("\n", "\\n")
        )
        return f"'{escaped}'"
    if value == [] and typ.dart.startswith("List<"):
        return "const []"
    if value == {} and typ.dart.startswith("Map<"):
        return "const {}"
    return None


def render_class(schema_name: str, schema: dict) -> str:
    cls = class_name(schema_name)
    props: dict = schema.get("properties", {})
    required = set(schema.get("required", []))
    fields = []
    for json_name in sorted(props):
        node = props[json_name]
        typ, nullable = resolve(node)
        fallback = default_literal(node.get("default"), typ)
        if fallback is None and not nullable and json_name not in required:
            nullable = True  # optional with no default: absent means null
        if fallback is None and not nullable:
            fallback = typ.empty
            if fallback == "null":
                nullable = True
        fields.append((json_name, field_name(json_name), typ, nullable, fallback))

    lines = []
    doc = (schema.get("description") or "").strip()
    if doc:
        for line in doc.splitlines():
            lines.append(f"/// {line}".rstrip())
    lines.append(f"class {cls} {{")
    if fields:
        lines.append(f"  const {cls}({{")
        for _, name, typ, nullable, fallback in fields:
            if nullable:
                lines.append(f"    this.{name},")
            else:
                lines.append(f"    this.{name} = {fallback},")
        lines.append("  });")
    else:
        lines.append(f"  const {cls}();")
    lines.append("")
    lines.append(f"  factory {cls}.fromJson(Map<String, Object?> json) => {cls}(")
    for json_name, name, typ, nullable, fallback in fields:
        read = typ.read.format(v=f"json['{json_name}']")
        if nullable:
            lines.append(f"    {name}: {read},")
        else:
            lines.append(f"    {name}: {read} ?? {fallback},")
    lines.append("  );")
    lines.append("")
    for json_name, name, typ, nullable, _ in fields:
        lines.append(f"  final {typ.dart}{'?' if nullable else ''} {name};")
    if fields:
        lines.append("")
    lines.append("  Map<String, Object?> toJson() => {")
    for json_name, name, typ, nullable, _ in fields:
        write = typ.write.format(v=name)
        if nullable and typ.write != "{v}":
            # `x?.toJson()` / `x?.map(...).toList()`: null short-circuits the chain.
            write = typ.write.format(v=f"{name}?")
        lines.append(f"    '{json_name}': {write},")
    lines.append("  };")
    lines.append("}")
    return "\n".join(lines)


def _shape(schema: dict) -> dict:
    """A schema without its prose, for telling two definitions apart."""
    return {k: v for k, v in schema.items() if k not in ("description", "title")}


def dedupe_same_shape(schemas: dict, names: list[str]) -> list[str]:
    """[names] with one kept of each set that share a Dart class name.

    Several routers define a model of the same name (`FolderTagsOut` for maps
    and for tokens); the schema keeps them apart with module prefixes, which
    the class names drop. When they are the same shape one class serves them
    all. When they differ the names would collide, which is an error.
    """
    kept: dict[str, str] = {}
    clashing: dict[str, list[str]] = {}
    for name in names:
        cls = class_name(name)
        first = kept.setdefault(cls, name)
        if first != name and _shape(schemas[first]) != _shape(schemas[name]):
            clashing.setdefault(cls, [first]).append(name)
    if clashing:
        sys.exit(f"schemas share a Dart class name but differ: {clashing}")
    return list(kept.values())


def generate(spec: dict) -> str:
    schemas = spec["components"]["schemas"]
    with open(ROOTS_FILE, encoding="utf-8") as fh:
        roots = []
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            name, _, rename = line.partition(" as ")
            roots.append(name.strip())
            if rename:
                RENAMES[name.strip()] = rename.strip()
    names = dedupe_same_shape(schemas, collect(schemas, roots))
    body = "\n\n".join(render_class(n, schemas[n]) for n in sorted(names, key=class_name))
    return HEADER + "\n" + body + "\n"


def dart_format(source: str) -> str:
    """The source as `dart format` would leave it, with this package's settings.

    So that formatting the repo never makes the committed file look stale.
    """
    dart = shutil.which("dart") or "/opt/homebrew/bin/dart"
    result = subprocess.run(
        [dart, "format", "--stdin-name", OUT],
        input=source,
        stdout=subprocess.PIPE,
        text=True,
        check=True,
        cwd=PACKAGE,
    )
    return result.stdout


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--schema", help="read the OpenAPI JSON from this file")
    parser.add_argument("--check", action="store_true", help="fail if the output is stale")
    args = parser.parse_args()
    output = dart_format(generate(load_schema(args.schema)))
    if args.check:
        current = open(OUT, encoding="utf-8").read() if os.path.exists(OUT) else ""
        if current != output:
            sys.exit(
                "lib/src/generated/models.g.dart is stale: run "
                "`python3 tool/generate_models.py` and commit the result"
            )
        print("models.g.dart is up to date")
        return
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as fh:
        fh.write(output)
    print(f"wrote {os.path.relpath(OUT, PACKAGE)}")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Refresh the GraphQL schema snapshot that the contract tests check against.

    python3 tool/update_schema.py [--url https://www.lesswrong.com/graphql]

Introspects the server and writes a compact description of its types to
test/support/schema.json. A field the app relies on disappearing then shows up
as a failing test and a readable diff.
"""

import argparse
import json
import pathlib
import urllib.request

TYPE_REF = "kind name " + "ofType { kind name " * 6 + "}" * 6
QUERY = f"""
{{ __schema {{ types {{
  kind name
  fields(includeDeprecated: true) {{
    name type {{ {TYPE_REF} }} args {{ name type {{ {TYPE_REF} }} }}
  }}
  inputFields {{ name type {{ {TYPE_REF} }} }}
  enumValues {{ name }}
}} }} }}
"""
OUTPUT = pathlib.Path(__file__).parent.parent / "test/support/schema.json"


def type_name(ref):
    if ref["kind"] == "NON_NULL":
        return type_name(ref["ofType"]) + "!"
    if ref["kind"] == "LIST":
        return "[" + type_name(ref["ofType"]) + "]"
    return ref["name"]


def compact(type_):
    result = {"kind": type_["kind"]}
    if type_["fields"]:
        result["fields"] = {
            field["name"]: [
                type_name(field["type"]),
                {arg["name"]: type_name(arg["type"]) for arg in field["args"]},
            ]
            for field in type_["fields"]
        }
    if type_["inputFields"]:
        result["inputs"] = {
            field["name"]: type_name(field["type"]) for field in type_["inputFields"]
        }
    if type_["enumValues"]:
        result["values"] = [value["name"] for value in type_["enumValues"]]
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="https://www.lesswrong.com/graphql")
    url = parser.parse_args().url

    request = urllib.request.Request(
        url,
        data=json.dumps({"query": QUERY}).encode(),
        headers={
            "Content-Type": "application/json",
            "User-Agent": "LessWrongMobile/2.0",
        },
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        types = json.load(response)["data"]["__schema"]["types"]

    schema = {
        type_["name"]: compact(type_)
        for type_ in sorted(types, key=lambda type_: type_["name"])
        if not type_["name"].startswith("__")
    }
    # One type per line keeps the file small and its diffs readable.
    lines = (
        f"{json.dumps(name)}: {json.dumps(value, separators=(',', ':'))}"
        for name, value in schema.items()
    )
    OUTPUT.write_text("{\n" + ",\n".join(lines) + "\n}\n")
    print(f"Wrote {len(schema)} types to {OUTPUT}")


if __name__ == "__main__":
    main()

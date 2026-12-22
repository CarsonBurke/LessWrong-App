#!/usr/bin/env python3
"""Add strings to every language at once.

    python3 tool/l10n_add.py < strings.txt

Each input line reads `key | English | Spanish`. Placeholders are written in
ICU syntax and typed from their use: `{count, plural, ...}` is a number and
`{name}` a string. Existing keys are updated. Run `flutter gen-l10n` after.
"""

import fcntl
import json
import pathlib
import re
import sys

ARB = pathlib.Path(__file__).parent.parent / "lib/l10n/arb"


def placeholders(message):
    found = {}
    for name in re.findall(r"\{(\w+)\s*,\s*(?:plural|select)", message):
        found[name] = {"type": "int"}
    for name in re.findall(r"\{(\w+)\}", message):
        # `other{posts}` inside a plural is text, not a placeholder.
        if not re.search(r"(?:=\d+|\w+)\{" + name + r"\}", message):
            found.setdefault(name, {"type": "String"})
    return found


def main():
    entries = []
    for line in sys.stdin:
        if not line.strip() or line.startswith("#"):
            continue
        parts = [part.strip() for part in line.rstrip("\n").split(" | ")]
        if len(parts) != 3:
            sys.exit(f"Expected three columns: {line!r}")
        entries.append(parts)

    with open(ARB / "app_en.arb", "r+") as en, open(ARB / "app_es.arb", "r+") as es:
        fcntl.flock(en, fcntl.LOCK_EX)
        english, spanish = json.load(en), json.load(es)
        for key, en_text, es_text in entries:
            english[key] = en_text
            spanish[key] = es_text
            found = placeholders(en_text)
            if set(found) != set(placeholders(es_text)):
                sys.exit(f"{key}: placeholders differ between languages")
            if found:
                english["@" + key] = {"placeholders": found}
            else:
                english.pop("@" + key, None)
        for file, data in ((en, english), (es, spanish)):
            file.seek(0)
            file.truncate()
            json.dump(data, file, ensure_ascii=False, indent=2)
            file.write("\n")
    print(f"{len(entries)} strings")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3

import argparse
import json
import sys


_TRUNCATED_ARRAY = object()


def short_value(value, max_len=80):
    """Return a compact printable version of primitive values."""
    text = json.dumps(value, ensure_ascii=False)
    if len(text) > max_len:
        return text[:max_len - 3] + "..."
    return text


def make_label(name, value, show_types=False, show_values=False):
    """Create the label shown in the tree."""
    if isinstance(value, dict):
        label = name
        if show_types:
            label += " {}"
        return label

    if isinstance(value, list):
        label = name
        if show_types:
            label += f" [] len={len(value)}"
        return label

    label = name

    if show_types:
        label += f" ({type(value).__name__})"

    if show_values:
        label += f": {short_value(value)}"

    return label


def get_children(value, max_array_items):
    """Return child nodes for dicts and lists."""
    if isinstance(value, dict):
        return [(str(key), child_value) for key, child_value in value.items()]

    if isinstance(value, list):
        children = []

        for index, item in enumerate(value[:max_array_items]):
            children.append((f"[{index}]", item))

        remaining = len(value) - max_array_items
        if remaining > 0:
            children.append((f"... {remaining} more item(s)", _TRUNCATED_ARRAY))

        return children

    return []


def print_json_tree(
    value,
    name="root",
    prefix="",
    is_last=True,
    max_array_items=1,
    max_depth=None,
    current_depth=0,
    show_types=False,
    show_values=False,
):
    """Recursively print JSON as a tree."""
    connector = "└── " if is_last else "├── "

    if name == "root":
        print(make_label(name, value, show_types, show_values))
    else:
        print(prefix + connector + make_label(name, value, show_types, show_values))

    if max_depth is not None and current_depth >= max_depth:
        return

    children = get_children(value, max_array_items)

    if name != "root":
        child_prefix = prefix + ("    " if is_last else "│   ")
    else:
        child_prefix = ""

    for i, (child_name, child_value) in enumerate(children):
        child_is_last = i == len(children) - 1

        if child_value is _TRUNCATED_ARRAY:
            connector = "└── " if child_is_last else "├── "
            print(child_prefix + connector + child_name)
            continue

        print_json_tree(
            child_value,
            name=child_name,
            prefix=child_prefix,
            is_last=child_is_last,
            max_array_items=max_array_items,
            max_depth=max_depth,
            current_depth=current_depth + 1,
            show_types=show_types,
            show_values=show_values,
        )


def load_json(path):
    """Load JSON from file or stdin."""
    if path == "-":
        return json.load(sys.stdin)

    with open(path, "r", encoding="utf-8") as file:
        return json.load(file)


def main():
    parser = argparse.ArgumentParser(
        description="View JSON as a tree structure."
    )

    parser.add_argument(
        "json_file",
        help="Path to JSON file. Use '-' to read from stdin."
    )

    parser.add_argument(
        "--max-array-items",
        type=int,
        default=1,
        help="Number of array/list items to show. Default: 1"
    )

    parser.add_argument(
        "--max-depth",
        type=int,
        default=None,
        help="Maximum depth to print. Default: unlimited"
    )

    parser.add_argument(
        "--types",
        action="store_true",
        help="Show value types."
    )

    parser.add_argument(
        "--values",
        action="store_true",
        help="Show primitive values."
    )

    args = parser.parse_args()

    try:
        data = load_json(args.json_file)
        print_json_tree(
            data,
            max_array_items=args.max_array_items,
            max_depth=args.max_depth,
            show_types=args.types,
            show_values=args.values,
        )

    except json.JSONDecodeError as error:
        print(f"Invalid JSON: {error}", file=sys.stderr)
        sys.exit(1)

    except FileNotFoundError:
        print(f"File not found: {args.json_file}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()

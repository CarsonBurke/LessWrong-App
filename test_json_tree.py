import io
import unittest
from contextlib import redirect_stdout

from json_tree import print_json_tree


class PrintJsonTreeTest(unittest.TestCase):
    def render(self, value, **options):
        output = io.StringIO()
        with redirect_stdout(output):
            print_json_tree(value, **options)
        return output.getvalue()

    def test_null_child_is_not_treated_as_truncation_marker(self):
        output = self.render(
            {"missing": None},
            show_types=True,
            show_values=True,
        )

        self.assertIn("missing (NoneType): null", output)

    def test_truncated_array_still_prints_summary(self):
        output = self.render([1, 2], max_array_items=1, show_values=True)

        self.assertIn("[0]: 1", output)
        self.assertIn("... 1 more item(s)", output)

    def test_primitive_root_includes_its_type_and_value(self):
        output = self.render(None, show_types=True, show_values=True)

        self.assertEqual(output, "root (NoneType): null\n")

    def test_container_root_includes_requested_type(self):
        output = self.render({}, show_types=True)

        self.assertEqual(output, "root {}\n")


if __name__ == "__main__":
    unittest.main()

import sys
import unittest
from pathlib import Path
from unittest.mock import patch

from streamlit.testing.v1 import AppTest


PROJECT_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PROJECT_DIR))

import app as streamlit_app


class StreamlitAppTests(unittest.TestCase):
    def test_page_access_is_role_scoped(self):
        self.assertTrue(streamlit_app.has_page_access("Dashboard", "VIEWER"))
        self.assertTrue(streamlit_app.has_page_access("Forecasting", "ANALYST"))
        self.assertFalse(streamlit_app.has_page_access("Users & Audit", "VIEWER"))
        self.assertFalse(streamlit_app.has_page_access("Users & Audit", "OPERATOR"))
        self.assertFalse(streamlit_app.has_page_access("Unknown", "ADMIN"))

    def test_login_screen_does_not_open_database_until_submit(self):
        with patch.object(
            streamlit_app,
            "get_pool",
            side_effect=AssertionError("Database pool should not open on login view"),
        ):
            result = AppTest.from_file(str(PROJECT_DIR / "app.py")).run()

        self.assertEqual(result.exception, [])
        self.assertIn(
            "Lake Burera Water-Level Monitoring",
            [element.value for element in result.title],
        )
        self.assertEqual(len(result.text_input), 2)


if __name__ == "__main__":
    unittest.main()

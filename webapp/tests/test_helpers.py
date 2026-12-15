import unittest

from app import (
    app,
    form_email,
    pagination,
    parse_non_negative_int,
    parse_positive_int,
    password_hash,
)


class HelperTests(unittest.TestCase):
    def test_parse_positive_integer_rejects_zero_and_non_integer(self):
        with self.assertRaises(ValueError):
            parse_positive_int("0", "количество")
        with self.assertRaises(ValueError):
            parse_positive_int("abc", "количество")

    def test_parse_positive_integer_enforces_maximum(self):
        with self.assertRaises(ValueError):
            parse_positive_int("101", "размер страницы", maximum=100)

    def test_parse_non_negative_integer_accepts_zero_and_rejects_negative(self):
        self.assertEqual(parse_non_negative_int("0", "остаток"), 0)
        with self.assertRaises(ValueError):
            parse_non_negative_int("-1", "остаток")

    def test_password_hash_uses_salt_and_pbkdf2_format(self):
        first = password_hash("a sufficiently long password")
        second = password_hash("a sufficiently long password")
        self.assertTrue(first.startswith("pbkdf2_sha256$310000$"))
        self.assertNotEqual(first, second)

    def test_email_validation_rejects_malformed_input(self):
        with app.test_request_context("/", method="POST", data={"email": "valid@example.org"}):
            self.assertEqual(form_email("email"), "valid@example.org")
        with app.test_request_context("/", method="POST", data={"email": "not-an-email"}):
            with self.assertRaises(ValueError):
                form_email("email")

    def test_pagination_clamps_page_and_caps_page_size(self):
        with app.test_request_context("/?page=99&per_page=5"):
            result = pagination(6)
        self.assertEqual(result["page"], 2)
        self.assertEqual(result["pages"], 2)
        self.assertEqual(result["offset"], 5)


if __name__ == "__main__":
    unittest.main()

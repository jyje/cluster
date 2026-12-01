import importlib.util
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "seal_argocd_admin_password", ROOT / "scripts/seal_argocd_admin_password.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)

SEALED = {"admin.password": "NEWHASH", "admin.passwordMtime": "NEWTIME"}


class ReplaceEncryptedValuesTest(unittest.TestCase):
    def test_replaces_only_the_admin_values(self):
        text = MODULE.APPLICATION.read_text()
        result = MODULE.replace_encrypted_values(text, SEALED)
        changed = [
            new for old, new in zip(text.splitlines(), result.splitlines()) if old != new
        ]
        self.assertEqual(
            [line.strip() for line in changed],
            ["admin.password: NEWHASH", "admin.passwordMtime: NEWTIME"],
        )
        self.assertEqual(len(text.splitlines()), len(result.splitlines()))

    def test_rejects_a_file_without_the_sealed_secret(self):
        with self.assertRaises(ValueError):
            MODULE.replace_encrypted_values("kind: Application\n", SEALED)


class ApplicationTest(unittest.TestCase):
    def test_no_password_hash_in_the_application(self):
        self.assertNotRegex(MODULE.APPLICATION.read_text(), r"\$2[aby]\$\d\d\$")


class CheckPasswordTest(unittest.TestCase):
    def test_rejects_unusable_passwords(self):
        MODULE.check_password("x")
        for password in ("", "x" * (MODULE.MAX_BYTES + 1), "line\nbreak-password"):
            with self.assertRaises(ValueError):
                MODULE.check_password(password)


if __name__ == "__main__":
    unittest.main()

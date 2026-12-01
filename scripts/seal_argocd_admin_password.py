#!/usr/bin/env python3
"""Set the Argo CD local admin password without putting it, or its hash, in Git.

Asks for a new password, hashes it with bcrypt, encrypts the hash and the
modification time with kubeseal, and writes only the encrypted values into the
argocd-secret SealedSecret of the Argo CD Application. Nothing is applied to the
cluster. Review the diff, commit it and sync as usual.

Requires htpasswd, kubeseal and access to the cluster that runs the
sealed-secrets controller.
"""

import argparse
import datetime
import getpass
import pathlib
import re
import subprocess
import sys

APPLICATION = pathlib.Path(__file__).resolve().parents[1] / "clusters/r4spi/apps/argocd.yaml"
KEYS = ("admin.password", "admin.passwordMtime")
# bcrypt ignores everything after 72 bytes.
MAX_BYTES = 72


def check_password(password):
    if not password:
        raise ValueError("The password must not be empty")
    if len(password.encode()) > MAX_BYTES:
        raise ValueError(f"Use at most {MAX_BYTES} bytes")
    if "\n" in password or "\r" in password:
        raise ValueError("The password must be a single line")


def hash_password(password):
    # -i reads the password from stdin, so it never shows up in the process list.
    output = subprocess.run(
        ["htpasswd", "-niBC", "12", "admin"],
        input=password + "\n", capture_output=True, text=True, check=True,
    ).stdout.strip()
    hashed = output.split(":", 1)[1]
    # Argo CD expects the 2a prefix.
    return re.sub(r"^\$2y\$", "$2a$", hashed)


def seal(value, context):
    command = [
        "kubeseal", "--raw", "--namespace", "argocd", "--name", "argocd-secret",
        "--from-file=/dev/stdin",
    ]
    if context:
        command += ["--context", context]
    return subprocess.run(
        command, input=value, capture_output=True, text=True, check=True,
    ).stdout.strip()


def replace_encrypted_values(text, sealed):
    """Replace the two encrypted values of the argocd-secret SealedSecret."""
    block = re.compile(
        r"(?P<head>kind: SealedSecret\n\s+metadata:\n\s+name: argocd-secret\n"
        r"\s+spec:\n\s+encryptedData:\n)"
        r"(?P<values>(?:\s+admin\.password(?:Mtime)?: \S+\n){2})"
    )
    matches = list(block.finditer(text))
    if len(matches) != 1:
        raise ValueError("Expected exactly one argocd-secret SealedSecret")
    values = matches[0]["values"]
    for key in KEYS:
        values, count = re.subn(
            rf"^(\s+{re.escape(key)}: )\S+$",
            lambda match: match[1] + sealed[key], values, flags=re.M,
        )
        if count != 1:
            raise ValueError(f"Expected one {key} entry")
    start, end = matches[0].span("values")
    return text[:start] + values + text[end:]


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--context", help="kubeconfig context for kubeseal")
    args = parser.parse_args()

    text = APPLICATION.read_text()
    password = getpass.getpass("New Argo CD admin password: ")
    check_password(password)
    if getpass.getpass("Repeat it: ") != password:
        raise ValueError("The passwords do not match")

    modified = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    plain = dict(zip(KEYS, (hash_password(password), modified)))
    sealed = {key: seal(value, args.context) for key, value in plain.items()}
    APPLICATION.write_text(replace_encrypted_values(text, sealed))
    print(f"Updated {APPLICATION}. Review the diff before committing.")


if __name__ == "__main__":
    try:
        main()
    except ValueError as error:
        sys.exit(str(error))
    except subprocess.CalledProcessError as error:
        sys.exit(f"{error.cmd[0]} failed: {error.stderr.strip()}")

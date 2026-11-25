#!/usr/bin/env python3
"""Generate a Sign in with Apple client secret (JWT) for Supabase's Apple provider.

Supabase -> Authentication -> Sign In / Providers -> Apple -> "Secret Key (for OAuth)".
Apple caps these at 6 months, and the dashboard refuses to save the Apple
provider once the stored secret is within 7 days of expiring.

The secret is copied to the clipboard and NOT printed (pass --print to show it).

  python scripts/apple_client_secret.py --key ~/Downloads/AuthKey_XXXXXXXXXX.p8

Requires: pip install pyjwt cryptography
"""
import argparse
import re
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import jwt  # PyJWT

TEAM_ID = "5X83WQBKD2"
CLIENT_ID = "com.liglius.tunetown"  # Services ID for web OAuth; bundle ID if native-only
MAX_LIFETIME = 15777000  # Apple's limit: 6 months, in seconds


def copy_to_clipboard(text: str) -> None:
    if sys.platform == "win32":
        subprocess.run(["clip"], input=text.encode("utf-16le"), check=True)
    elif sys.platform == "darwin":
        subprocess.run(["pbcopy"], input=text.encode(), check=True)
    else:
        for cmd in (["clip.exe"], ["wl-copy"], ["xclip", "-selection", "clipboard"]):
            try:
                subprocess.run(cmd, input=text.encode(), check=True)
                return
            except (FileNotFoundError, subprocess.CalledProcessError):
                continue
        sys.exit("No clipboard tool found; rerun with --print.")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--key", required=True, type=Path, help="Sign in with Apple .p8 private key")
    ap.add_argument("--key-id", help="Key ID (default: taken from AuthKey_<ID>.p8 file name)")
    ap.add_argument("--team-id", default=TEAM_ID)
    ap.add_argument("--client-id", default=CLIENT_ID)
    ap.add_argument("--days", type=int, default=180, help="lifetime in days (max ~182)")
    ap.add_argument("--print", action="store_true", help="print the secret instead of copying it")
    args = ap.parse_args()

    key_id = args.key_id
    if not key_id:
        m = re.fullmatch(r"AuthKey_([A-Z0-9]{10})\.p8", args.key.expanduser().name)
        if not m:
            sys.exit("Pass --key-id; it can't be read from the file name.")
        key_id = m.group(1)

    now = int(time.time())
    exp = now + min(args.days * 86400, MAX_LIFETIME)
    token = jwt.encode(
        {"iss": args.team_id, "iat": now, "exp": exp,
         "aud": "https://appleid.apple.com", "sub": args.client_id},
        args.key.expanduser().read_text(),
        algorithm="ES256",
        headers={"kid": key_id},
    )

    expires = datetime.fromtimestamp(exp, timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    if args.print:
        print(token)
    else:
        copy_to_clipboard(token)
        print("Client secret copied to clipboard.")
    print(f"key {key_id}, team {args.team_id}, client {args.client_id}; expires {expires}")


if __name__ == "__main__":
    main()

"""Index a single brew info --installed snapshot for the Bash 3.2 installer."""

import json
import sys


def inventory(data):
    for formula in data["formulae"]:
        versions = formula["installed"]
        # Homebrew determines the active order when several kegs coexist.
        if len(versions) != 1:
            continue
        yield "formula", formula["name"], formula["tap"], versions[0]["version"]
    for cask in data["casks"]:
        if cask["installed"]:
            yield "cask", cask["token"], cask["tap"], cask["installed"]


def main():
    data = json.load(sys.stdin)
    # Canonical tokens take precedence over aliases (e.g. docker vs docker-desktop).
    # Leave ambiguous names and aliases to Homebrew's own resolver.
    for kind, name, tap, version in inventory(data):
        if not tap or not version or any(c.isspace() for c in name + tap + version):
            continue
        print(f"{kind}:{name} {version}")
        if not tap.startswith("homebrew/"):
            print(f"{kind}:{tap}/{name} {version}")


if __name__ == "__main__":
    main()

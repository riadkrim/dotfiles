"""Read-only inventory checks for the Bash installers. Requires Python 3.9+."""

import json
import os
import plistlib
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path


def query(*args):
    env = dict(
        os.environ, HOMEBREW_NO_AUTO_UPDATE="1", HOMEBREW_NO_ANALYTICS="1", MAS_NO_AUTO_INDEX="1"
    )
    result = subprocess.run(args, check=False, capture_output=True, text=True, env=env, timeout=90)
    if result.returncode:
        raise RuntimeError(f"{' '.join(args)}: {result.stderr.strip() or result.returncode}")
    return result.stdout


def store_audit(ids, findings, bundles):
    # mas 7 emits one JSON object per line. Older versions provide text rows.
    labels = dict(
        re.findall(r'^\s*"(\d+)"\s*#\s*(.+)$', Path("mas_installer.sh").read_text(), re.MULTILINE)
    )
    apps = {}
    if "--json" in query("mas", "list", "--help"):
        raw = query("mas", "list", "--json").strip()
        rows = json.loads(raw) if raw.startswith("[") else map(json.loads, raw.splitlines())
        for row in rows:
            key = str(row["adamID"])
            name = row.get("displayName") or row.get("name") or key
            if key in apps:
                findings["Multiple App Store copies"].add(f"{key}  {name}")
            apps[key] = name
            bundle = row.get("bundleID")
            if bundle in bundles:
                findings["Both managers"].add(f"{bundles[bundle]} / {name} ({key})")
            if row.get("path") and not Path(row["path"]).exists():
                findings["Missing App Store bundle"].add(f"{key}  {name}")
    else:
        for line in query("mas", "list").splitlines():
            if line.strip():
                key, name = line.split(maxsplit=1)
                if not key.isdigit():
                    raise ValueError("Unexpected mas list output")
                apps[key] = name
        print("  Text-only mas inventory. Bundle matching unavailable.")
    wanted = set(ids)
    print(f"  {len(wanted)} declared · {len(apps)} installed · {len(wanted & apps.keys())} matched")
    extras = apps.keys() - wanted
    for key in sorted(wanted - apps.keys()):
        label = labels.get(key, "")
        # A matching display name warrants review, never automatic substitution.
        candidates = [
            i
            for i in extras
            if label and apps[i].removesuffix(".app").casefold() == label.casefold()
        ]
        if len(candidates) == 1:
            other = candidates[0]
            findings["Same name, different App Store ID"].add(
                f"{label}  declared {key}, installed {other}"
            )
            extras.remove(other)
        else:
            findings["Missing App Store apps"].add(f"{key}  {label}")
    for key in extras:
        findings["Additional App Store apps"].add(f"{key}  {apps[key]}")


def brew_audit(groups, findings, bundles):
    inventory = json.loads(query("brew", "info", "--json=v2", "--installed"))
    taps = set(query("brew", "tap").splitlines())
    trust = json.loads(query("brew", "trust", "--json=v1"))
    trusted = set(trust["formulae"] + trust["casks"])
    sources, aliases, requested = {}, {}, set()
    artifacts = {c["token"]: c["artifacts"] for c in inventory["casks"]}
    for kind, field, key in [("formula", "formulae", "name"), ("cask", "casks", "token")]:
        for item in inventory[field]:
            name = item[key]
            if item.get("disabled"):
                findings["Disabled"].add(name)
            old = (
                item.get("old_tokens", []) if kind == "cask" else item["aliases"] + item["oldnames"]
            )
            for alias in old:
                aliases[kind, alias] = name

    # An untrusted tap can be excluded from brew info. Read its receipt as
    # data without loading a tap definition or changing the trust policy.
    for kind, flag in [("formula", "--cellar"), ("cask", "--caskroom")]:
        root = Path(query("brew", flag).strip())
        for folder in root.iterdir():
            if folder.name.startswith(".") or folder.is_symlink() or not folder.is_dir():
                continue
            name = folder.name
            key = kind, name
            receipts = (
                list(folder.glob("*/INSTALL_RECEIPT.json"))
                if kind == "formula"
                else [folder / ".metadata/INSTALL_RECEIPT.json"]
            )
            if not receipts:
                findings["Broken receipts"].add(name)
            for path in receipts:
                try:
                    receipt = json.loads(path.read_text())
                    source = receipt["source"]["tap"]
                    if not source:
                        raise ValueError("No source tap")
                except (OSError, ValueError, KeyError, TypeError):
                    findings["Broken receipts"].add(name)
                    continue
                sources[key] = source
                if receipt.get("installed_on_request"):
                    requested.add(key)
                if kind == "cask":
                    version = receipt["source"].get("version")
                    if version and not (folder / version).is_dir():
                        findings["Broken cask records"].add(name)
                    for artifact in artifacts.get(name, receipt.get("uninstall_artifacts", [])):
                        if "app" not in artifact:
                            continue
                        app = Path(
                            artifact.get("target")
                            or "/Applications/" + Path(artifact["app"][0]).name
                        )
                        if not app.exists():
                            findings["Missing Homebrew app bundles"].add(f"{name}  {app}")
                        elif app.is_dir():
                            try:
                                info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
                                bundles[info["CFBundleIdentifier"]] = name
                            except (OSError, KeyError, plistlib.InvalidFileException):
                                findings["Unreadable app metadata"].add(name)

    declared = set(groups["tap"])
    matched = set()
    for group in ("brew", "cask"):
        for spec in groups[group]:
            tap, _, token = spec.lower().rpartition("/")
            if tap and not tap.startswith("homebrew/"):
                declared.add(tap)
            kinds = ["cask"] if group == "cask" else ["formula", "cask"]
            keys = [(kind, token) for kind in kinds]
            keys += [(kind, aliases.get((kind, token))) for kind in kinds]
            key = next((k for k in keys if k in sources), None)
            if not key:
                # Check missing official packages against the local catalog without
                # loading any third-party tap or asking for additional trust.
                if not tap or tap.startswith("homebrew/"):
                    args = ["--cask"] if group == "cask" else []
                    try:
                        data = json.loads(query("brew", "info", "--json=v2", *args, spec))
                    except RuntimeError:
                        findings["Missing, catalog lookup failed"].add(spec)
                        continue
                    if any(x.get("disabled") for x in data["formulae"] + data["casks"]):
                        findings["Disabled"].add(spec)
                        continue
                findings["Missing Homebrew packages"].add(spec)
                continue
            if key in matched:
                findings["Duplicate declarations"].add(spec)
            matched.add(key)
            if tap and sources[key] != tap:
                findings["Wrong source"].add(f"{spec}  installed from {sources[key]}")

    used = set(sources.values())
    for key, source in sources.items():
        kind, name = key
        if key not in matched and key in requested:
            findings[
                "Additional requested formulae"
                if kind == "formula"
                else "Additional requested casks"
            ].add(name)
        full = f"{source}/{name}"
        if (
            source not in ("homebrew/core", "homebrew/cask")
            and source not in trust["taps"]
            and full not in trusted
        ):
            findings["Untrusted packages"].add(full)
    findings["Missing taps"].update((declared | (used - {"homebrew/core", "homebrew/cask"})) - taps)
    findings["Additional taps"].update(taps - declared)
    findings["Taps without installed packages"].update(taps - used)
    findings["Whole-tap trust"].update(trust["taps"])
    print(
        f"  {len(groups['brew']) + len(groups['cask'])} declared · "
        f"{len(matched)} matched · {len(taps)} taps"
    )


def main(mode, items):
    groups, findings, bundles = defaultdict(list), defaultdict(set), {}
    for entry, count in Counter(items).items():
        group, name = entry.split(":", 1)
        groups[group].append(name)
        if count > 1:
            findings["Duplicate declarations"].add(name)
    incomplete = False
    for label, check, data in [
        ("Homebrew", brew_audit, groups),
        ("Mac App Store", store_audit, groups["mas"]),
    ]:
        if mode == "mas" and label == "Homebrew":
            continue
        print(label, flush=True)
        try:
            check(data, findings, bundles)
        except (
            OSError,
            RuntimeError,
            subprocess.TimeoutExpired,
            ValueError,
            KeyError,
            TypeError,
        ) as err:
            print(f"  Inventory unavailable: {err}", file=sys.stderr)
            incomplete = True
    for title, entries in findings.items():
        if entries:
            print(f"\n{title} ({len(entries)})")
            for entry in sorted(entries):
                print(f"  {entry}")
    total = sum(map(len, findings.values()))
    print(f"\nAudit {'incomplete' if incomplete else 'complete'} · {total} findings")
    return 2 if incomplete else int(bool(total))


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2:]))

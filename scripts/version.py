#!/usr/bin/env python3
"""Keep Chambers' Xcode bundle metadata and native Mac version label in sync."""

import argparse
from datetime import date, datetime
import json
from pathlib import Path
import re
import sys
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "VERSION.json"
PROJECT = ROOT / "ChambersMobileBeta.xcodeproj/project.pbxproj"
GENERATED = ROOT / "CharlesProApple/Sources/CharlesProShared/ChambersRelease.generated.swift"


def validate(value):
    if not re.fullmatch(r"\d+\.\d+\.\d+", value.get("version", "")):
        raise ValueError("Version must have three numbers, for example 0.3.0.")
    if type(value.get("build")) is not int or value["build"] < 1:
        raise ValueError("Build must be a positive integer.")
    date.fromisoformat(value["release_date"])
    if not isinstance(value.get("release_name"), str):
        raise ValueError("Release name must be text.")


def outputs(value):
    validate(value)
    project = PROJECT.read_text()
    for key, new_value in (("MARKETING_VERSION", value["version"]), ("CURRENT_PROJECT_VERSION", str(value["build"]))):
        project, count = re.subn(
            rf"(?m)^(\s*{key} = )[^;]+;",
            lambda match: match[1] + new_value + ";",
            project,
        )
        if count != 2:
            raise ValueError(f"Expected Debug and Release {key} settings; found {count}. No files changed.")
    quote = lambda text: json.dumps(text, ensure_ascii=False)
    swift = (
        "// Generated from VERSION.json by scripts/version.py. Do not edit by hand.\n"
        "enum ChambersRelease {\n"
        f"    static let version = {quote(value['version'])}\n"
        f"    static let build = {quote(str(value['build']))}\n"
        f"    static let name = {quote(value['release_name'])}\n"
        f"    static let date = {quote(value['release_date'])}\n"
        "}\n"
    )
    return {PROJECT: project, GENERATED: swift}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command")
    for command in ("show", "check", "sync", "bump-build"):
        commands.add_parser(command)
    release = commands.add_parser("release")
    release.add_argument("version", help="New feature or patch version, for example 0.4.0")
    release.add_argument("--name", help="Short description shown in Settings")
    args = parser.parse_args()
    value = json.loads(MANIFEST.read_text())
    validate(value)
    if args.command in (None, "show"):
        print(f"Chambers {value['version']} (Build {value['build']}) — {value['release_name']}")
        return
    if args.command in ("bump-build", "release"):
        if args.command == "release":
            if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
                raise ValueError("Version must have three numbers, for example 0.4.0.")
            if tuple(map(int, args.version.split("."))) <= tuple(map(int, value["version"].split("."))):
                raise ValueError("A release version must increase. Use bump-build for another build of the current version.")
            value["version"] = args.version
            value["release_name"] = args.name or "Chambers update"
        value["build"] += 1
        value["release_date"] = datetime.now(ZoneInfo("America/Chicago")).date().isoformat()
    files = outputs(value)
    if args.command == "check":
        stale = [str(path.relative_to(ROOT)) for path, content in files.items() if not path.exists() or path.read_text() != content]
        if stale:
            raise ValueError("Version metadata differs: " + ", ".join(stale) + ". Run python3 scripts/version.py sync.")
        print(f"Version metadata consistent: {value['version']} (Build {value['build']}).")
        return
    if args.command in ("bump-build", "release"):
        files[MANIFEST] = json.dumps(value, indent=2, ensure_ascii=False) + "\n"
    # Only the version/build settings and generated metadata are written. Bundle
    # identifiers, signing, Keychain, sessions and source documents are untouched.
    for path, content in files.items():
        if not path.exists() or path.read_text() != content:
            temporary = path.with_name(path.name + ".tmp")
            temporary.write_text(content)
            temporary.replace(path)
    print(f"Chambers {value['version']} (Build {value['build']})")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError) as error:
        print(f"Versioning error: {error}", file=sys.stderr)
        sys.exit(1)

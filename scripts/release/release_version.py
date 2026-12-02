#!/usr/bin/env python3
"""Release version helper: tag format, next version, monotonic build number.

A release is a git tag `vMAJOR.MINOR.PATCH+BUILD`. The build number never
decreases: a new release gets max(file build, highest `v*` tag build) + 1,
and a pull request may not lower the build number on main.

Commands (all print `key=value` lines; non-zero exit and a message on stderr
when a rule is broken):

  resolve  --json F --pubspec F [--tag T] [--tags-stdin]
      Read the version and build the files declare. They must agree with each
      other and, with --tag, with the tag. With --tags-stdin (one tag name per
      line, `refs/tags/` prefix allowed), no other release tag may have a
      build number at or above this one.
  next     --bump patch|minor|major --json F --pubspec F   (tags on stdin)
      Print the next version, build and tag.
  check-pr --base-json F --head-json F --pubspec F
      Fail if the head build is below the base build, if a version change does
      not raise the build, or if version.json and pubspec.yaml disagree.
"""
import argparse
import json
import re
import sys

TAG_RE = re.compile(r"^v(\d+)\.(\d+)\.(\d+)\+(\d+)$")
VERSION_RE = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")
PUBSPEC_RE = re.compile(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", re.MULTILINE)


class ReleaseError(Exception):
    pass


def parse_tag(tag):
    m = TAG_RE.match(tag.strip())
    if not m:
        raise ReleaseError(f"tag {tag!r} is not vMAJOR.MINOR.PATCH+BUILD")
    return f"{m.group(1)}.{m.group(2)}.{m.group(3)}", int(m.group(4))


def tag_builds(lines):
    """Builds of every release tag in `lines`; other tag names are ignored."""
    builds = {}
    for line in lines:
        name = line.strip()
        if name.startswith("refs/tags/"):
            name = name[len("refs/tags/"):]
        if TAG_RE.match(name):
            builds[name] = parse_tag(name)[1]
    return builds


def read_json(path):
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)
    version = str(data["version"]).split("+")[0]
    if not VERSION_RE.match(version):
        raise ReleaseError(f"{path}: bad version {version!r}")
    try:
        build = int(str(data["build_number"]))
    except ValueError:
        raise ReleaseError(f"{path}: bad build_number {data['build_number']!r}")
    return version, build


def read_pubspec(path):
    with open(path, encoding="utf-8") as fh:
        m = PUBSPEC_RE.search(fh.read())
    if not m:
        raise ReleaseError(f"{path}: no `version: X.Y.Z+BUILD` line")
    return m.group(1), int(m.group(2))


def read_files(json_path, pubspec_path):
    jv = read_json(json_path)
    pv = read_pubspec(pubspec_path)
    if jv != pv:
        raise ReleaseError(
            f"{json_path} says {jv[0]}+{jv[1]} but {pubspec_path} says {pv[0]}+{pv[1]}"
        )
    return jv


def bump(version, kind):
    major, minor, patch = (int(p) for p in version.split("."))
    if kind == "major":
        return f"{major + 1}.0.0"
    if kind == "minor":
        return f"{major}.{minor + 1}.0"
    if kind == "patch":
        return f"{major}.{minor}.{patch + 1}"
    raise ReleaseError(f"unknown bump {kind!r}")


def next_release(version, build, kind, existing_tag_builds):
    floor = max([build, *existing_tag_builds])
    new_version, new_build = bump(version, kind), floor + 1
    return new_version, new_build, f"v{new_version}+{new_build}"


def check_pr(base, head):
    """base and head are (version, build). Returns None or raises."""
    if head[1] < base[1]:
        raise ReleaseError(f"build number decreases: {base[1]} -> {head[1]}")
    if head[0] != base[0] and head[1] <= base[1]:
        raise ReleaseError(
            f"version changes {base[0]} -> {head[0]} without a higher build ({head[1]})"
        )


def resolve(json_path, pubspec_path, tag=None, tags=None):
    version, build = read_files(json_path, pubspec_path)
    if tag:
        tv, tb = parse_tag(tag)
        if (tv, tb) != (version, build):
            raise ReleaseError(
                f"tag {tag} does not match the commit's version files ({version}+{build})"
            )
        if tags is not None:
            others = [b for name, b in tag_builds(tags).items() if name != tag]
            if others and max(others) >= build:
                raise ReleaseError(
                    f"build {build} is not above the highest other release tag ({max(others)})"
                )
    return version, build


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("resolve")
    r.add_argument("--json", required=True)
    r.add_argument("--pubspec", required=True)
    r.add_argument("--tag")
    r.add_argument("--tags-stdin", action="store_true")
    n = sub.add_parser("next")
    n.add_argument("--bump", required=True, choices=["patch", "minor", "major"])
    n.add_argument("--json", required=True)
    n.add_argument("--pubspec", required=True)
    c = sub.add_parser("check-pr")
    c.add_argument("--base-json", required=True)
    c.add_argument("--head-json", required=True)
    c.add_argument("--pubspec", required=True)
    args = ap.parse_args(argv)
    try:
        if args.cmd == "resolve":
            tags = sys.stdin.read().splitlines() if args.tags_stdin else None
            v, b = resolve(args.json, args.pubspec, args.tag, tags)
            print(f"version={v}\nbuild={b}")
        elif args.cmd == "next":
            v, b = read_files(args.json, args.pubspec)
            builds = tag_builds(sys.stdin.read().splitlines()).values()
            nv, nb, tag = next_release(v, b, args.bump, builds)
            print(f"version={nv}\nbuild={nb}\ntag={tag}")
        else:
            head = read_files(args.head_json, args.pubspec)
            check_pr(read_json(args.base_json), head)
            print(f"ok build={head[1]}")
    except (ReleaseError, OSError, KeyError, ValueError) as err:
        print(f"::error::{err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

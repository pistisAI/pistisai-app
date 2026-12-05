#!/usr/bin/env python3
"""
Check that the system Python version satisfies the range declared in the
Hermes manifest (supported-hermes.json). The installer runs this script
before downloading anything, to fail early on incompatible hosts.

Usage: check_python_version.py [MANIFEST_PATH]

Env:   HERMES_MANIFEST    alternative manifest path (honoured when no arg)
"""

import os
import sys
import json
from packaging.version import Version, parse


def get_system_python_version():
    """Get the system Python version as a packaging.version.Version object."""
    return parse('.'.join(map(str, sys.version_info[:3])))


def load_manifest(manifest_path):
    """Load the Hermes manifest JSON file."""
    with open(manifest_path, 'r') as f:
        return json.load(f)


def satisfies_range(version, min_version, max_version):
    """
    Check if version satisfies the range [min_version, max_version).
    Returns True if min_version <= version < max_version.
    """
    return parse(min_version) <= version < parse(max_version)


def main():
    # Determine manifest path: arg or HERMES_MANIFEST or default
    if len(sys.argv) > 1:
        manifest_path = sys.argv[1]
    else:
        manifest_path = os.environ.get(
            'HERMES_MANIFEST',
            os.path.join(os.path.dirname(__file__), '../../assets/pistisai/hermes/supported-hermes.json')
        )

    # Resolve manifest path to absolute
    manifest_path = os.path.abspath(manifest_path)

    # Load manifest
    try:
        manifest = load_manifest(manifest_path)
    except Exception as e:
        print(f"FAIL: Could not load manifest {manifest_path}: {e}", file=sys.stderr)
        return 1

    # Get Python version constraints
    try:
        python_constraints = manifest['python']
        min_version = python_constraints['min']
        max_version = python_constraints['maxExclusive']
    except KeyError as e:
        print(f"FAIL: Manifest missing required field: {e}", file=sys.stderr)
        return 1

    # Get system Python version
    system_version = get_system_python_version()

    # Check if system version satisfies the range
    if satisfies_range(system_version, min_version, max_version):
        print(f"OK: System Python {system_version} satisfies Hermes requirement {min_version} <= v < {max_version}")
        return 0
    else:
        print(f"FAIL: System Python {system_version} does not satisfy Hermes requirement {min_version} <= v < {max_version}", file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
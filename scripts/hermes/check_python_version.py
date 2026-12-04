#!/usr/bin/env python3
"""
Check that the system Python version satisfies the range in supported-hermes.json.
"""

import json
import sys
import subprocess


def main():
    manifest_path = "assets/pistisai/hermes/supported-hermes.json"
    
    with open(manifest_path) as f:
        manifest = json.load(f)
        
    python_range = manifest["python"]
    min_ver = tuple(map(int, python_range["min"].split(".")))
    max_ver = tuple(map(int, python_range["maxExclusive"].split(".")))
    
    # Get system python version
    result = subprocess.run([sys.executable, "--version"], capture_output=True, text=True)
    if not result.stdout.startswith("Python "):
        print(f"FAIL: Could not determine Python version from: {result.stdout}")
        return 1
        
    version_str = result.stdout.split()[1]
    sys_ver = tuple(map(int, version_str.split(".")))
    
    if sys_ver >= min_ver and sys_ver < max_ver:
        print(f"OK: System Python {version_str} satisfies Hermes requirement {python_range['min']} <= v < {python_range['maxExclusive']}")
        return 0
    else:
        print(f"FAIL: System Python {version_str} does not satisfy Hermes requirement {python_range['min']} <= v < {python_range['maxExclusive']}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
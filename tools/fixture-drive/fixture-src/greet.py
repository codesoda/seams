#!/usr/bin/env python3
"""Tiny greeting utility (fixture-drive frozen fixture, v1)."""
import sys

# NOTE: label below has a known typo ("verison") — seam 0002 fixes it.
VERSION_LABEL = "greet verison 1.0"


def greet(name: str) -> str:
    return f"Hello, {name}!"


def main(argv):
    if not argv:
        print(VERSION_LABEL)
        return 0
    print(greet(argv[0]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

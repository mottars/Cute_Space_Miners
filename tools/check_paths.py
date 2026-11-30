#!/usr/bin/env python3
"""Checks every script(.Parent)*:WaitForChild("...") chain in src/ against the
Rojo file layout. A wrong path makes WaitForChild wait forever, which freezes
the bootstrap with no error message."""
import os
import re
import sys

PATTERN = re.compile(r'script((?:\.Parent)*)((?::WaitForChild\("[^"]+"\))+)')


def instance_path(path: str) -> str:
    folder, name = os.path.split(path)
    stem = name.split(".")[0]
    return folder if stem == "init" else os.path.join(folder, stem)


def children(path: str) -> set:
    if not os.path.isdir(path):
        return set()
    return {entry.split(".")[0] for entry in os.listdir(path)}


problems = 0
for root, _, files in os.walk("src"):
    for file in files:
        if not file.endswith(".luau"):
            continue
        path = os.path.join(root, file)
        for number, line in enumerate(open(path, encoding="utf-8"), 1):
            for match in PATTERN.finditer(line):
                current = instance_path(path)
                for _ in range(match.group(1).count(".Parent")):
                    current = os.path.dirname(current)
                for name in re.findall(r'"([^"]+)"', match.group(2)):
                    if name not in children(current):
                        print(f"{path}:{number}: {name} is not inside {current}")
                        problems += 1
                        break
                    current = os.path.join(current, name)

if problems:
    sys.exit(1)
print("OK: script paths match the file layout.")

#!/usr/bin/env python3
"""License-free structural and C# syntax checks for the Unity migration."""
from __future__ import annotations

import json
import sys
from pathlib import Path

from tree_sitter import Language, Parser
import tree_sitter_c_sharp

ROOT = Path(__file__).resolve().parents[1]
UNITY = ROOT / "UnityProject"
LANGUAGE = Language(tree_sitter_c_sharp.language())
PARSER = Parser(LANGUAGE)


def walk(node):
    yield node
    for child in node.children:
        yield from walk(child)


def check_csharp() -> int:
    files = sorted((UNITY / "Assets").rglob("*.cs"))
    if not files:
        print("ERROR: no Unity C# source files found")
        return 1
    errors = 0
    for path in files:
        source = path.read_bytes()
        tree = PARSER.parse(source)
        bad = [n for n in walk(tree.root_node) if n.type == "ERROR" or n.is_missing]
        for node in bad:
            point = node.start_point
            print(f"{path.relative_to(ROOT)}:{point.row + 1}:{point.column + 1}: "
                  f"C# syntax {node.type}")
            errors += 1
    print(f"C# syntax: {len(files)} files, {errors} parser errors")
    return errors


def check_assemblies() -> int:
    asmdefs = list((UNITY / "Assets").rglob("*.asmdef"))
    names = set()
    parsed = []
    errors = 0
    for path in asmdefs:
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            name = data["name"]
            names.add(name)
            parsed.append((path, data))
        except (OSError, ValueError, KeyError) as exc:
            print(f"{path.relative_to(ROOT)}: invalid asmdef: {exc}")
            errors += 1

    for path, data in parsed:
        for reference in data.get("references", []):
            if reference.startswith("GTArus.") and reference not in names:
                print(f"{path.relative_to(ROOT)}: unresolved assembly reference {reference}")
                errors += 1

    manifest_path = UNITY / "Packages" / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    package_dependencies = manifest.get("dependencies", {})
    required = {
        "Unity.InputSystem": "com.unity.inputsystem",
        "Unity.RenderPipelines.Universal.Runtime": "com.unity.render-pipelines.universal",
        "Unity.Newtonsoft.Json": "com.unity.nuget.newtonsoft-json",
    }
    for assembly, package in required.items():
        used = any(assembly in data.get("references", []) for _, data in parsed)
        if used and package not in package_dependencies:
            print(f"{assembly} is referenced but {package} is absent from Packages/manifest.json")
            errors += 1

    print(f"Assembly definitions: {len(parsed)} files, {errors} structural errors")
    return errors


def main() -> int:
    errors = check_csharp() + check_assemblies()
    if errors:
        print(f"Unity source validation FAILED: {errors} error(s)")
        return 1
    print("Unity source validation PASSED (syntax and assembly/package structure only).")
    return 0


if __name__ == "__main__":
    sys.exit(main())

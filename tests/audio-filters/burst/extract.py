#!/usr/bin/env python3
"""Writes each audio filter worklet class to a file of its own, the way
the ceramic build does it for the worklets of an app (see
tools/src/tools/AudioWorkletsExtract.hx): only the text of the class is kept,
with a fixed set of imports.

Usage: extract.py <out dir> <source.hx>:<package>:<ClassName> ...
"""
import os
import sys

IMPORTS = """
import ceramic.AudioFilterWorklet;
import ceramic.AudioFilterBuffer;
import ceramic.Float32Array;
import ceramic.UInt8Array;
import haxe.ds.Vector;

"""


def class_text(source, name):
    start = source.index("class " + name + " extends AudioFilterWorklet")
    depth = 0
    i = source.index("{", start)
    while True:
        c = source[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return source[start:i + 1]
        i += 1


def main():
    out = sys.argv[1]
    for spec in sys.argv[2:]:
        path, package, name = spec.split(":")
        with open(path) as f:
            text = class_text(f.read(), name)
        folder = os.path.join(out, *package.split(".")) if package else out
        os.makedirs(folder, exist_ok=True)
        header = ("package " + package + ";\n") if package else ""
        with open(os.path.join(folder, name + ".hx"), "w") as f:
            f.write(header + IMPORTS + text + "\n")


main()

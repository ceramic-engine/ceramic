#!/usr/bin/env python3
"""Compares two lists of numbers, one per line. Usage: compare.py a b"""
import math
import sys


def read(path):
    with open(path) as f:
        return [float(line) for line in f if line.strip()]


a = read(sys.argv[1])
b = read(sys.argv[2])
if len(a) != len(b):
    print("FAILED: %d values against %d" % (len(a), len(b)))
    sys.exit(1)
worst = 0.0
for i in range(len(a)):
    if math.isnan(a[i]) and math.isnan(b[i]):
        continue
    diff = abs(a[i] - b[i])
    worst = max(worst, diff)
    if diff > 1e-6 * max(1.0, abs(a[i]), abs(b[i])):
        print("FAILED: value %d is %r, expected %r" % (i, b[i], a[i]))
        sys.exit(1)
loud = max(abs(v) for v in a) if a else 0.0
print("%d samples, largest difference %.3g, loudest sample %.3g" % (len(a), worst, loud))
if loud < 0.01:
    print("FAILED: the filters gave silence")
    sys.exit(1)

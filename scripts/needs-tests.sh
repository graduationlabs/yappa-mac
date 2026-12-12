#!/bin/sh
# Reads changed file names on standard input. Succeeds if any of them can change the result of the tests.
grep -Eq '^(Sources/|Tests/|scripts/|Package\.(swift|resolved)$|Makefile$|\.github/workflows/ci\.yml$)'

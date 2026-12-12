#!/bin/sh
# Checks that the first line of a message follows Conventional Commits.
# Usage: check-commit-message.sh "<message>"  or  check-commit-message.sh --file <path>
if [ "$1" = "--file" ]; then
    subject=$(head -n 1 "$2")
else
    subject=$(printf '%s\n' "$1" | head -n 1)
fi
pattern='^(feat|fix|docs|chore|refactor|test|build|perf|style|ci|revert)(\([^)]+\))?!?: .+'
if printf '%s\n' "$subject" | grep -Eq "$pattern"; then
    exit 0
fi
printf 'Not a conventional commit message: %s\n' "$subject" >&2
exit 1

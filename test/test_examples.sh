#!/bin/bash

# Checks that examples/README.1 is up to date. examples/README.pdf is not
# compared, since it is different each time it is generated.

MD2MAN="${MD2MAN:-$PWD/md2man}"
PASSED=0
FAILED=0

TMP_DIR=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP_DIR"' EXIT

pass() {
    echo "Test passed for $1"
    PASSED=$((PASSED + 1))
}

fail() {
    echo "Test failed for $1"
    FAILED=$((FAILED + 1))
}

# This must be the same command as in the gen-examples target of the Makefile
sed "/\.svg/d" README.md | "$MD2MAN" > "$TMP_DIR/README.1"
status=$?

if [ "$status" -ne 0 ]; then
    echo "Exit status $status"
    fail "examples/README.1"
elif diff "$TMP_DIR/README.1" examples/README.1; then
    pass "examples/README.1"
else
    echo "Run 'make gen-examples' to update the examples"
    fail "examples/README.1"
fi

echo "$PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]

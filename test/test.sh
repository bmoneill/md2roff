#!/bin/bash

[ -z "$MD2MS" ] && echo "MD2MS environment variable is not set." && exit 1
[ -z "$MD2MAN" ] && echo "MD2MAN environment variable is not set." && exit 1

# Used only by the test_*.sh scripts
export MD2ROFF="${MD2ROFF:-$PWD/md2roff}"

TEST_DIR="$PWD/test"
TEST_INPUT_DIR="$TEST_DIR/input"
TEST_OUTPUT_DIR="$TEST_DIR/output"
PASSED=0
FAILED=0

OUTPUT_FILE=$(mktemp) || exit 1
trap 'rm -f "$OUTPUT_FILE"' EXIT

pass() {
    echo "Test passed for $1"
    PASSED=$((PASSED + 1))
}

fail() {
    echo "Test failed for $1"
    FAILED=$((FAILED + 1))
}

check_output() {
    local status="$1"
    local name="$2"
    local expected_output_file="$3"

    if [ "$status" -ne 0 ]; then
        echo "Exit status $status"
        fail "$name"
    elif diff "$OUTPUT_FILE" "$expected_output_file"; then
        pass "$name"
    else
        fail "$name"
    fi
}

test_md2ms() {
    local input_file="$1"
    local expected_output_file="$2"

    "$MD2MS" "$input_file" > "$OUTPUT_FILE"
    check_output $? "$input_file (md2ms)" "$expected_output_file"
}

test_md2man() {
    local input_file="$1"
    local expected_output_file="$2"

    "$MD2MAN" < "$input_file" > "$OUTPUT_FILE"
    check_output $? "$input_file (md2man)" "$expected_output_file"
}

test_script() {
    local script="$1"

    if "$script"; then
        pass "$script"
    else
        fail "$script"
    fi
}

for f in "$TEST_INPUT_DIR"/*.md; do
    base_name=$(basename "$f" .md)
    test_md2ms "$f" "$TEST_OUTPUT_DIR/${base_name}.ms"
    test_md2man "$f" "$TEST_OUTPUT_DIR/${base_name}.man"
done

for f in "$TEST_DIR"/test_*.sh; do
    # Without a match, the pattern itself is left in $f
    [ -e "$f" ] || continue
    test_script "$f"
done

echo "Tests completed: $PASSED passed, $FAILED failed."
if [ $FAILED -ne 0 ]; then
    exit 1
else
    exit 0
fi

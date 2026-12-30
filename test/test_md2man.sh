#!/bin/bash

MD2MAN="${MD2MAN:-$PWD/md2man}"
TEST_INPUT_DIR="$PWD/test/md2man"
PASSED=0
FAILED=0

TMP_DIR=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP_DIR"' EXIT

pass() {
    echo "Test passed for md2man: $1"
    PASSED=$((PASSED + 1))
}

fail() {
    echo "Test failed for md2man: $1"
    FAILED=$((FAILED + 1))
}

# Compare a file with the expected contents
check_file() {
    local name="$1"
    local expected="$2"
    local file="$3"

    if printf '%s\n' "$expected" | diff - "$file"; then
        pass "$name"
    else
        fail "$name"
    fi
}

# Convert the input and compare the result with the expected output
check_text() {
    local name="$1"
    local input="$2"
    local expected="$3"
    shift 3

    printf "$input" | "$MD2MAN" "$@" > "$TMP_DIR/out"
    check_file "$name" "$expected" "$TMP_DIR/out"
}

check_status() {
    local name="$1"
    local expected="$2"
    shift 2

    "$MD2MAN" "$@" > "$TMP_DIR/stdout" 2> "$TMP_DIR/stderr" < /dev/null
    local status=$?
    if [ "$status" -eq "$expected" ]; then
        pass "$name"
    else
        echo "Exit status $status instead of $expected"
        fail "$name"
    fi
}

check_contains() {
    local name="$1"
    local file="$2"
    local text="$3"

    if grep -qF -- "$text" "$file"; then
        pass "$name"
    else
        cat "$file"
        fail "$name"
    fi
}

for f in "$TEST_INPUT_DIR"/*.md; do
    "$MD2MAN" "$f" > "$TMP_DIR/out"
    if diff "$TMP_DIR/out" "${f%.md}.man"; then
        pass "$(basename "$f")"
    else
        fail "$(basename "$f")"
    fi
done

# Options
printf '# Title\n\nText\n' > "$TMP_DIR/in.md"
cp "$TMP_DIR/in.md" "$TMP_DIR/copy.md"
check_status "-o" 0 -o "$TMP_DIR/out.1" "$TMP_DIR/in.md"
check_file "-o output" $'.TH "Title" 1\nText' "$TMP_DIR/out.1"
if cmp "$TMP_DIR/in.md" "$TMP_DIR/copy.md"; then
    pass "-o keeps the input"
else
    fail "-o keeps the input"
fi
ln -s in.md "$TMP_DIR/link.md"
for output in in.md link.md; do
    check_status "-o $output with the same input" 1 -o "$TMP_DIR/$output" "$TMP_DIR/in.md"
    check_file "-o $output keeps the input" "$(cat "$TMP_DIR/copy.md")" "$TMP_DIR/in.md"
done
"$MD2MAN" -o "$TMP_DIR/out.2" < "$TMP_DIR/in.md"
check_file "-o with stdin" $'.TH "Title" 1\nText' "$TMP_DIR/out.2"
check_text "-t" '# Title\n\nText\n\n# Second\n' \
    $'.TH MYPAGE 1 "May 2025" "mypage" "User Commands"\n.SH "Title"\nText\n.SH "Second"' \
    -t 'MYPAGE 1 "May 2025" "mypage" "User Commands"'
check_text "no heading" 'Text\n' $'.TH UNTITLED 1\nText'

for option in -h --help; do
    check_status "$option" 0 $option
    check_contains "$option output" "$TMP_DIR/stdout" "Usage: "
done
check_status "--version" 0 --version
check_contains "--version output" "$TMP_DIR/stdout" "md2man "
check_status "unknown option" 1 -x
check_contains "unknown option output" "$TMP_DIR/stderr" "Usage: "
check_status "missing argument" 1 -o
check_status "too many files" 1 "$TMP_DIR/in.md" "$TMP_DIR/copy.md"
check_status "missing input" 1 -o "$TMP_DIR/out.1" "$TMP_DIR/missing.md"
check_file "missing input keeps the output" $'.TH "Title" 1\nText' "$TMP_DIR/out.1"
check_status "unreadable input" 1 "$TMP_DIR"

# Input that is hard to keep in a fixture
check_text "heading at the end of the file" '# A\n\n## B' $'.TH "A" 1\n.SH "B"'
check_text "code block at the end of the file" '# A\n```\nx\n```' \
    $'.TH "A" 1\n.RS 4\n.nf\n.if t .ft CR\nx\n.ft R\n.fi\n.RE'
check_text "CRLF" '# A\r\n\r\n**b**\r\n- c\r\n' $'.TH "A" 1\n\\fBb\\fR\n.IP \\(bu 2\nc'
check_text "byte order mark" '\357\273\277# A\n' '.TH "A" 1'
check_text "Latin-1" 'caf\351\n' $'.TH UNTITLED 1\ncaf\\[u00E9]'

{
    echo '```'
    for ((i = 0; i < 5000; i++)); do
        echo "This is line $i of the code block"
    done
    echo '```'
} > "$TMP_DIR/long.md"
"$MD2MAN" "$TMP_DIR/long.md" > "$TMP_DIR/long.man"
if [ "$(grep -c '^This is line' "$TMP_DIR/long.man")" -eq 5000 ]; then
    pass "long code block"
else
    fail "long code block"
fi

# Check that roff formatters accept the output
if command -v groff > /dev/null && printf '.TH A 1\n.SH B\nC\n' | groff -man -Tutf8 > /dev/null 2>&1; then
    "$MD2MAN" README.md > "$TMP_DIR/README.man"
    for f in test/output/*.man "$TEST_INPUT_DIR"/*.man "$TMP_DIR"/*.man; do
        if groff -man -ww -Tutf8 "$f" 2>&1 > /dev/null | grep .; then
            fail "groff $(basename "$f")"
        else
            pass "groff $(basename "$f")"
        fi
    done

    echo 'INCLUDED' > "$TMP_DIR/secret.txt"
    printf '# A\n.so secret.txt\n\n- .so secret.txt\n\n```\n.so secret.txt\n```\n' > "$TMP_DIR/so.md"
    "$MD2MAN" "$TMP_DIR/so.md" > "$TMP_DIR/so.man"
    if (cd "$TMP_DIR" && groff -man -Tutf8 so.man) | grep INCLUDED; then
        fail "requests in the input"
    else
        pass "requests in the input"
    fi
else
    echo "groff with the man macros is not available, skipping its checks"
fi

if command -v mandoc > /dev/null; then
    for f in test/output/*.man "$TEST_INPUT_DIR"/*.man; do
        if mandoc -Tlint -Werror "$f"; then
            pass "mandoc $(basename "$f")"
        else
            fail "mandoc $(basename "$f")"
        fi
    done
else
    echo "mandoc is not available, skipping its checks"
fi

echo "$PASSED passed, $FAILED failed"
[ $FAILED -eq 0 ]

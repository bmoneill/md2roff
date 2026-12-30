#!/bin/bash

MD2MS="${MD2MS:-$PWD/md2ms}"
TEST_DIR="$PWD/test/md2ms"
TMP_DIR=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP_DIR"' EXIT
PASSED=0
FAILED=0

# The font fallback that starts every document
HEAD=".if !F CR .ftr CR R"

pass() {
    echo "Test passed for $1"
    PASSED=$((PASSED + 1))
}

fail() {
    echo "Test failed for $1"
    FAILED=$((FAILED + 1))
}

# check name expected actual
check() {
    if [ "$2" = "$3" ]; then
        pass "$1"
    else
        fail "$1"
        diff <(echo "$2") <(echo "$3")
    fi
}

# check_file name expected_file actual_file
check_file() {
    if cmp -s "$2" "$3"; then
        pass "$1"
    else
        fail "$1"
        diff "$2" "$3"
    fi
}

# check_status name expected_status command...
check_status() {
    local name="$1"
    local expected="$2"
    shift 2
    "$@" > "$TMP_DIR/stdout" 2> "$TMP_DIR/stderr" < /dev/null
    check "$name" "$expected" "$?"
}

test_documents() {
    for f in "$TEST_DIR"/*.md; do
        "$MD2MS" "$f" > "$TMP_DIR/out.ms"
        check_file "$f" "${f%.md}.ms" "$TMP_DIR/out.ms"
    done
}

test_options() {
    local input="$TMP_DIR/input.md"
    printf '# Heading\n\nText\n' > "$input"
    "$MD2MS" "$input" > "$TMP_DIR/expected.ms"

    "$MD2MS" -o "$TMP_DIR/out.ms" "$input" > "$TMP_DIR/stdout"
    check_file "-o" "$TMP_DIR/expected.ms" "$TMP_DIR/out.ms"
    check "-o leaves stdout empty" "" "$(cat "$TMP_DIR/stdout")"
    check "-o leaves the input alone" "$(printf '# Heading\n\nText\n')" "$(cat "$input")"
    "$MD2MS" -o "$TMP_DIR/stdin.ms" < "$input"
    check_file "-o with stdin" "$TMP_DIR/expected.ms" "$TMP_DIR/stdin.ms"

    check "-t" "$(printf '%s\n.TL\nMy \\e "Title"\n.PP\nText' "$HEAD")" \
        "$(echo Text | "$MD2MS" -t 'My \ "Title"')"
    check "-t with a request" "$(printf '%s\n.TL\n\\&.so x\n.PP\nText' "$HEAD")" \
        "$(echo Text | "$MD2MS" -t '.so x')"
    check "-a" "$(printf '%s\n.TL\n.AU\nMe\n.PP\nText' "$HEAD")" \
        "$(echo Text | "$MD2MS" -a Me)"
    check "-t and -a" "$(printf "%s\n.TL\nTitle\n.AU\n\\&'so x\n.PP\nText" "$HEAD")" \
        "$(echo Text | "$MD2MS" -t Title -a "'so x")"
    check "-T" "$(printf '%s\n.TL\nHeading\n.PP\nText' "$HEAD")" \
        "$("$MD2MS" -T "$input")"
    check "-T and -a" "$(printf '%s\n.TL\nHeading\n.AU\nMe\n.PP\nText' "$HEAD")" \
        "$("$MD2MS" -T -a Me "$input")"
    check "-T and -t" "$(printf '%s\n.TL\nTitle\n.NH 1\nHeading\n.PP\nText' "$HEAD")" \
        "$("$MD2MS" -T -t Title "$input")"
    check "-T with two headings" "$(printf '%s\n.TL\nOne\n.NH 1\nTwo\n.NH 1\nThree' "$HEAD")" \
        "$(printf '# One\n# Two\n# Three\n' | "$MD2MS" -T)"
    check "-T with text before the heading" \
        "$(printf '%s\n.TL\nTitle\n.AU\nMe\n.PP\nBefore\n.NH 1\nSub\n.PP\nAfter' "$HEAD")" \
        "$(printf 'Before\n## Sub\n# Title\nAfter\n' | "$MD2MS" -T -a Me)"
    check "-T without a heading" "$(printf '%s\n.PP\nText' "$HEAD")" \
        "$(echo Text | "$MD2MS" -T)"
    check "-b" "$(printf '%s\n.RP no\n.TL\nTitle\n.PP\nText' "$HEAD")" \
        "$(echo Text | "$MD2MS" -b -t Title)"
    check "-n" "$(printf '%s\n.ND ""\n.PP\nText' "$HEAD")" \
        "$(echo Text | "$MD2MS" -n)"
    for text in '# Title' '* Item' '```' '> Quote' $'\303\251'; do
        check "byte order mark before $text" "$(printf '%s\nhi\n' "$text" | "$MD2MS")" \
            "$(printf '\357\273\277%s\nhi\n' "$text" | "$MD2MS")"
    done
    check "only a byte order mark" "$HEAD" "$(printf '\357\273\277' | "$MD2MS")"
    check "empty input" "$HEAD" "$("$MD2MS" < /dev/null)"
}

test_status() {
    for option in -h --help; do
        check_status "$option status" 0 "$MD2MS" "$option"
        check "$option prints usage on stdout" 1 "$(grep -c '^Usage: ' "$TMP_DIR/stdout")"
    done
    check_status "--version status" 0 "$MD2MS" --version
    check "--version output" 1 "$(grep -c '^md2ms .' "$TMP_DIR/stdout")"

    for option in -p -x --unknown -o; do
        check_status "$option status" 1 "$MD2MS" "$option"
        check "$option prints usage on stderr" 1 "$(grep -c '^Usage: ' "$TMP_DIR/stderr")"
    done
    check_status "two input files" 1 "$MD2MS" "$TMP_DIR/input.md" "$TMP_DIR/input.md"
    check_status "missing input file" 1 "$MD2MS" "$TMP_DIR/missing.md"

    echo "Keep" > "$TMP_DIR/keep.ms"
    check_status "-o with a missing input file" 1 "$MD2MS" -o "$TMP_DIR/keep.ms" "$TMP_DIR/missing.md"
    check "-o with a missing input file keeps the output" "Keep" "$(cat "$TMP_DIR/keep.ms")"
    check_status "-o with bad usage" 1 "$MD2MS" -o "$TMP_DIR/keep.ms" -x
    check "-o with bad usage keeps the output" "Keep" "$(cat "$TMP_DIR/keep.ms")"

    cp "$TMP_DIR/input.md" "$TMP_DIR/same.md"
    ln -s same.md "$TMP_DIR/link.md"
    for output in same.md link.md; do
        check_status "-o $output with the same input" 1 "$MD2MS" -o "$TMP_DIR/$output" "$TMP_DIR/same.md"
        check_file "-o $output keeps the input" "$TMP_DIR/input.md" "$TMP_DIR/same.md"
    done
    "$MD2MS" -o "$TMP_DIR/same.md" < "$TMP_DIR/same.md" 2> /dev/null
    check "-o with the same file on stdin" 1 "$?"
    check_file "-o keeps the file on stdin" "$TMP_DIR/input.md" "$TMP_DIR/same.md"
    check_status "-o with an existing file" 0 "$MD2MS" -o "$TMP_DIR/keep.ms" "$TMP_DIR/input.md"
    check_status "-o with the same device" 0 "$MD2MS" -o /dev/null /dev/null

    check_status "unreadable input" 1 "$MD2MS" "$TMP_DIR"
    if [ -c /dev/full ]; then
        check_status "full output device" 1 "$MD2MS" -o /dev/full "$TMP_DIR/input.md"
    fi
}

test_long_codeblock() {
    {
        echo '```'
        seq 1 20000
        echo '```'
    } | "$MD2MS" > "$TMP_DIR/long.ms"
    seq 1 20000 > "$TMP_DIR/expected"
    grep '^[0-9]' "$TMP_DIR/long.ms" > "$TMP_DIR/actual"
    check_file "code block over 64 KiB" "$TMP_DIR/expected" "$TMP_DIR/actual"
}

has_device() {
    [ -z "$(echo .PP | groff -ms -T"$1" 2>&1 > /dev/null || echo failed)" ]
}

# groff must not print any warnings
check_warnings() {
    groff -ms -T"$2" "$3" 2> "$TMP_DIR/stderr" > /dev/null
    check "groff -T$2 on $1" "" "$(cat "$TMP_DIR/stderr")"
}

test_groff() {
    if ! command -v groff > /dev/null; then
        echo "Skipping groff tests: groff not found"
        return
    fi

    "$MD2MS" -bnT -a Me "$TEST_DIR/links.md" > "$TMP_DIR/title.ms"
    printf 'See [a](http://example.com/a)\n\n## Sub\n\n# Title [b](http://example.com/b)\n\n[c](http://example.com/c)\n' |
        "$MD2MS" -bnT -a Me > "$TMP_DIR/late.ms"
    for device in pdf ps utf8; do
        if ! has_device "$device"; then
            echo "Skipping groff -T$device tests: groff can't use -ms with this device"
            continue
        fi
        for f in "$TEST_DIR"/*.md "$PWD"/test/input/*.md; do
            "$MD2MS" "$f" > "$TMP_DIR/out.ms"
            check_warnings "$f" "$device" "$TMP_DIR/out.ms"
        done
        check_warnings "title page" "$device" "$TMP_DIR/title.ms"
        check_warnings "title after text" "$device" "$TMP_DIR/late.ms"
    done

    "$MD2MS" "$TEST_DIR/links.md" > "$TMP_DIR/links.ms"
    if has_device pdf; then
        check "links with groff -Tpdf" 1 \
            "$(groff -Z -ms -Tpdf "$TMP_DIR/links.ms" | grep -c 'URI.*http://example.com/heading')"
    fi

    if has_device utf8; then
        check "links with groff -Tutf8" 1 \
            "$(groff -ms -Tutf8 "$TMP_DIR/links.ms" | grep -c 'Item (http://example.com/7)')"

        # Requests in the input must be printed, not executed
        echo "INCLUDED" > "$TMP_DIR/secret.txt"
        "$MD2MS" -t '.so secret.txt' -a "'so secret.txt" "$TEST_DIR/escaping.md" > "$TMP_DIR/escaping.ms"
        (cd "$TMP_DIR" && groff -ms -Tutf8 escaping.ms > escaping.txt)
        check "included files" 0 "$(grep -c INCLUDED "$TMP_DIR/escaping.txt")"
        check "backslashes" 1 "$(grep -c '^ *C:\\new\\temp$' "$TMP_DIR/escaping.txt")"
    fi
}

test_documents
test_options
test_status
test_long_codeblock
test_groff

echo "$PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]

#!/bin/bash
# Tests for the md2roff wrapper. Stub converters are put on PATH, so the real
# ones are only needed for the last checks, which are skipped without them.

MD2ROFF="${MD2ROFF:-$PWD/md2roff}"
MD2MS="${MD2MS:-$PWD/md2ms}"
MD2MAN="${MD2MAN:-$PWD/md2man}"
PASSED=0
FAILED=0

[ ! -x "$MD2ROFF" ] && echo "$MD2ROFF is not an executable." && exit 1

TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/stubs" "$TMP/shells" "$TMP/empty" "$TMP/noexec"

# Stubs that print their name and arguments and exit with a known status
for name in md2ms md2man; do
    cat > "$TMP/stubs/$name" << EOF
#!/bin/bash
echo "$name \$#"
[ \$# -gt 0 ] && printf '<%s>\n' "\$@"
[ "\$1" = "cat" ] && /bin/cat
[ "\$1" = "fail" ] && exit 7
exit 0
EOF
    chmod 755 "$TMP/stubs/$name"
    : > "$TMP/noexec/$name"
    # A script can not see its own argv[0], but bash -c shows it as $0
    ln -s "$BASH" "$TMP/shells/$name"
done

# run <PATH> <command> [args]: sets STATUS and writes $TMP/out and $TMP/err
run() {
    local path="$1"
    shift
    PATH="$path" "$@" > "$TMP/out" 2> "$TMP/err" < "$TMP/in"
    STATUS=$?
}

# check <name> <expected status> <expected stdout> <expected stderr>
check() {
    local out err
    out=$(cat "$TMP/out")
    err=$(cat "$TMP/err")
    if [ "$STATUS" = "$2" ] && [ "$out" = "$3" ] && [ "$err" = "$4" ]; then
        echo "Test passed for $1"
        PASSED=$((PASSED + 1))
    else
        echo "Test failed for $1"
        echo "expected status $2, stdout '$3', stderr '$4'"
        echo "got status $STATUS, stdout '$out', stderr '$err'"
        FAILED=$((FAILED + 1))
    fi
}

USAGE="Usage: $MD2ROFF -ms|-man [args]
       $MD2ROFF -h|--help|--version"

echo "from stdin" > "$TMP/in"

run "$TMP/stubs" "$MD2ROFF"
check "no arguments" 1 "" "$USAGE"

for format in foo ms -m -mst --man ""; do
    run "$TMP/stubs" "$MD2ROFF" "$format" input.md
    check "unknown format '$format'" 1 "" "$USAGE"
done

for option in -h --help; do
    run "$TMP/empty" "$MD2ROFF" "$option"
    check "$option" 0 "$USAGE" ""
done

run "$TMP/empty" "$MD2ROFF" --version
if grep -Eq '^md2roff [^ ]+$' "$TMP/out"; then
    check "--version" 0 "$(cat "$TMP/out")" ""
else
    check "--version" 0 "md2roff <version>" ""
fi

for name in ms man; do
    run "$TMP/stubs" "$MD2ROFF" "-$name"
    check "-$name without arguments" 0 "md2$name 0" ""

    run "$TMP/stubs" "$MD2ROFF" "-$name" -t "a  title" "" '*' input.md
    check "-$name arguments" 0 "md2$name 5
<-t>
<a  title>
<>
<*>
<input.md>" ""

    for option in -h --help --version; do
        run "$TMP/stubs" "$MD2ROFF" "-$name" "$option"
        check "-$name $option" 0 "md2$name 1
<$option>" ""
    done

    run "$TMP/stubs" "$MD2ROFF" "-$name" cat
    check "-$name standard input" 0 "md2$name 1
<cat>
from stdin" ""

    run "$TMP/stubs" "$MD2ROFF" "-$name" fail
    check "-$name exit status" 7 "md2$name 1
<fail>" ""

    run "$TMP/shells" "$MD2ROFF" "-$name" -c 'echo "$0"'
    check "-$name argv[0]" 0 "md2roff -$name" ""

    run "$TMP/empty" "$MD2ROFF" "-$name" input.md
    check "-$name missing converter" 1 "" \
        "Error: Can't execute md2$name: No such file or directory"

    run "$TMP/noexec" "$MD2ROFF" "-$name" input.md
    check "-$name converter without permission" 1 "" \
        "Error: Can't execute md2$name: Permission denied"
done

# The shared code in util.c is only reachable through the real converters
for program in "$MD2MS" "$MD2MAN"; do
    name=$(basename "$program")
    if [ ! -x "$program" ]; then
        echo "Skipping $name checks: $program is not an executable."
        continue
    fi

    printf 'x ** ** y\nx *\t* y\n' > "$TMP/in"
    run "$PATH" "$program"
    if grep -q '(null)' "$TMP/out"; then
        check "$name empty spans" 0 "output without (null)" ""
    else
        check "$name empty spans" 0 "$(cat "$TMP/out")" ""
    fi

    run "$PATH" "$program" "$TMP/missing.md"
    check "$name missing input file" 1 "" \
        "Error: Can't open file at path $TMP/missing.md: No such file or directory"
done

echo "$PASSED passed, $FAILED failed"
[ $FAILED -eq 0 ]

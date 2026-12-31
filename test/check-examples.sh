#!/bin/sh
# Check that the files in examples/ match what "make gen-examples" produces.
# Needs groff and ghostscript.

cd "$(dirname "$0")/.." || exit 1

tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

make gen-examples EXAMPLES_DIR="$tmp" || exit 1

# A PDF holds timestamps and the groff version, so only compare its text.
# Spacing, hyphens and page numbers are ignored, as they depend on where
# groff breaks lines and pages. Ligatures are spelled out, as only some
# versions keep them as single characters.
pdf_text() {
	gs -q -dNOPAUSE -dBATCH -sDEVICE=txtwrite -o "$2.raw" "$1" || exit 1
	sed -e '/^ *-[0-9 ]*- *$/d' \
		-e 's/ﬀ/ff/g' -e 's/ﬁ/fi/g' -e 's/ﬂ/fl/g' \
		-e 's/ﬃ/ffi/g' -e 's/ﬄ/ffl/g' "$2.raw" |
		tr -d ' \t\r\n\f-' > "$2"
}

status=0

if ! diff -u examples/README.1 "$tmp/README.1"; then
	echo "examples/README.1 is out of date" >&2
	status=1
fi

pdf_text examples/README.pdf "$tmp/committed.txt"
pdf_text "$tmp/README.pdf" "$tmp/generated.txt"
if ! cmp -s "$tmp/committed.txt" "$tmp/generated.txt"; then
	diff -u "$tmp/committed.txt.raw" "$tmp/generated.txt.raw"
	echo "examples/README.pdf is out of date" >&2
	status=1
fi

if [ "$status" -ne 0 ]; then
	echo 'Run "make gen-examples" and commit the results.' >&2
fi
exit "$status"

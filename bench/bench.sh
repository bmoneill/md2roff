#!/bin/sh
# Compare the speed and binary size of md2man, pandoc and lowdown.
# Run "make bench", or "bench/bench.sh" after "make".
# The results are printed as Markdown.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
MD2MAN=${MD2MAN:-$root/md2man}
PANDOC=${PANDOC:-pandoc}
LOWDOWN=${LOWDOWN:-lowdown}
COPIES=${COPIES:-200}

for tool in "$MD2MAN" "$PANDOC" "$LOWDOWN" hyperfine; do
	if ! command -v "$tool" >/dev/null; then
		echo "bench.sh: $tool: not found" >&2
		exit 1
	fi
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

# The inputs are the README, and many copies of it
sed '/\.svg/d' "$root/README.md" >"$tmp/small.md"
i=0
while [ "$i" -lt "$COPIES" ]; do
	cat "$tmp/small.md"
	echo
	i=$((i + 1))
done >"$tmp/large.md"

# Print the size of a file in bytes, following symlinks
bytes() {
	wc -c <"$1" | tr -d ' '
}

# Print the shared libraries of a program, except those that are part of the
# operating system
libraries() {
	if [ "$(uname)" = Darwin ]; then
		otool -L "$1" | awk 'NR > 1 && $1 !~ /^\/(usr\/lib|System)\// { print $1 }'
	else
		ldd "$1" 2>/dev/null | awk '$2 == "=>" && $3 ~ /^\// &&
			$1 !~ /^lib(c|m|dl|rt|pthread)\.so/ { print $3 }'
	fi
}

# Print a table row with the size of a program and of its libraries
size_row() {
	path=$(command -v "$2")
	libs=0
	for lib in $(libraries "$path"); do
		libs=$((libs + $(bytes "$lib")))
	done
	awk -v name="$1" -v bin="$(bytes "$path")" -v libs="$libs" 'BEGIN {
		printf "| %s | %.0f | %.0f |\n", name, bin / 1024, libs / 1024
	}'
}

echo "### Versions"
echo
echo "- md2man: $("$MD2MAN" --version 2>&1 | head -n 1)"
echo "- pandoc: $("$PANDOC" --version | head -n 1)"
echo "- lowdown: $(lowdown_version=$("$LOWDOWN" --version 2>&1) || true
	echo "${lowdown_version:-unknown}" | head -n 1)"
echo "- system: $(uname -sm)"

echo
echo "### Binary size"
echo
echo "| Program | Executable (KiB) | Other libraries (KiB) |"
echo "| :--- | ---: | ---: |"
size_row md2man "$MD2MAN"
size_row pandoc "$PANDOC"
size_row lowdown "$LOWDOWN"

for input in small large; do
	file=$tmp/$input.md
	echo
	echo "### Speed, $input input ($(($(bytes "$file") / 1024)) KiB)"
	echo
	# -N runs the programs without a shell, so only they are timed
	hyperfine -N --warmup 5 --min-runs 50 --style none \
		--export-markdown "$tmp/$input.table" \
		-n md2man "'$MD2MAN' '$file'" \
		-n pandoc "'$PANDOC' -f markdown -t man '$file'" \
		-n lowdown "'$LOWDOWN' -t man '$file'" >&2
	cat "$tmp/$input.table"
done

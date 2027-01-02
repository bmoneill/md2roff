#include "util.h"

#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

MD2RoffArgs args = {
    .input = NULL,
    .output = NULL,
    .title = NULL,
    .author = NULL,
    .flags = 0
};

FILE *open_file(const char *path, const char *flags) {
	FILE *f;
	if (!path) {
		fprintf(stderr, "Error: No file path given\n");
		exit(EXIT_FAILURE);
	}
	f = fopen(path, flags);
	if (!f) {
		fprintf(stderr, "Error: Can't open file at path %s: %s\n", path, strerror(errno));
		exit(EXIT_FAILURE);
	}
	return f;
}

// Opening the file that is being read would empty it
FILE *open_output(const char *path, FILE *input) {
	struct stat in, out;
	if (fstat(fileno(input), &in) == 0 && stat(path, &out) == 0 && S_ISREG(in.st_mode)
		&& in.st_dev == out.st_dev && in.st_ino == out.st_ino) {
		fprintf(stderr, "Error: Input and output are the same file: %s\n", path);
		exit(EXIT_FAILURE);
	}
	return open_file(path, "w");
}

// Prints the non-ASCII character at the start of the string as a groff escape
// and returns its length
int print_unicode(const char *text) {
	const unsigned char *s = (const unsigned char *)text;
	int length = s[0] >= 0xF0 ? 4 : s[0] >= 0xE0 ? 3 : 2;
	unsigned int code = s[0] & (0xFF >> (length + 1));
	bool valid = s[0] >= 0xC2 && s[0] <= 0xF4;
	for (int i = 1; valid && i < length; i++) {
		valid = (s[i] & 0xC0) == 0x80;
		code = code << 6 | (s[i] & 0x3F);
	}
	if (!valid) {
		// Not UTF-8, assume Latin-1
		length = 1;
		code = s[0];
	}
	PRINT_OUTPUT("\\[u%04X]", code);
	return length;
}

char *strip_surround(char *str, int len) {
	int end = (int) strlen(str) - len;
	if (end < len)
		return str;
	str[end] = '\0';
	return strip_whitespace(&str[len]);
}

char *strip_whitespace(char *str) {
	while (*str == ' ' || *str == '\t')
		str++;
	return str;
}

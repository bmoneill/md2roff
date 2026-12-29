#include "util.h"

#include <errno.h>
#include <stdlib.h>
#include <string.h>

MD2RoffArgs args = {
    .input = NULL,
    .output = NULL,
    .title = NULL,
    .author = NULL,
    .flags = 0
};

CodeBlock codeblock = {
    .buffer = {0},
    .length = 0,
    .active = false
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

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

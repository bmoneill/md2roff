#ifndef UTIL_H
#define UTIL_H

#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

#define PRINT_OUTPUT(...) fprintf(args.output, __VA_ARGS__)
typedef struct {
	FILE *input;
	FILE *output;
	char *title;
	char *author;
	uint8_t flags;
} MD2RoffArgs;

FILE *open_file(const char *, const char *);
FILE *open_output(const char *, FILE *);
int print_unicode(const char *);
char *strip_surround(char *, int);
char *strip_whitespace(char *);

extern MD2RoffArgs args;

#endif

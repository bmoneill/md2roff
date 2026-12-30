/**
 * @file md2roff.c
 * @brief wrapper for md2man and md2ms
 * @author Ben O'Neill <ben@oneill.sh>
 *
 * @copyright Copyright (c) 2022-2025 Ben O'Neill <ben@oneill.sh>.
 * This work is released under the terms of the MIT License. See
 * LICENSE.
 */
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#ifndef VERSION
#define VERSION "unknown"
#endif

#define MD2MS "md2roff -ms"
#define MD2MAN "md2roff -man"

static void usage(FILE *f, char *argv0) {
	fprintf(f, "Usage: %s -ms|-man [args]\n", argv0);
	fprintf(f, "       %s -h|--help|--version\n", argv0);
}

int main(int argc, char *argv[]) {
	char *program;

	if (argc < 2) {
		usage(stderr, argv[0]);
		return 1;
	}

	if (!strcmp(argv[1], "-h") || !strcmp(argv[1], "--help")) {
		usage(stdout, argv[0]);
		return 0;
	} else if (!strcmp(argv[1], "--version")) {
		printf("md2roff %s\n", VERSION);
		return 0;
	} else if (!strcmp(argv[1], "-ms")) {
		program = "md2ms";
		argv[1] = MD2MS;
	} else if (!strcmp(argv[1], "-man")) {
		program = "md2man";
		argv[1] = MD2MAN;
	} else {
		usage(stderr, argv[0]);
		return 1;
	}

	// argv[1] becomes argv[0] of the converter, which prints it in its usage
	execvp(program, &argv[1]);
	fprintf(stderr, "Error: Can't execute %s: %s\n", program, strerror(errno));
	return 1;
}

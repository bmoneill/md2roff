/*
 * The main function of md2man and md2ms.
 */
#include <stdio.h>
#include <stdlib.h>

#include "output.h"
#include "util.h"

int main(int argc, char *argv[]) {
	int status = EXIT_SUCCESS;

	args.input = stdin;
	args.output = stdout;
	args.flags = 0;

	if (!parse_args(argc, argv)) {
		return EXIT_FAILURE;
	}

	print_begin();
	parse_markdown(args.input);
	print_end();

	if (ferror(args.input)) {
		fprintf(stderr, "Error: Can't read the input\n");
		status = EXIT_FAILURE;
	}
	if (args.input != stdin) {
		fclose(args.input);
	}
	int output_failed = ferror(args.output);
	if (fclose(args.output) != 0 || output_failed) {
		fprintf(stderr, "Error: Can't write the output\n");
		status = EXIT_FAILURE;
	}
	return status;
}

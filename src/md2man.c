/*
 * The output of md2man, a manpage using the man macros.
 */
#include <ctype.h>
#include <getopt.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

#include "output.h"
#include "util.h"

#ifndef VERSION
#define VERSION "unknown"
#endif

#define BLOCK_INDENT 4

static void end_line(void);
static void ensure_head(void);
static int print_char(const char *);
static void print_head(void);
static void print_request(const char *, ...);
static void set_font(int);
static void usage(FILE *, char *);

static bool head_printed = false; // .TH has been written
static bool line_start = true;    // The output is at the start of a line
static bool fresh = false;        // The last request already starts a paragraph
static bool in_argument = false;  // Text is part of a quoted macro argument
static bool in_title = false;
static bool in_code = false;
static bool in_url = false;
static int font = 0;
static int base_font = 0;         // Headings are bold
static int quote_depth = 0;
static int list_depth = 0;
static int list_widths[MAX_LIST_DEPTH]; // Indentation of the text of each list

bool parse_args(int argc, char **argv) {
	static const struct option options[] = {
		{"help",    no_argument, NULL, 'h'},
		{"version", no_argument, NULL, 'V'},
		{NULL,      0,           NULL, 0}
	};
	char *output = NULL;
	int opt;
	while ((opt = getopt_long(argc, argv, "ho:t:", options, NULL)) != -1) {
		switch (opt) {
			case 'h': usage(stdout, argv[0]);         exit(EXIT_SUCCESS);
			case 'V': printf("md2man %s\n", VERSION); exit(EXIT_SUCCESS);
			case 'o': output = optarg;                break;
			case 't': args.title = optarg;            break;
			default: usage(stderr, argv[0]);          return false;
		}
	}

	if (argc - optind > 1) {
		usage(stderr, argv[0]);
		return false;
	}
	if (optind < argc) {
		args.input = open_file(argv[optind], "r");
	}
	if (output) {
		args.output = open_output(output, args.input);
	}
	return true;
}

void print_begin(void) {
	if (args.title) {
		print_head();
	}
}

void print_break(void) {
	print_request(".br");
}

void print_code_begin(void) {
	int width = BLOCK_INDENT;

	ensure_head();
	if (list_depth > 0) {
		width += list_widths[list_depth - 1];
	}
	print_request(".RS %d", width);
	if (!fresh) {
		print_request(".PP");
	}
	print_request(".nf");
	print_request(".if t .ft CR"); // Terminals may not have this font
	fresh = false;
}

void print_code_end(void) {
	print_request(".ft R");
	print_request(".fi");
	print_request(".RE");
}

void print_code_line(const char *line) {
	in_code = true;
	print_text(line);
	in_code = false;
	PRINT_OUTPUT("\n");
	line_start = true;
}

void print_code_span(const char *code) {
	int outer = font;

	set_font(font | STYLE_BOLD);
	in_code = true;
	while (*code) {
		// A line that starts with a space would break the paragraph
		if (line_start && (*code == ' ' || *code == '\t')) {
			code++;
		} else {
			code += print_char(code);
		}
	}
	in_code = false;
	set_font(outer);
}

void print_end(void) {
	ensure_head();
}

void print_heading(int level, const char *text) {
	bool is_title = level == 1 && !head_printed;
	head_printed |= is_title;
	ensure_head();

	if (quote_depth > 0) {
		// .SH would reset the indentation of the quote
		print_paragraph();
		base_font = STYLE_BOLD;
		set_font(base_font);
		parse_inline(text);
		base_font = 0;
		set_font(base_font);
		return;
	}

	end_line();
	PRINT_OUTPUT("%s \"", is_title ? ".TH" : level <= 2 ? ".SH" : ".SS");
	line_start = false;
	in_argument = true;
	in_title = is_title;
	font = base_font = STYLE_BOLD; // Set by the macro
	parse_inline(text);
	font = base_font = 0;
	PRINT_OUTPUT("%s\n", is_title ? "\" 1" : "\"");
	line_start = fresh = true;
	in_argument = in_title = false;
}

void print_link(const char *url, const char *text, bool spaced) {
	(void)spaced; // Only needed for links that can be clicked

	parse_inline(text);
	// Links within the document have nowhere to go on a manpage
	if (*url != '\0' && *url != '#' && strcmp(text, url) != 0) {
		if (*text != '\0') {
			print_space();
		}
		print_text("<");
		print_url(url);
		print_text(">");
	}
}

void print_list_begin(void) {
	if (list_depth > 0) {
		print_request(".RS %d", list_widths[list_depth - 1]);
	}
	list_depth++;
}

void print_list_end(void) {
	list_depth--;
	if (list_depth > 0) {
		print_request(".RE");
	}
	fresh = false;
}

void print_list_item(const char *marker) {
	int width = 2;

	ensure_head();
	if (isdigit((unsigned char)*marker)) {
		int length = strlen(marker);
		width = length < 3 ? 4 : length + 2;
	} else {
		marker = "\\(bu";
	}
	list_widths[list_depth - 1] = width;
	print_request(".IP %s %d", marker, width);
	fresh = true;
}

void print_newline(void) {
	end_line();
}

void print_paragraph(void) {
	ensure_head();
	if (!fresh && list_depth > 0) {
		print_request(".IP \"\" %d", list_widths[list_depth - 1]);
	} else if (!fresh) {
		print_request(".PP");
	}
	fresh = false;
}

void print_quote_begin(void) {
	ensure_head();
	print_request(".RS %d", BLOCK_INDENT);
	quote_depth++;
	fresh = false;
}

void print_quote_end(void) {
	print_request(".RE");
	quote_depth--;
	fresh = false;
}

void print_rule(void) {
	print_paragraph();
	print_request(".ce");
	PRINT_OUTPUT("* * *\n");
}

void print_space(void) {
	if (!line_start) {
		PRINT_OUTPUT(" ");
	}
}

void print_style(int style) {
	set_font(base_font | style);
}

// Prints text with everything that is special to roff escaped
void print_text(const char *text) {
	while (*text) {
		text += print_char(text);
	}
}

void print_url(const char *url) {
	in_url = true;
	print_text(url);
	in_url = false;
}

static void end_line(void) {
	if (!line_start) {
		PRINT_OUTPUT("\n");
		line_start = true;
	}
}

static void ensure_head(void) {
	if (!head_printed) {
		print_head();
	}
}

// Prints the character at the start of the string and returns its length
static int print_char(const char *c) {
	bool start = line_start;
	line_start = false;
	if (in_title && strchr("\"'-^`~/", *c)) {
		// groff may cut a long title in the middle of an escape
		PRINT_OUTPUT(*c == '"' ? "\"\"" : "%c", *c);
		return 1;
	}
	switch (*c) {
		case '\\': PRINT_OUTPUT("\\e");                        break;
		case '-':  PRINT_OUTPUT("\\-");                        break;
		case '^':  PRINT_OUTPUT("\\(ha");                      break;
		case '`':  PRINT_OUTPUT("\\(ga");                      break;
		case '~':  PRINT_OUTPUT("\\(ti");                      break;
		case '"':  PRINT_OUTPUT(in_argument ? "\\(dq" : "\""); break;
		case '.':  PRINT_OUTPUT(start ? "\\&." : ".");         break;
		case '/':
			// Allow a line break without a hyphen in long URLs
			PRINT_OUTPUT(in_url && c[1] && c[1] != '/' ? "/\\:" : "/");
			break;
		case '\'':
			if (in_code) {
				PRINT_OUTPUT("\\(aq");
			} else {
				PRINT_OUTPUT(start ? "\\&'" : "'");
			}
			break;
		case '\n':
			line_start = true;
			if (!start) {
				PRINT_OUTPUT("\n");
			}
			break;
		default:
			if ((unsigned char)*c >= 0x80) {
				return print_unicode(c);
			}
			PRINT_OUTPUT("%c", *c);
			break;
	}
	return 1;
}

static void print_head(void) {
	print_request(".TH %s", args.title ? args.title : "UNTITLED 1");
	head_printed = fresh = true;
}

static void print_request(const char *format, ...) {
	va_list ap;
	end_line();
	va_start(ap, format);
	vfprintf(args.output, format, ap);
	va_end(ap);
	PRINT_OUTPUT("\n");
	line_start = true;
}

static void set_font(int new_font) {
	static const char *fonts[] = {"\\fR", "\\fB", "\\fI", "\\f(BI"};
	if (new_font == font) {
		return;
	}
	font = new_font;
	if (!in_title) {
		PRINT_OUTPUT("%s", fonts[font]);
		line_start = false;
	}
}

static void usage(FILE *file, char *argv0) {
	fprintf(file, "Usage: %s [-h] [--version] [-t title] [-o outputfile] [inputfile]\n", argv0);
}

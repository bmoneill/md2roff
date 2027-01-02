/*
 * The output of md2ms, a document using the ms macros.
 */
#include <ctype.h>
#include <getopt.h>
#include <stdlib.h>
#include <string.h>

#include "output.h"
#include "util.h"

#ifndef VERSION
#define VERSION "unknown"
#endif

#define FLAG_FIRST_HEADER_TITLE 0x1
#define FLAG_BREAK_FRONT_PAGE 0x2
#define FLAG_NO_DATE_DISPLAY 0x4

static void end_line(void);
static void hold_output(void);
static void print_author(void);
static void print_head(void);
static void print_href(const char *);
static void release_output(void);
static void set_font(int);
static void usage(FILE *, char *);
static void write_text(const char *, bool);

static bool first_header_parsed = false;
static bool at_line_start = true;  // Nothing is printed on the current output line yet
static bool in_argument = false;   // Printing a quoted macro argument
static bool after_item = false;    // The list item already starts a paragraph
static int font = 0;
static int base_font = 0;          // Headings are bold
static int list_depth = 0;
static int quote_depth = 0;
static int heading_levels[6];
static int heading_depth = 0;
static bool link_macro_defined = false;
static FILE *held_output = NULL;   // The output while text is held back until the title

bool parse_args(int argc, char **argv) {
	static const struct option long_options[] = {
		{"help", no_argument, NULL, 'h'},
		{"version", no_argument, NULL, 'v'},
		{NULL, 0, NULL, 0}
	};
	char *output = NULL;
	int opt;
	while ((opt = getopt_long(argc, argv, "a:bhno:t:T", long_options, NULL)) != -1) {
		switch (opt) {
			case 'b': args.flags |= FLAG_BREAK_FRONT_PAGE;   break;
			case 'n': args.flags |= FLAG_NO_DATE_DISPLAY;    break;
			case 'T': args.flags |= FLAG_FIRST_HEADER_TITLE; break;
			case 'o': output = optarg;                       break;
			case 't': args.title = optarg;                   break;
			case 'a': args.author = optarg;                  break;
			case 'h': usage(stdout, argv[0]);                exit(EXIT_SUCCESS);
			case 'v': printf("md2ms %s\n", VERSION);         exit(EXIT_SUCCESS);
			default: usage(stderr, argv[0]);                 return false;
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
	print_head();
	if (args.flags & FLAG_FIRST_HEADER_TITLE && !args.title) {
		hold_output();
	}
}

void print_break(void) {
	if (!in_argument) {
		end_line();
		PRINT_OUTPUT(".br\n");
	}
}

void print_code_begin(void) {
	end_line();
	PRINT_OUTPUT(".IP\n.DS L\n.ft CR\n");
	after_item = false;
}

void print_code_end(void) {
	PRINT_OUTPUT(".ft\n.DE\n");
}

void print_code_line(const char *line) {
	write_text(line, true);
	PRINT_OUTPUT("\n");
	at_line_start = true;
}

void print_code_span(const char *code) {
	PRINT_OUTPUT("\\f(CR");
	at_line_start = false;
	write_text(code, true);
	set_font(font);
}

void print_end(void) {
	end_line();
	if (held_output) {
		release_output();
	}
	if (args.author && !args.title && args.flags & FLAG_FIRST_HEADER_TITLE && !first_header_parsed) {
		fprintf(stderr, "Warning: No heading found for the title, the author is not printed\n");
	}
}

void print_heading(int level, const char *text) {
	end_line();
	after_item = false;

	bool is_title = level == 1 && args.flags & FLAG_FIRST_HEADER_TITLE && !args.title && !first_header_parsed;
	FILE *held_text = args.output;
	bool held_macro = link_macro_defined;
	if (is_title) {
		// The title can't use a macro from the text that is printed after it
		args.output = held_output;
		link_macro_defined = false;
		PRINT_OUTPUT(".TL\n");
		first_header_parsed = true;
	} else {
		// NH can't skip levels, so number by nesting instead of by the level itself
		while (heading_depth > 0 && heading_levels[heading_depth - 1] >= level) {
			heading_depth--;
		}
		heading_levels[heading_depth++] = level;
		PRINT_OUTPUT(".NH %d\n", heading_depth);
	}
	font = base_font = STYLE_BOLD; // Set by the macro
	parse_inline(text);
	font = base_font = 0;
	end_line();
	if (is_title) {
		print_author();
		args.output = held_text;
		link_macro_defined |= held_macro;
		release_output();
	}
}

void print_link(const char *url, const char *text, bool spaced) {
	if (*text == '\0') {
		write_text(url, false);
		return;
	}
	// Links can't be nested, and links to headings have no target in the output
	if (in_argument || *url == '\0' || *url == '#') {
		parse_inline(text);
		return;
	}

	if (!at_line_start) {
		PRINT_OUTPUT("\\c\n");
	}
	if (!link_macro_defined) {
		// Only the pdf device has pdfhref, print the URL on the others
		PRINT_OUTPUT(".de MDLINK\n"
			".ie d pdfhref .pdfhref W -D \"\\\\$1\" -A \"\\\\$3\" -- \"\\\\$2\"\n"
			".el \\{\\\n"
			".ie '\\\\$1'\\\\$2' \\&\\\\$2\\\\$3\n"
			".el \\&\\\\$2 (\\\\$1)\\\\$3\n"
			".\\}\n"
			"..\n");
		link_macro_defined = true;
	}
	PRINT_OUTPUT(".MDLINK \"");
	print_href(url);
	PRINT_OUTPUT("\" \"");
	in_argument = true;
	at_line_start = true;
	parse_inline(text);
	in_argument = false;
	// Without whitespace after the link, the text after it continues the line
	PRINT_OUTPUT("\" \"%s\"\n", spaced ? "" : "\\c");
	at_line_start = true;
}

void print_list_begin(void) {
	if (list_depth > 0) {
		end_line();
		PRINT_OUTPUT(".RS\n");
	}
	list_depth++;
}

void print_list_end(void) {
	list_depth--;
	if (list_depth > 0) {
		end_line();
		PRINT_OUTPUT(".RE\n");
	}
	after_item = false;
}

void print_list_item(const char *marker) {
	if (*marker == '*' || *marker == '+') {
		marker = "\\(bu";
	}
	end_line();
	PRINT_OUTPUT(".IP %s\n", marker);
	after_item = true;
}

void print_newline(void) {
	if (in_argument) {
		write_text(" ", false);
	} else {
		end_line();
	}
}

void print_paragraph(void) {
	if (!after_item) {
		end_line();
		PRINT_OUTPUT(list_depth > 0 ? ".IP\n" : ".PP\n");
	}
	after_item = false;
}

void print_quote_begin(void) {
	end_line();
	if (quote_depth++ == 0) {
		// QS is undefined until another paragraph macro is called
		PRINT_OUTPUT(".RT\n");
	}
	PRINT_OUTPUT(".QS\n");
	after_item = false;
}

void print_quote_end(void) {
	end_line();
	PRINT_OUTPUT(".QE\n");
	quote_depth--;
	after_item = false;
}

void print_rule(void) {
	end_line();
	PRINT_OUTPUT(".LP\n\\l'\\n(.lu-\\n(.iu'\n");
	after_item = false;
}

void print_space(void) {
	write_text(" ", false);
}

void print_style(int style) {
	set_font(base_font | style);
}

void print_text(const char *text) {
	write_text(text, false);
}

void print_url(const char *url) {
	write_text(url, false);
}

static void end_line(void) {
	if (!at_line_start) {
		PRINT_OUTPUT("\n");
		at_line_start = true;
	}
}

// Hold back all output, so that a title can be printed before it
static void hold_output(void) {
	held_output = args.output;
	args.output = tmpfile();
	if (!args.output) {
		fprintf(stderr, "Error: Can't create a temporary file\n");
		exit(EXIT_FAILURE);
	}
}

static void print_author(void) {
	if (args.author) {
		PRINT_OUTPUT(".AU\n");
		write_text(args.author, false);
		end_line();
	}
}

static void print_head(void) {
	PRINT_OUTPUT(".if !F CR .ftr CR R\n");
	if (args.flags & FLAG_BREAK_FRONT_PAGE) {
		PRINT_OUTPUT(".RP no\n");
	}
	if (args.flags & FLAG_NO_DATE_DISPLAY) {
		PRINT_OUTPUT(".ND \"\"\n");
	}
	if (args.title) {
		PRINT_OUTPUT(".TL\n");
		write_text(args.title, false);
		end_line();
		print_author();
	} else if (args.author && !(args.flags & FLAG_FIRST_HEADER_TITLE)) {
		// AU is only allowed after TL
		PRINT_OUTPUT(".TL\n");
		print_author();
	}
}

// Prints a URL as an argument of the link macro
static void print_href(const char *url) {
	for (; *url; url++) {
		unsigned char c = *url;
		if (isalnum(c) || strchr("!#$%&*+,-./:;=?@[]_", c)) {
			PRINT_OUTPUT("%c", c);
		} else {
			PRINT_OUTPUT("%%%02X", c);
		}
	}
}

// Print the text that was held back and stop holding back output
static void release_output(void) {
	FILE *text = args.output;
	int c;
	rewind(text);
	while ((c = getc(text)) != EOF) {
		putc(c, held_output);
	}
	if (ferror(text)) {
		fprintf(stderr, "Error: Can't read or write a temporary file\n");
		exit(EXIT_FAILURE);
	}
	fclose(text);
	args.output = held_output;
	held_output = NULL;
}

static void set_font(int new_font) {
	font = new_font;
	switch (font) {
		case STYLE_BOLD | STYLE_ITALIC: PRINT_OUTPUT("\\f(BI"); break;
		case STYLE_BOLD:                PRINT_OUTPUT("\\fB");   break;
		case STYLE_ITALIC:              PRINT_OUTPUT("\\fI");   break;
		default:                        PRINT_OUTPUT("\\fR");   break;
	}
	at_line_start = false;
}

static void usage(FILE *stream, char *argv0) {
	fprintf(stream, "Usage: %s [-bhnT] [-t title] [-a author] [-o outputfile] [inputfile]\n", argv0);
}

// Print text so that it can't be interpreted by roff
static void write_text(const char *text, bool code) {
	while (*text) {
		unsigned char c = *text;
		if (c >= 0x80) {
			text += print_unicode(text);
			at_line_start = false;
			continue;
		}
		text++;
		if (!code && isspace(c)) {
			if (c == '\n' && !in_argument) {
				end_line();
			} else if (!at_line_start) {
				PRINT_OUTPUT(" ");
			}
			continue;
		}
		if (at_line_start && (c == '.' || c == '\'')) {
			PRINT_OUTPUT("\\&");
		}
		switch (c) {
			case '\\': PRINT_OUTPUT("\\e");                                          break;
			case '^':  PRINT_OUTPUT("\\(ha");                                        break;
			case '`':  PRINT_OUTPUT("\\(ga");                                        break;
			case '~':  PRINT_OUTPUT("\\(ti");                                        break;
			case '"':  PRINT_OUTPUT(in_argument ? "\\(dq" : "\"");                   break;
			case '\'': PRINT_OUTPUT(code ? "\\(aq" : in_argument ? "\\(cq" : "'");   break;
			case '\n': PRINT_OUTPUT(" ");                                            break;
			default:   PRINT_OUTPUT("%c", c);                                        break;
		}
		at_line_start = false;
	}
}

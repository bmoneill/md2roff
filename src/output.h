/*
 * The interface between the Markdown parser, which md2man and md2ms share, and
 * the code that writes their output.
 */
#ifndef OUTPUT_H
#define OUTPUT_H

#include <stdbool.h>
#include <stdio.h>

// The styles of emphasized text, which can be combined
#define STYLE_BOLD 0x1
#define STYLE_ITALIC 0x2

#define MAX_LIST_DEPTH 16

// Implemented by the parser, in markdown.l

// Converts the input, writing it with the print functions below
void parse_markdown(FILE *);
// Converts the text of a heading or a link
void parse_inline(const char *);

// Implemented by each output format, in md2man.c and md2ms.c

// Reads the command line, returns false if it is wrong
bool parse_args(int, char **);
void print_begin(void);
void print_end(void);

// Blocks
void print_paragraph(void); // Also a new paragraph of a list item
void print_heading(int level, const char *text);
void print_rule(void);
void print_code_begin(void);
void print_code_line(const char *);
void print_code_end(void);
void print_quote_begin(void);
void print_quote_end(void);
void print_list_begin(void); // A list, which may be within another one
void print_list_item(const char *marker); // "-", "*", "+" or a number like "1."
void print_list_end(void);

// Text within a block
void print_text(const char *);
void print_url(const char *);
void print_code_span(const char *);
void print_link(const char *url, const char *text, bool spaced);
void print_style(int);
void print_space(void);
void print_newline(void); // The end of a line of input
void print_break(void);

#endif

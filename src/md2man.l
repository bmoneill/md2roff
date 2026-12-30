%{
#include <ctype.h>
#include <getopt.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "util.h"

#ifndef VERSION
#define VERSION "unknown"
#endif

#define FONT_B 0x1
#define FONT_I 0x2

#define MAX_LIST_DEPTH 16
#define BLOCK_INDENT 4
#define TAB_WIDTH 4

#define YY_INPUT(buf, result, max_size) result = read_input(buf, max_size)

typedef enum {
	PRE_SH1,
	PRE_SH2,
	PRE_SH3,
	PRE_SH4,
	PRE_SH5,
	PRE_SH6,
	PRE_IP,
	PRE_IP_NUM,
	SUR_BI,
	SUR_B,
	SUR_I,
	SUR_M
} ManTag;

typedef struct {
	int marker;  // Column of the list marker
	int content; // Column of the text after the marker
	int width;   // Indentation of the text in the output
} List;

void close_lists(int);
void do_blank(void);
void do_code(char *);
void do_fence(char *);
void do_image(char *);
void do_indent(char *);
void do_link(char *);
void do_pre(char *, ManTag);
void do_quote(char *);
void do_rule(void);
void do_surround(char *, ManTag);
void end_code(void);
int get_indent(const char *, int *);
bool is_indented_code(int);
int parse_args(int, char **);
void print_code(const char *);
void print_font(void);
void print_head(void);
void print_heading(const char *, char *);
void print_inline(const char *);
void print_item(const char *, int, int, int);
void print_newline(bool);
void print_request(const char *, ...);
void print_space(void);
void print_text(const char *);
void print_url(const char *);
int print_unicode(const unsigned char *);
int read_input(char *, int);
void set_quote(int);
bool spans_block(const char *);
void start_block(int);
void start_code(int, int, char);
void start_paragraph(void);
void usage(FILE *, char *);

bool head_printed = false; // .TH has been written
bool line_start = true;    // The output is at the start of a line
bool in_paragraph = false; // Text continues the current paragraph
bool fresh = false;        // The last request already starts a paragraph
bool in_argument = false;  // Text is part of a quoted macro argument
bool in_title = false;
bool in_code = false;
bool in_url = false;
bool hard_break = false;
bool space = false;        // A space is due before the next text
int font = 0;
int indent = 0;            // Column where the text of the current line starts

List lists[MAX_LIST_DEPTH];
int list_depth = 0;

int quote_depth = 0;
bool quoted_line = false;

char fence_char = 0;       // 0 for indented code
int fence_length = 0;
int code_indent = 0;       // Columns to remove from each line of code
int code_blanks = 0;
%}

%option noyywrap
%option nounput
%option noinput

SPACE  [ \t]+
WS     ([ \t]+|[ \t]*\n[ \t]*)
WORD   [a-zA-Z0-9\x80-\xff]
ESC    \\[^\n]
CODE1  "`"({WS}?[^` \t\n])+{WS}?"`"
CODE2  "``"({SPACE}?[^` \t\n]|{SPACE}"`"[^`\n])({SPACE}?([^` \t\n]|"`"[^`\n]))*{SPACE}?"``"
CODE3  "```"({SPACE}?[^` \t\n]|{SPACE}"`""`"?[^`\n])({SPACE}?([^` \t\n]|"`""`"?[^`\n]))*{SPACE}?"```"
URL    ([^()\[\]<> \t\n\\]|{ESC}|"("[^()\[\] \t\n]*")")*
TITLE  (\"[^\"\]\n]*\"|\'[^\'\]\n]*\')
DEST   "("[ \t]*({URL}|"<"[^<>\]\n]*">")({WS}{TITLE})?[ \t]*")"
LTEXT  ([^\[\]`\\ \t\n]|{ESC}|{CODE1}|"["[^\[\]\n]*"]")
LINK   "["{WS}?({LTEXT}{WS}?)*"]"{DEST}
SKIP   ({ESC}|{CODE1}|"]("[^() \t\n]*")")
STAR   ([^*`\\ \t\n]|{SKIP})
STAR1  "*""**"?{STAR}({WS}?("**"{WS}?)?{STAR})*"**"?"*"
STAR2  "**""*"?{STAR}({WS}?("*"{WS}?)?{STAR})*"*"?"**"
STAR3  "***"{STAR}({WS}?{STAR})*"***"
UNDER  ([^_`\\ \t\n]|{SKIP})
UNDERS ({UNDER}|"_"+{WORD})
UNDER1 "_""__"?{UNDER}({WS}?("__"{WS}?)?{UNDERS})*"__"?"_"
UNDER2 "__""_"?{UNDER}({WS}?("_"{WS}?)?{UNDERS})*"_"?"__"
UNDER3 "___"{UNDER}({WS}?{UNDERS})*"___"

%x CODEBLOCK
%s INLINE
%%
<CODEBLOCK>[^\n]*\n                      { do_code(yytext); }
<INITIAL>{
^[ \t]*"```"[^`\n]*\n                    { do_fence(yytext); }
^[ \t]*"~~~"[^\n]*\n                     { do_fence(yytext); }
^" "{0,3}"#"{SPACE}[^ \t\n][^\n]*\n      { do_pre(yytext, PRE_SH1); }
^" "{0,3}"##"{SPACE}[^ \t\n][^\n]*\n     { do_pre(yytext, PRE_SH2); }
^" "{0,3}"###"{SPACE}[^ \t\n][^\n]*\n    { do_pre(yytext, PRE_SH3); }
^" "{0,3}"####"{SPACE}[^ \t\n][^\n]*\n   { do_pre(yytext, PRE_SH4); }
^" "{0,3}"#####"{SPACE}[^ \t\n][^\n]*\n  { do_pre(yytext, PRE_SH5); }
^" "{0,3}"######"{SPACE}[^ \t\n][^\n]*\n { do_pre(yytext, PRE_SH6); }
^[ \t]*[-+*]{SPACE}                      { do_pre(yytext, PRE_IP); }
^[ \t]*[0-9]{1,9}[.)]{SPACE}             { do_pre(yytext, PRE_IP_NUM); }
^" "{0,3}("*"[ \t]*){3,}\n               { do_rule(); }
^" "{0,3}("-"[ \t]*){3,}\n               { do_rule(); }
^" "{0,3}("_"[ \t]*){3,}\n               { do_rule(); }
^" "{0,3}(">"" "?)+                      { do_quote(yytext); }
^[ \t]*\n                                { do_blank(); }
^[ \t]+                                  { do_indent(yytext); }
}
{LINK}                                   { do_link(yytext); }
"!"{LINK}                                { do_image(yytext); }
{STAR3}|{UNDER3}                         { do_surround(yytext, SUR_BI); }
{STAR2}|{UNDER2}                         { do_surround(yytext, SUR_B); }
{STAR1}|{UNDER1}                         { do_surround(yytext, SUR_I); }
{CODE1}|{CODE2}|{CODE3}                  { do_surround(yytext, SUR_M); }
"http"s?"://"[^][()<>*`\"\\ \t\n]+       { print_url(yytext); }
\\[[:punct:]]                            { print_text(&yytext[1]); }
[ \t]*\\\n|"  "" "*\n                        { print_newline(true); }
[ \t]*\n                                 { print_newline(false); }
{SPACE}                                  { print_space(); }
"\xef\xbb\xbf"                           { yy_set_bol(1); /* Byte order mark */ }
{WORD}({WORD}|"_")*                      { print_text(yytext); }
.                                        { print_text(yytext); }
%%

/* Ends the lists that text at the given column is not a part of. */
void close_lists(int column) {
	while (list_depth > 0 && column < lists[list_depth - 1].marker + 2) {
		list_depth--;
		if (list_depth > 0) {
			print_request(".RE");
		}
		fresh = false;
	}
}

void do_blank(void) {
	in_paragraph = false;
	print_newline(false);
}

void do_code(char *text) {
	int column = 0;
	int length = 0;

	// Skip the quote markers, a line without them ends the block
	for (int i = 0; i < quote_depth && !quoted_line; i++) {
		char *marker = text + strspn(text, " ");
		if (*marker != '>') {
			end_code();
			yyless(0);
			return;
		}
		text = marker + 1;
		if (*text == ' ') {
			text++;
		}
	}
	quoted_line = false;

	char *start = text + get_indent(text, &column);
	if (fence_char) {
		while (start[length] == fence_char) {
			length++;
		}
		if (length >= fence_length && start[length + strspn(&start[length], " \t")] == '\n') {
			end_code();
			return;
		}
	} else if (*start == '\n') {
		code_blanks++;
		return;
	} else if (column < code_indent) {
		end_code();
		yyless(0);
		return;
	}

	for (; code_blanks > 0; code_blanks--) {
		print_code("\n");
	}
	for (column = 0; column < code_indent; text++) {
		if (*text == ' ') {
			column++;
		} else if (*text == '\t') {
			column += TAB_WIDTH - column % TAB_WIDTH;
		} else {
			break;
		}
	}
	print_code(text);
}

void do_fence(char *text) {
	int column = 0;
	char *start = text + get_indent(text, &column);
	int length = 0;
	while (start[length] == start[0]) {
		length++;
	}
	start_code(indent + column, length, start[0]);
	quoted_line = false;
}

void do_image(char *text) {
	if (spans_block(text)) {
		print_text("!");
		yyless(1);
		return;
	}
	do_link(&text[1]);
}

void do_indent(char *text) {
	int column = 0;
	get_indent(text, &column);
	if (is_indented_code(indent + column)) {
		start_code(indent + column, 0, 0);
		yyless(0);
		return;
	}
	indent += column;
}

void do_link(char *text) {
	if (spans_block(text)) {
		print_text("[");
		yyless(1);
		return;
	}

	char *text_start = text + 1;
	char *text_end = strstr(text, "](");
	for (char *next = text_end; next; next = strstr(next + 1, "](")) {
		text_end = next;
	}
	*text_end = '\0';

	char *url_start = text_end + 2;
	url_start += strspn(url_start, " \t");
	char *url_end;
	if (*url_start == '<') {
		url_start++;
		url_end = strchr(url_start, '>');
	} else {
		// The last parenthesis closes the link
		url_end = url_start + strcspn(url_start, " \t\n");
		if (*url_end == '\0') {
			url_end--;
		}
	}
	*url_end = '\0';

	print_inline(text_start);
	// Links within the document have nowhere to go on a manpage
	if (*url_start != '\0' && *url_start != '#' && strcmp(text_start, url_start) != 0) {
		if (*text_start != '\0') {
			print_space();
		}
		print_text("<");
		print_url(url_start);
		print_text(">");
	}
}

void do_pre(char *text, ManTag type) {
	int column = 0;
	char *start = text + get_indent(text, &column);
	int marker = strcspn(start, " \t");

	switch (type) {
		case PRE_SH1: print_heading(head_printed ? ".SH" : ".TH", &start[marker]); break;
		case PRE_SH2: print_heading(".SH", &start[marker]);                        break;
		case PRE_SH3:
		case PRE_SH4:
		case PRE_SH5:
		case PRE_SH6: print_heading(".SS", &start[marker]);                        break;
		case PRE_IP:
		case PRE_IP_NUM:
			if (list_depth == 0 && is_indented_code(indent + column)) {
				start_code(indent + column, 0, 0);
				yyless(0);
				break;
			}
			if (type == PRE_IP_NUM && in_paragraph && list_depth == 0 && atoi(start) != 1) {
				// A wrapped line that happens to start with a number
				start[marker] = '\0';
				print_text(start);
				print_space();
				break;
			}
			column += indent;
			indent = column + marker;
			get_indent(&start[marker], &indent);
			start[marker] = '\0';
			if (type == PRE_IP) {
				print_item("\\(bu", 2, column, indent);
			} else {
				print_item(start, marker < 3 ? 4 : marker + 2, column, indent);
			}
			yy_set_bol(1);
			break;
		default: break;
	}
}

void do_quote(char *text) {
	int depth = 0;
	for (; *text; text++) {
		if (*text == '>') {
			depth++;
		}
	}
	if (depth > quote_depth || !in_paragraph) {
		set_quote(depth);
	}
	quoted_line = true;
	indent = 0;
	yy_set_bol(1);
}

void do_rule(void) {
	start_block(0);
	start_paragraph();
	print_request(".ce");
	print_text("* * *");
	do_blank();
}

void do_surround(char *text, ManTag type) {
	int old_font = font;
	int length = 1;
	unsigned char next = yy_hold_char; // The character after the token

	// An underscore within a word does not end the span
	if (spans_block(text) || (text[0] == '_' && (isalnum(next) || next == '_' || next >= 0x80))) {
		char marker[] = {text[0], '\0'};
		print_text(marker);
		yyless(1);
		return;
	}

	switch (type) {
		case SUR_BI: font |= FONT_B | FONT_I; length = 3;                 break;
		case SUR_B:  font |= FONT_B;          length = 2;                 break;
		case SUR_I:  font |= FONT_I;          length = 1;                 break;
		case SUR_M:  font |= FONT_B;          length = strspn(text, "`"); break;
		default: break;
	}

	if (font != old_font) {
		print_font();
	}
	char *content = strip_surround(text, length);
	if (type != SUR_M) {
		print_inline(content);
	} else {
		char *end = content + strlen(content);
		while (end > content && isspace((unsigned char)end[-1])) {
			end--;
		}
		*end = '\0';
		in_code = true;
		print_text(content);
		in_code = false;
	}
	if (font != old_font) {
		font = old_font;
		print_font();
	}
}

void end_code(void) {
	print_request(".ft R");
	print_request(".fi");
	print_request(".RE");
	in_paragraph = false;
	code_blanks = 0;
	indent = 0;
	BEGIN(INITIAL);
}

/* Adds the width of the leading whitespace to column and returns its length. */
int get_indent(const char *text, int *column) {
	int i;
	for (i = 0; text[i] == ' ' || text[i] == '\t'; i++) {
		*column += text[i] == '\t' ? TAB_WIDTH - *column % TAB_WIDTH : 1;
	}
	return i;
}

bool is_indented_code(int column) {
	int content = 0;
	for (int i = 0; i < list_depth && column >= lists[i].marker + 2; i++) {
		content = lists[i].content;
	}
	return !in_paragraph && column >= content + 4;
}

int parse_args(int argc, char **argv) {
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
			default: usage(stderr, argv[0]);          return 0;
		}
	}

	if (argc - optind > 1) {
		usage(stderr, argv[0]);
		return 0;
	}
	if (optind < argc) {
		args.input = open_file(argv[optind], "r");
	}
	if (output) {
		args.output = open_output(output, args.input);
	}
	return 1;
}

/* Prints a line of a code block, which ends with a newline. */
void print_code(const char *text) {
	if (*text == '\n') {
		PRINT_OUTPUT("\n");
		return;
	}
	in_code = true;
	print_text(text);
	in_code = false;
}

void print_font(void) {
	static const char *fonts[] = {"\\fR", "\\fB", "\\fI", "\\f(BI"};
	if (in_title) {
		return;
	}
	start_paragraph();
	PRINT_OUTPUT("%s", fonts[font]);
	line_start = false;
}

void print_head(void) {
	print_request(".TH %s", args.title ? args.title : "UNTITLED 1");
	head_printed = fresh = true;
}

void print_heading(const char *macro, char *text) {
	char *end = text + strlen(text);

	// Remove whitespace and the optional closing sequence
	while (isspace((unsigned char)end[-1])) {
		end--;
	}
	char *closing = end;
	while (closing[-1] == '#') {
		closing--;
	}
	if (closing[-1] == ' ' || closing[-1] == '\t') {
		end = closing;
		while (end > text && isspace((unsigned char)end[-1])) {
			end--;
		}
	}
	*end = '\0';
	text += strspn(text, " \t");

	in_title = macro[1] == 'T';
	head_printed |= in_title;
	start_block(0);
	if (quote_depth > 0) {
		// .SH would reset the indentation of the quote
		font = FONT_B;
		print_font();
		print_inline(text);
		font = 0;
		print_font();
		do_blank();
		return;
	}

	if (!line_start) {
		PRINT_OUTPUT("\n");
	}
	PRINT_OUTPUT("%s \"", macro);
	line_start = false;
	in_paragraph = in_argument = true;
	font = FONT_B;
	print_inline(text);
	font = 0;
	PRINT_OUTPUT("%s\n", in_title ? "\" 1" : "\"");
	line_start = fresh = true;
	in_paragraph = in_argument = in_title = false;
	print_newline(false);
}

/* Runs the lexer on text that is part of the current token. */
void print_inline(const char *text) {
	YY_BUFFER_STATE outer = YY_CURRENT_BUFFER;
	int state = YY_START;
	YY_BUFFER_STATE inner = yy_scan_string(text);
	BEGIN(INLINE);
	yylex();
	yy_delete_buffer(inner);
	yy_switch_to_buffer(outer);
	BEGIN(state);
}

void print_item(const char *tag, int width, int marker, int content) {
	start_block(marker + 2);
	if (list_depth == 0 || (marker >= lists[list_depth - 1].marker + 2 && list_depth < MAX_LIST_DEPTH)) {
		if (list_depth > 0) {
			print_request(".RS %d", lists[list_depth - 1].width);
		}
		list_depth++;
		lists[list_depth - 1].marker = marker;
	}
	lists[list_depth - 1].content = content;
	lists[list_depth - 1].width = width;
	print_request(".IP %s %d", tag, width);
	fresh = true;
}

void print_newline(bool is_break) {
	if (!line_start) {
		PRINT_OUTPUT("\n");
		line_start = true;
	}
	hard_break = is_break;
	space = false;
	indent = 0;
	quoted_line = false;
}

void print_request(const char *format, ...) {
	va_list ap;
	if (!line_start) {
		PRINT_OUTPUT("\n");
	}
	va_start(ap, format);
	vfprintf(args.output, format, ap);
	va_end(ap);
	PRINT_OUTPUT("\n");
	line_start = true;
}

void print_space(void) {
	space = in_paragraph && !line_start;
}

/* Prints text with everything that is special to roff escaped. */
void print_text(const char *text) {
	const unsigned char *c = (const unsigned char *)text;

	start_paragraph();
	for (; *c; c++) {
		if ((*c == ' ' || *c == '\t') && YY_START != CODEBLOCK) {
			print_space();
			continue;
		}
		if (space && *c != '\n') {
			PRINT_OUTPUT(" ");
		}
		space = false;

		bool start = line_start;
		line_start = false;
		if (in_title && strchr("\"'-^`~/", *c)) {
			// groff may cut a long title in the middle of an escape
			PRINT_OUTPUT(*c == '"' ? "\"\"" : "%c", *c);
			continue;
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
				if (*c < 0x80) {
					PRINT_OUTPUT("%c", *c);
				} else {
					c += print_unicode(c) - 1;
				}
				break;
		}
	}
}

/* Prints the character at the start of the string and returns its length. */
int print_unicode(const unsigned char *c) {
	unsigned int value = c[0];
	int length = c[0] >= 0xf0 ? 4 : c[0] >= 0xe0 ? 3 : c[0] >= 0xc2 ? 2 : 1;

	if (length > 1) {
		value &= 0x7f >> length;
	}
	for (int i = 1; i < length; i++) {
		if ((c[i] & 0xc0) != 0x80) {
			// Not UTF-8, take the byte as Latin-1
			value = c[0];
			length = 1;
			break;
		}
		value = value << 6 | (c[i] & 0x3f);
	}
	PRINT_OUTPUT("\\[u%04X]", value);
	return length;
}

void print_url(const char *text) {
	in_url = true;
	print_text(text);
	in_url = false;
}

/* Reads input without control characters, and with a newline at the end. */
int read_input(char *buffer, int size) {
	static int last = '\n';
	int c;
	int length = 0;
	while (length < size && (c = getc(args.input)) != EOF) {
		if (c == '\n' || c == '\t' || c >= ' ') {
			buffer[length++] = last = c;
		}
	}
	if (length == 0 && last != '\n') {
		buffer[length++] = last = '\n';
	}
	return length;
}

void set_quote(int depth) {
	if (depth == quote_depth) {
		return;
	}
	if (!head_printed) {
		print_head();
	}
	close_lists(0);
	for (; quote_depth < depth; quote_depth++) {
		print_request(".RS %d", BLOCK_INDENT);
	}
	for (; quote_depth > depth; quote_depth--) {
		print_request(".RE");
	}
	in_paragraph = fresh = false;
}

/* Checks if a line after the first starts another block, which ends the span. */
bool spans_block(const char *text) {
	while ((text = strchr(text, '\n'))) {
		text += 1 + strspn(text + 1, " \t");
		size_t length = strspn(text, "#");
		if (length == 0) {
			length = strspn(text, "0123456789");
			if (length > 0 && (text[length] == '.' || text[length] == ')')) {
				length++;
			} else {
				length = strchr("-+*", *text) != NULL;
			}
		}
		if (*text == '>' || !strncmp(text, "```", 3) || !strncmp(text, "~~~", 3)
			|| (length > 0 && strchr(" \t", text[length]))) {
			return true;
		}
	}
	return false;
}

/* Ends the previous paragraph and everything the given column is not a part of. */
void start_block(int column) {
	if (!head_printed) {
		print_head();
	}
	if (!quoted_line) {
		set_quote(0);
	}
	close_lists(column);
	in_paragraph = hard_break = space = false;
}

void start_code(int column, int length, char c) {
	int width = BLOCK_INDENT;

	start_block(column);
	fence_char = c;
	fence_length = length;
	code_indent = c ? column : 4;
	if (list_depth > 0) {
		width += lists[list_depth - 1].width;
		code_indent += c ? 0 : lists[list_depth - 1].content;
	}
	print_request(".RS %d", width);
	if (!fresh) {
		print_request(".PP");
	}
	print_request(".nf");
	print_request(".if t .ft CR"); // Terminals may not have this font
	fresh = false;
	in_paragraph = true;
	BEGIN(CODEBLOCK);
}

void start_paragraph(void) {
	if (!in_paragraph) {
		start_block(indent);
		if (!fresh && list_depth > 0) {
			print_request(".IP \"\" %d", lists[list_depth - 1].width);
		} else if (!fresh) {
			print_request(".PP");
		}
		fresh = false;
		in_paragraph = true;
	}
	if (hard_break) {
		hard_break = false;
		print_request(".br");
	}
	if (space) {
		space = false;
		PRINT_OUTPUT(" ");
	}
}

void usage(FILE *file, char *argv0) {
	fprintf(file, "Usage: %s [-h] [--version] [-t title] [-o outputfile] [inputfile]\n", argv0);
}

int main(int argc, char *argv[]) {
	int status = EXIT_SUCCESS;

	args.input = stdin;
	args.output = stdout;
	args.flags = 0;

	if (!parse_args(argc, argv)) {
		return EXIT_FAILURE;
	}

	if (args.title) {
		print_head();
	}
	yyin = args.input;
	yylex();
	if (YY_START == CODEBLOCK) {
		end_code();
	}
	do_blank();
	start_block(0);
	yylex_destroy();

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

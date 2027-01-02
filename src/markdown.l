%{
/*
 * The Markdown parser of md2man and md2ms. It works out what the input means,
 * and writes it with the print functions that each of them implements.
 */
#include <ctype.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "output.h"
#include "util.h"

#define TAB_WIDTH 4

#define YY_INPUT(buf, result, max_size) result = read_input(buf, max_size)

typedef struct {
	int marker;  // Column of the list marker
	int content; // Column of the text after the marker
} List;

static void begin_text(void);
static char *closing_backticks(const char *, size_t);
static void close_code(void);
static void close_lists(int);
static void do_blank(void);
static void do_code(char *);
static void do_code_span(char *);
static void do_emphasis(char *, int, int);
static void do_fence(char *);
static void do_heading(char *);
static void do_html(const char *);
static void do_image(char *);
static void do_indent(char *);
static void do_item(char *);
static void do_link(char *);
static void do_newline(bool);
static void do_quote(char *);
static void do_rule(void);
static void do_space(void);
static void do_text(const char *);
static int get_indent(const char *, int *);
static bool has_unpaired_bold(const char *, const char *);
static bool is_indented_code(int);
static char *label_end(char *);
static int read_input(char *, int);
static void set_quote(int);
static bool spans_block(const char *);
static bool starts_letter(unsigned char);
static void start_block(int);
static void start_code(int, int, char);

static bool in_paragraph = false; // Text continues the current paragraph
static bool hard_break = false;   // A line break is due before the next text
static bool space = false;        // A space is due before the next text
static int style = 0;             // Emphasis of the current text
static int indent = 0;            // Column where the text of the current line starts

static List lists[MAX_LIST_DEPTH];
static int list_depth = 0;

static int quote_depth = 0;
static bool quoted_line = false;

static char fence_char = 0;       // 0 for indented code
static int fence_length = 0;
static int code_indent = 0;       // Columns to remove from each line of code
static int code_blanks = 0;
%}

%option noyywrap
%option nounput
%option noinput

SPACE  [ \t]+
WS     ([ \t]+|[ \t]*\n[ \t]*)
/* Non-ASCII characters other than punctuation and symbols are letters */
LETTER [a-zA-Z0-9]|[\xC3-\xDF][\x80-\xBF]|[\xE0\xE1\xE3-\xED][\x80-\xBF]{2}
ESC    \\[^\n]
/* A code span can't go on to a line that starts with a backtick, which may be a fence */
CODE1  "`"(({WS}?[^` \t\n])+{SPACE}?|{SPACE})"`"
CODE2  "``"({WS}?[^` \t\n]|{SPACE}"`"[^`\n])({WS}?[^` \t\n]|{SPACE}?"`"[^`\n])*{SPACE}?"``"
CODE3  "```"({SPACE}?[^` \t\n]|{SPACE}"`""`"?[^`\n])({SPACE}?([^` \t\n]|"`""`"?[^`\n]))*{SPACE}?"```"
URL    ([^()<> \t\n\\]|{ESC}|"("[^() \t\n]*")")*
TITLE  (\"[^\"\n]*\"|\'[^\'\n]*\'|"("[^()\n]*")")
DEST   "("[ \t]*({URL}|"<"[^<>\n]*">")({WS}{TITLE})?[ \t]*")"
LTEXT  ([^\[\]`\\ \t\n]|{ESC}|{CODE1}|{CODE2}|{CODE3}|"["[^\[\]\n]*"]")
LINK   "["{WS}?({LTEXT}{WS}?)*"]"{DEST}
/* A link with a single backtick in its text, which LINK does not match */
TICK_LINK "["[^\[\]`\n]*"`"[^\[\]`\n]*"]("[^() \t\n]*")"
SKIP   ({ESC}|{CODE1}|"]("[^() \t\n]*")")
STAR   ([^*`\\ \t\n]|{SKIP})
STAR1  "*""**"?{STAR}({WS}?("**"{WS}?)?{STAR})*"**"?"*"
STAR2  "**""*"?{STAR}({WS}?("*"{WS}?)?{STAR})*"*"?"**"
STAR3  "***"{STAR}({WS}?{STAR})*"***"
UNDER  ([^_`\\ \t\n]|{SKIP})
/* Only the first byte of a LETTER is needed here, which keeps the lexer small */
UNDERS ({UNDER}|"_"+[a-zA-Z0-9\xC3-\xE1\xE3-\xED])
UNDER1 "_""__"?{UNDER}({WS}?("__"{WS}?)?{UNDERS})*"__"?"_"
UNDER2 "__""_"?{UNDER}({WS}?("_"{WS}?)?{UNDERS})*"_"?"__"
UNDER3 "___"{UNDER}({WS}?{UNDERS})*"___"

AUTOLINK "<"[a-zA-Z][a-zA-Z0-9+.-]*":"[^<> \t\n]*">"
HTML     "<"[a-zA-Z/!][^<>\n]*">"
BARE_URL [a-zA-Z0-9]+"://"[^<>()\[\]*`\"|\\ \t\n]+

%x CODEBLOCK
%s INLINE
%%
<CODEBLOCK>[^\n]*\n                      { do_code(yytext); }
<INITIAL>{
^[ \t]*"```"[^`\n]*\n                    { do_fence(yytext); }
^[ \t]*"~~~"[^\n]*\n                     { do_fence(yytext); }
^" "{0,3}"#"{1,6}{SPACE}[^ \t\n][^\n]*\n { do_heading(yytext); }
^[ \t]*[-+*]{SPACE}                      { do_item(yytext); }
^[ \t]*[0-9]{1,9}[.)]{SPACE}             { do_item(yytext); }
^" "{0,3}("*"[ \t]*){3,}\n               { do_rule(); }
^" "{0,3}("-"[ \t]*){3,}\n               { do_rule(); }
^" "{0,3}("_"[ \t]*){3,}\n               { do_rule(); }
^" "{0,3}(">"" "?)+                      { do_quote(yytext); }
^[ \t]*\n                                { do_blank(); }
^[ \t]+                                  { do_indent(yytext); }
}
{LINK}|{TICK_LINK}                       { do_link(yytext); }
"!"{LINK}                                { do_image(yytext); }
{STAR3}|{UNDER3}                         { do_emphasis(yytext, STYLE_BOLD | STYLE_ITALIC, 3); }
{STAR2}|{UNDER2}                         { do_emphasis(yytext, STYLE_BOLD, 2); }
{STAR1}|{UNDER1}                         { do_emphasis(yytext, STYLE_ITALIC, 1); }
{CODE1}|{CODE2}|{CODE3}                  { do_code_span(yytext); }
{AUTOLINK}                               {
	yytext[yyleng - 1] = '\0';
	do_text("<");
	print_url(&yytext[1]);
	print_text(">");
}
{HTML}                                   { do_html(yytext); }
{BARE_URL}                               { begin_text(); print_url(yytext); }
\\[[:punct:]]                            { do_text(&yytext[1]); }
\\\n/[ \t]*[^ \t\n]                    { do_newline(true); }
"  "" "*\n                               { do_newline(true); }
[ \t]*\n                                 { do_newline(false); }
{SPACE}                                  { do_space(); }
"\xef\xbb\xbf"                           { yy_set_bol(1); /* Byte order mark */ }
({LETTER})({LETTER}|"_")*                { do_text(yytext); }
[\x80-\xFF][\x80-\xBF]*                  { do_text(yytext); /* One character */ }
.                                        { do_text(yytext); }
%%

// Must be called before writing text, writes everything that is due before it
static void begin_text(void) {
	if (!in_paragraph) {
		start_block(indent);
		print_paragraph();
		in_paragraph = true;
	}
	if (hard_break) {
		hard_break = false;
		print_break();
	}
	if (space) {
		space = false;
		print_space();
	}
}

// Returns the next run of exactly the given number of backticks
static char *closing_backticks(const char *text, size_t length) {
	for (char *next = strchr(text, '`'); next; next = strchr(next, '`')) {
		size_t run = strspn(next, "`");
		if (run == length) {
			return next;
		}
		next += run;
	}
	return NULL;
}

static void close_code(void) {
	print_code_end();
	in_paragraph = false;
	code_blanks = 0;
	indent = 0;
	BEGIN(INITIAL);
}

// Ends the lists that text at the given column is not a part of
static void close_lists(int column) {
	while (list_depth > 0 && column < lists[list_depth - 1].marker + 2) {
		list_depth--;
		print_list_end();
	}
}

static void do_blank(void) {
	// Unless it has a quote marker, a blank line ends the quote
	if (!quoted_line) {
		set_quote(0);
	}
	in_paragraph = false;
	do_newline(false);
}

static void do_code(char *text) {
	int column = 0;
	int length = 0;

	// Skip the quote markers, a line without them ends the block
	for (int i = 0; i < quote_depth && !quoted_line; i++) {
		char *marker = text + strspn(text, " ");
		if (*marker != '>') {
			close_code();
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
			close_code();
			return;
		}
	} else if (*start == '\n') {
		code_blanks++;
		return;
	} else if (column < code_indent) {
		close_code();
		yyless(0);
		return;
	}

	for (; code_blanks > 0; code_blanks--) {
		print_code_line("");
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
	text[strlen(text) - 1] = '\0';
	print_code_line(text);
}

static void do_code_span(char *text) {
	if (spans_block(text)) {
		do_text("`");
		yyless(1);
		return;
	}

	size_t ticks = strspn(text, "`");
	char *code = text + ticks;
	char *end = text + yyleng - ticks;
	*end = '\0';

	// A space on both sides only separates the code from the backticks
	if (end - code > 1 && strchr(" \n", *code) && strchr(" \n", end[-1])
		&& code[strspn(code, " \n")] != '\0') {
		code++;
		end[-1] = '\0';
	}
	begin_text();
	print_code_span(code);
}

static void do_emphasis(char *text, int added, int length) {
	unsigned char next = yy_hold_char; // The character after the token

	// An underscore within a word does not end the span
	if (spans_block(text) || (text[0] == '_' && (next == '_' || starts_letter(next)))
		|| (length == 1 && has_unpaired_bold(text + 1, text + yyleng - 1))) {
		char marker[] = {text[0], '\0'};
		do_text(marker);
		yyless(1);
		return;
	}

	int outer = style;
	begin_text();
	style |= added;
	print_style(style);
	parse_inline(strip_surround(text, length));
	style = outer;
	print_style(style);
}

static void do_fence(char *text) {
	int column = 0;
	char *start = text + get_indent(text, &column);
	int length = 0;
	while (start[length] == start[0]) {
		length++;
	}
	start_code(indent + column, length, start[0]);
	quoted_line = false;
}

static void do_heading(char *text) {
	text += strspn(text, " ");
	int level = strspn(text, "#");
	text += level;

	// Remove whitespace and the optional closing sequence
	char *end = text + strlen(text);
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

	start_block(0);
	in_paragraph = true; // The text of the heading does not start a paragraph
	print_heading(level, text);
	in_paragraph = false;
	do_newline(false);
}

// HTML is written as it is
static void do_html(const char *tag) {
	begin_text();
	// A URL in a tag still needs places to break the line
	if (strstr(tag, "://")) {
		print_url(tag);
	} else {
		print_text(tag);
	}
}

static void do_image(char *text) {
	if (spans_block(text)) {
		do_text("!");
		yyless(1);
		return;
	}
	// Images can't be shown, so they are written as links
	do_link(&text[1]);
}

static void do_indent(char *text) {
	int column = 0;
	get_indent(text, &column);
	if (is_indented_code(indent + column)) {
		start_code(indent + column, 0, 0);
		yyless(0);
		return;
	}
	indent += column;
}

static void do_item(char *text) {
	int column = 0;
	char *start = text + get_indent(text, &column);
	int length = strcspn(start, " \t");

	if (list_depth == 0 && is_indented_code(indent + column)) {
		start_code(indent + column, 0, 0);
		yyless(0);
		return;
	}
	if (isdigit((unsigned char)*start) && in_paragraph && list_depth == 0 && atoi(start) != 1) {
		// A wrapped line that happens to start with a number
		start[length] = '\0';
		do_text(start);
		do_space();
		return;
	}

	column += indent;
	indent = column + length;
	get_indent(&start[length], &indent);
	start[length] = '\0';

	start_block(column + 2);
	if (list_depth == 0 || (column >= lists[list_depth - 1].marker + 2 && list_depth < MAX_LIST_DEPTH)) {
		lists[list_depth++].marker = column;
		print_list_begin();
	}
	lists[list_depth - 1].content = indent;
	print_list_item(start);
	yy_set_bol(1);
}

static void do_link(char *text) {
	if (spans_block(text)) {
		do_text("[");
		yyless(1);
		return;
	}
	// Read before the text of the link is parsed, which changes it
	bool spaced = yy_hold_char == ' ' || yy_hold_char == '\t' || yy_hold_char == '\n';

	char *label = text + 1;
	char *end = label_end(label);
	char *url = end + 2 + strspn(end + 2, " \t");
	char *url_end = url;
	if (*url == '<') {
		url++;
		url_end = strchr(url, '>');
	} else {
		for (int depth = 0; !strchr(" \t\n", *url_end) && (depth > 0 || *url_end != ')'); url_end++) {
			switch (*url_end) {
				case '\\': url_end++; break;
				case '(':  depth++;   break;
				case ')':  depth--;   break;
			}
		}
	}
	*url_end = '\0';

	// Remove the backslashes of escaped characters
	char *out = url;
	for (char *in = url; *in; in++) {
		if (*in == '\\' && ispunct((unsigned char)in[1])) {
			in++;
		}
		*out++ = *in;
	}
	*out = '\0';

	// Remove the whitespace around the text
	while (end > label && isspace((unsigned char)end[-1])) {
		end--;
	}
	*end = '\0';
	label += strspn(label, " \t\n");

	// A link without text within the document has nothing to show
	if (*label == '\0' && (*url == '\0' || *url == '#')) {
		return;
	}
	begin_text();
	print_link(url, label, spaced);
}

static void do_newline(bool is_break) {
	print_newline();
	hard_break = is_break;
	space = false;
	indent = 0;
	quoted_line = false;
}

static void do_quote(char *text) {
	int depth = 0;
	for (; *text; text++) {
		if (*text == '>') {
			depth++;
		}
	}
	// With fewer markers, a line can still continue the paragraph
	if (depth > quote_depth || !in_paragraph) {
		set_quote(depth);
	}
	quoted_line = true;
	indent = 0;
	yy_set_bol(1);
}

static void do_rule(void) {
	start_block(0);
	print_rule();
	do_newline(false);
}

static void do_space(void) {
	space = in_paragraph;
}

static void do_text(const char *text) {
	begin_text();
	print_text(text);
}

// Adds the width of the leading whitespace to column and returns its length
static int get_indent(const char *text, int *column) {
	int i;
	for (i = 0; text[i] == ' ' || text[i] == '\t'; i++) {
		*column += text[i] == '\t' ? TAB_WIDTH - *column % TAB_WIDTH : 1;
	}
	return i;
}

// Checks for a ** or __ in italic text that does not open or close bold text,
// which means that the italic marker is not one
static bool has_unpaired_bold(const char *text, const char *end) {
	char marker = text[-1];
	bool unpaired = false;
	for (; text < end; text++) {
		if (*text == '\\') {
			text++;
		} else if (*text == '`') {
			size_t length = strspn(text, "`");
			char *closing = closing_backticks(text + length, length);
			text = (closing ? closing : text) + length - 1;
		} else if (text[0] == marker && text[1] == marker) {
			// Markers between spaces and underscores within a word are literal
			bool spaced = isspace((unsigned char)text[-1]) && isspace((unsigned char)text[2]);
			bool in_word = marker == '_' && starts_letter(text[2])
				&& (isalnum((unsigned char)text[-1]) || (unsigned char)text[-1] >= 0x80);
			unpaired ^= !spaced && !in_word;
			text++;
		}
	}
	return unpaired;
}

static bool is_indented_code(int column) {
	int content = 0;
	for (int i = 0; i < list_depth && column >= lists[i].marker + 2; i++) {
		content = lists[i].content;
	}
	return !in_paragraph && column >= content + 4;
}

// Returns the "]" that ends the text of a link
static char *label_end(char *text) {
	for (int depth = 0; *text && (depth > 0 || *text != ']'); text++) {
		if (*text == '\\') {
			text++;
		} else if (*text == '[') {
			depth++;
		} else if (*text == ']') {
			depth--;
		} else if (*text == '`') {
			// Brackets in code spans don't count
			size_t length = strspn(text, "`");
			char *closing = closing_backticks(text + length, length);
			text = (closing ? closing : text) + length - 1;
		}
	}
	return text;
}

void parse_inline(const char *text) {
	YY_BUFFER_STATE outer = YY_CURRENT_BUFFER;
	int state = YY_START;
	YY_BUFFER_STATE inner = yy_scan_string(text);
	BEGIN(INLINE);
	yylex();
	yy_delete_buffer(inner);
	yy_switch_to_buffer(outer);
	BEGIN(state);
}

void parse_markdown(FILE *input) {
	yyin = input;
	yylex();
	if (YY_START == CODEBLOCK) {
		close_code();
	}

	// End everything that is still open
	do_newline(false);
	set_quote(0);
	close_lists(0);
	yylex_destroy();
}

// Reads input without byte order mark and control characters, and with a
// newline at the end
static int read_input(char *buffer, int size) {
	static bool started = false;
	static int last = '\n';
	int c;
	int length = 0;
	while (length < size && (c = getc(yyin)) != EOF) {
		if (c == '\n' || c == '\t' || c >= ' ') {
			buffer[length++] = last = c;
		}
	}
	if (!started && length >= 3 && memcmp(buffer, "\xEF\xBB\xBF", 3) == 0) {
		length -= 3;
		memmove(buffer, &buffer[3], length);
	}
	started = true;
	if (length == 0 && last != '\n') {
		buffer[length++] = last = '\n';
	}
	return length;
}

static void set_quote(int depth) {
	if (depth == quote_depth) {
		return;
	}
	close_lists(0);
	for (; quote_depth < depth; quote_depth++) {
		print_quote_begin();
	}
	for (; quote_depth > depth; quote_depth--) {
		print_quote_end();
	}
	in_paragraph = false;
}

// Checks if a byte is the start of a letter or digit, as LETTER matches them
static bool starts_letter(unsigned char c) {
	return isalnum(c) || (c >= 0xC3 && c <= 0xED && c != 0xE2);
}

// Checks if a line after the first starts another block, which ends the span
static bool spans_block(const char *text) {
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

// Ends the previous paragraph and everything the given column is not a part of
static void start_block(int column) {
	if (!quoted_line) {
		set_quote(0);
	}
	close_lists(column);
	in_paragraph = hard_break = space = false;
}

static void start_code(int column, int length, char c) {
	start_block(column);
	fence_char = c;
	fence_length = length;
	code_indent = c ? column : 4;
	if (list_depth > 0 && !c) {
		code_indent += lists[list_depth - 1].content;
	}
	print_code_begin();
	in_paragraph = true;
	BEGIN(CODEBLOCK);
}

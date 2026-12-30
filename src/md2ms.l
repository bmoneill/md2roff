%{
#include <ctype.h>
#include <getopt.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "util.h"

#ifndef VERSION
#define VERSION "unknown"
#endif

#define FLAG_FIRST_HEADER_TITLE 0x1
#define FLAG_BREAK_FRONT_PAGE 0x2
#define FLAG_NO_DATE_DISPLAY 0x4

#define FONT_B 0x1
#define FONT_I 0x2

#define MAX_LIST_DEPTH 16

#define YY_INPUT(buf, result, max_size) result = read_input(buf, max_size)
#define YY_USER_ACTION prev_char = last_char; last_char = yytext[yyleng - 1];

typedef enum {
	PRE_SH1,
	PRE_SH2,
	PRE_SH3,
	PRE_SH4,
	PRE_SH5,
	PRE_SH6,
	PRE_IP_BULLET,
	PRE_IP_DASH,
	PRE_IP_NUMBER,
	SUR_BI,
	SUR_B,
	SUR_I,
	SUR_M,
	SUR_M2,
	SUR_M3,
} MSTag;

void begin_block(void);
void begin_text(void);
void do_break(void);
void do_code(char *);
void do_fence(char *);
void do_link(char *, const char *);
void do_newline(void);
void do_pre(char *, MSTag);
void do_quote(void);
void do_rule(void);
void do_surround(char *, MSTag);
void end_code(void);
void end_line(void);
void end_lists(int);
void end_quote(void);
void hold_output(void);
int indent_width(const char *);
int parse_args(int, char **);
void print_author(void);
void print_code(char *, int);
void print_head(void);
void print_heading(char *, int);
void print_inline(const char *);
void print_item(const char *);
void print_styled(char *, int, int);
void print_text(const char *, bool);
void print_url(const char *);
const char *print_utf8(const char *);
int read_input(char *, int);
void release_output(void);
void set_font(int);
void trim_end(char *);
void usage(FILE *, char *);

bool first_header_parsed = false;

// Output state
bool at_line_start = true;  // Nothing is printed on the current output line yet
bool in_argument = false;   // Printing a quoted macro argument
bool need_para = false;     // The next text starts a new paragraph
int font = 0;
bool link_macro_defined = false;
FILE *held_output = NULL;   // The output while text is held back until the title

// Input state
char last_char = '\0';
char prev_char = '\0';
int line_indent = 0;
bool line_quoted = false;
bool in_quote = false;
int list_indents[MAX_LIST_DEPTH];
int list_depth = 0;
int heading_levels[6];
int heading_depth = 0;

// Current code block
char fence_char;
int fence_length;
int fence_indent;
bool fence_quoted;
%}

%option noyywrap
%option nounput
%option noinput

SPACE    [ \t]
INDENT   " "{0,3}
HEADING  {SPACE}+[^ \t\n][^\n]*
FENCE    "```""`"*[^`\n]*|"~~~"[^\n]*
RULE     ("*"{SPACE}*){3,}|("-"{SPACE}*){3,}|("_"{SPACE}*){3,}
ALNUM    [a-zA-Z0-9]
LETTER   {ALNUM}|[\xC3-\xDF][\x80-\xBF]|[\xE3-\xED][\x80-\xBF][\x80-\xBF]
ESCAPED  \\[^ \t\n]
GAP      \\?{SPACE}
WRAP     \\?\n{SPACE}*([^ \t\n#*+\-=>_`|~\[\]\\0-9]|[0-9]+[^ \t\n.)*_`\[\]\\0-9])

STAR     [^ \t\n*\\]|{ESCAPED}
STARS    {STAR}({GAP}*{STAR}|{WRAP})*
IN_BI    {STARS}
IN_B     ({STARS}|"*"{STARS}"*"|{STAR}"*"{STAR})({GAP}*({STARS}|"*"{STARS}"*")|{STAR}"*"{STAR}|{WRAP})*
IN_I     ({STARS}|"**"{STARS}"**")({GAP}*({STARS}|"**"{STARS}"**")|{WRAP})*

LINE     [^ \t\n_\\]|{ESCAPED}|"_"+{ALNUM}
LINES    {LINE}({GAP}*{LINE}|{WRAP})*
IN_BL    ({LINES}|"_"{LINES}"_")({GAP}*({LINES}|"_"{LINES}"_")|{WRAP})*
IN_IL    ({LINES}|"__"{LINES}"__")({GAP}*({LINES}|"__"{LINES}"__")|{WRAP})*

LABEL    ([^\n\[\]\\]|{ESCAPED}|{GAP}|{WRAP}|"["[^\n\[\]]*"]")*
URLCHAR  [^ \t\n()<>\\]|\\.
URL      ({URLCHAR}|"("({URLCHAR})*")")*|"<"[^\n<>]*">"
TITLE    {SPACE}+("\""[^\n"]*"\""|"'"[^\n']*"'"|"("[^\n)]*")")
LINK     "!"?"["{LABEL}"]("{SPACE}*({URL}){TITLE}?{SPACE}*")"

%x CODEBLOCK
%s INLINE
%%
<INITIAL>{
    ^{SPACE}*({FENCE})\n            { do_fence(yytext); }
    ^{SPACE}*\n                     { begin_block(); need_para = true; do_newline(); }
    ^{SPACE}+                       { line_indent += indent_width(yytext); }
    ^{INDENT}">"" "?                { do_quote(); }
    ^{INDENT}"#"{HEADING}           { do_pre(yytext, PRE_SH1); }
    ^{INDENT}"##"{HEADING}          { do_pre(yytext, PRE_SH2); }
    ^{INDENT}"###"{HEADING}         { do_pre(yytext, PRE_SH3); }
    ^{INDENT}"####"{HEADING}        { do_pre(yytext, PRE_SH4); }
    ^{INDENT}"#####"{HEADING}       { do_pre(yytext, PRE_SH5); }
    ^{INDENT}"######"{HEADING}      { do_pre(yytext, PRE_SH6); }
    ^{INDENT}({RULE})/\n            { do_rule(); }
    ^{SPACE}*[*+]{SPACE}+           { do_pre(yytext, PRE_IP_BULLET); }
    ^{SPACE}*"-"{SPACE}+            { do_pre(yytext, PRE_IP_DASH); }
    ^{SPACE}*[0-9]{1,9}[.)]{SPACE}+ { do_pre(yytext, PRE_IP_NUMBER); }
}

<CODEBLOCK>[^\n]*\n                  { do_code(yytext); }

{LINK}/[ \t\n]                       { do_link(yytext, ""); }
{LINK}                               { do_link(yytext, "\\c"); }
"***"{IN_BI}"***"                    { do_surround(yytext, SUR_BI); }
"**"{IN_B}"**"                       { do_surround(yytext, SUR_B); }
"*"{IN_I}"*"                         { do_surround(yytext, SUR_I); }
"___"{LINES}"___"                    { do_surround(yytext, SUR_BI); }
"__"{IN_BL}"__"                      { do_surround(yytext, SUR_B); }
"_"{IN_IL}"_"                        { do_surround(yytext, SUR_I); }
"_"+{LINES}"_"+{ALNUM}               { yyless(1); last_char = '_'; print_text("_", false); }
"`"([^\n`]|{WRAP})+"`"               { do_surround(yytext, SUR_M); }
"``"("`"?([^\n`]|{WRAP}))+"``"       { do_surround(yytext, SUR_M2); }
"```"("`"{0,2}([^\n`]|{WRAP}))+"```" { do_surround(yytext, SUR_M3); }
"<"[a-zA-Z/!][^\n<>]*">"             { print_text(yytext, false); }
{ALNUM}+"://"[^ \t\n<>()\[\]*`"|\\]+ { print_text(yytext, false); }
({LETTER})+("_"+({LETTER})+)*        { print_text(yytext, false); }
[\x80-\xFF]+                         { print_text(yytext, false); }
\\[[:punct:]]                        { print_text(&yytext[1], false); }
(\\|" "" "+)\n/[^\n]                 { do_break(); }
{SPACE}*\n                           { do_newline(); }
{SPACE}+                             { print_text(" ", false); }
.                                    { print_text(yytext, false); }
%%

// Must be called before anything that can't be a lazy continuation of a quote
void begin_block(void) {
	if (in_quote && !line_quoted) {
		end_quote();
	}
}

// Must be called before printing text, starts a paragraph if there is none
void begin_text(void) {
	if (need_para) {
		need_para = false;
		end_lists(line_indent - 1);
		end_line();
		PRINT_OUTPUT(list_depth > 0 ? ".IP\n" : ".PP\n");
	}
}

void do_break(void) {
	if (!in_argument && !need_para) {
		end_line();
		PRINT_OUTPUT(".br\n");
	}
	do_newline();
}

void do_code(char *text) {
	if (fence_quoted) {
		text += strspn(text, " ");
		if (*text != '>') {
			// The quote ended without closing the block
			end_code();
			yyless(0);
			return;
		}
		text += text[1] == ' ' ? 2 : 1;
	}

	char *fence = text + strspn(text, " \t");
	int length = 0;
	while (fence[length] == fence_char) {
		length++;
	}
	if (length >= fence_length && fence[length + strspn(&fence[length], " \t")] == '\n') {
		end_code();
		return;
	}

	for (int i = 0; i < fence_indent && *text == ' '; i++) {
		text++;
	}
	text[strlen(text) - 1] = '\0';
	print_text(text, true);
	PRINT_OUTPUT("\n");
	at_line_start = true;
}

void do_fence(char *text) {
	begin_block();
	fence_indent = line_indent + indent_width(text);
	text += strspn(text, " \t");
	fence_char = *text;
	fence_length = 0;
	while (text[fence_length] == fence_char) {
		fence_length++;
	}
	fence_quoted = line_quoted;

	end_lists(fence_indent - 1);
	end_line();
	PRINT_OUTPUT(".IP\n.DS L\n.ft CR\n");
	need_para = false;
	BEGIN(CODEBLOCK);
}

void do_link(char *text, const char *affix) {
	char *text_start = strchr(text, '[') + 1;
	char *text_end = text_start;
	for (int depth = 0; depth > 0 || *text_end != ']'; text_end++) {
		switch (*text_end) {
			case '\\': text_end++; break;
			case '[':  depth++;    break;
			case ']':  depth--;    break;
		}
	}
	*text_end = '\0';

	char *url_start = text_end + 2 + strspn(text_end + 2, " \t");
	char *url_end = url_start;
	if (*url_start == '<') {
		url_start++;
		url_end = strchr(url_start, '>');
	} else {
		for (int depth = 0; !strchr(" \t", *url_end) && (depth > 0 || *url_end != ')'); url_end++) {
			switch (*url_end) {
				case '\\': url_end++; break;
				case '(':  depth++;   break;
				case ')':  depth--;   break;
			}
		}
	}
	*url_end = '\0';

	if (*text_start == '\0') {
		print_text(url_start, false);
		return;
	}
	// Links can't be nested, and links to headings have no target in the output
	if (in_argument || *url_start == '\0' || *url_start == '#') {
		print_inline(text_start);
		return;
	}

	begin_text();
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
	print_url(url_start);
	PRINT_OUTPUT("\" \"");
	in_argument = true;
	at_line_start = true;
	print_inline(text_start);
	in_argument = false;
	PRINT_OUTPUT("\" \"%s\"\n", affix);
	at_line_start = true;
}

void do_newline(void) {
	if (in_argument) {
		print_text(" ", false);
	} else {
		end_line();
	}
	line_indent = 0;
	line_quoted = false;
}

void do_pre(char *text, MSTag type) {
	switch (type) {
		case PRE_SH1:       print_heading(text, 1);          break;
		case PRE_SH2:       print_heading(text, 2);          break;
		case PRE_SH3:       print_heading(text, 3);          break;
		case PRE_SH4:       print_heading(text, 4);          break;
		case PRE_SH5:       print_heading(text, 5);          break;
		case PRE_SH6:       print_heading(text, 6);          break;
		case PRE_IP_BULLET: print_item("\\(bu");             break;
		case PRE_IP_DASH:   print_item("-");                 break;
		case PRE_IP_NUMBER: print_item(strtok(text, " \t")); break;
		default:                                             break;
	}
}

void do_quote(void) {
	line_quoted = true;
	yy_set_bol(1);
	if (!in_quote) {
		end_lists(-1);
		end_line();
		// QS is undefined until another paragraph macro is called
		PRINT_OUTPUT(".RT\n.QS\n");
		in_quote = true;
		need_para = true;
	}
}

void do_rule(void) {
	begin_block();
	end_lists(-1);
	end_line();
	PRINT_OUTPUT(".LP\n\\l'\\n(.lu-\\n(.iu'\n");
	need_para = true;
}

void do_surround(char *text, MSTag type) {
	// Underscores inside of a word are not emphasis
	if (*text == '_' && isalnum((unsigned char)prev_char)) {
		yyless(1);
		last_char = '_';
		print_text("_", false);
		return;
	}
	switch (type) {
		case SUR_BI: print_styled(text, 3, FONT_B | FONT_I); break;
		case SUR_B:  print_styled(text, 2, FONT_B);          break;
		case SUR_I:  print_styled(text, 1, FONT_I);          break;
		case SUR_M:  print_code(text, 1);                    break;
		case SUR_M2: print_code(text, 2);                    break;
		case SUR_M3: print_code(text, 3);                    break;
		default:                                             break;
	}
}

void end_code(void) {
	PRINT_OUTPUT(".ft\n.DE\n");
	need_para = true;
	line_indent = 0;
	line_quoted = false;
	BEGIN(INITIAL);
}

void end_line(void) {
	if (!at_line_start) {
		PRINT_OUTPUT("\n");
		at_line_start = true;
	}
}

// Leave all lists with markers indented by more than the given width
void end_lists(int indent) {
	while (list_depth > 0 && list_indents[list_depth - 1] > indent) {
		list_depth--;
		if (list_depth > 0) {
			end_line();
			PRINT_OUTPUT(".RE\n");
		}
	}
}

void end_quote(void) {
	end_lists(-1);
	end_line();
	PRINT_OUTPUT(".QE\n");
	in_quote = false;
	need_para = true;
}

// Hold back all output, so that a title can be printed before it
void hold_output(void) {
	held_output = args.output;
	args.output = tmpfile();
	if (!args.output) {
		fprintf(stderr, "Error: Can't create a temporary file\n");
		exit(EXIT_FAILURE);
	}
}

int indent_width(const char *text) {
	int width = 0;
	for (; *text == ' ' || *text == '\t'; text++) {
		width += *text == '\t' ? 4 - width % 4 : 1;
	}
	return width;
}

int parse_args(int argc, char **argv) {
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
			default: usage(stderr, argv[0]);                 return 0;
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

void print_author(void) {
	if (args.author) {
		PRINT_OUTPUT(".AU\n");
		print_text(args.author, false);
		end_line();
	}
}

void print_code(char *text, int count) {
	size_t len = strlen(text) - count;
	text[len] = '\0';
	text += count;
	len -= count;
	if (len > 2 && text[0] == ' ' && text[len - 1] == ' ') {
		text[len - 1] = '\0';
		text++;
	}
	begin_text();
	PRINT_OUTPUT("\\f(CR");
	at_line_start = false;
	print_text(text, true);
	set_font(font);
}

void print_head(void) {
	PRINT_OUTPUT(".if !F CR .ftr CR R\n");
	if (args.flags & FLAG_BREAK_FRONT_PAGE) {
		PRINT_OUTPUT(".RP no\n");
	}
	if (args.flags & FLAG_NO_DATE_DISPLAY) {
		PRINT_OUTPUT(".ND \"\"\n");
	}
	if (args.title) {
		PRINT_OUTPUT(".TL\n");
		print_text(args.title, false);
		end_line();
		print_author();
	} else if (args.author && !(args.flags & FLAG_FIRST_HEADER_TITLE)) {
		// AU is only allowed after TL
		PRINT_OUTPUT(".TL\n");
		print_author();
	}
	need_para = true;
}

void print_heading(char *text, int level) {
	begin_block();
	end_lists(-1);
	end_line();
	need_para = false;

	// Remove the optional closing sequence
	text += strspn(text, " ") + level;
	text += strspn(text, " \t");
	trim_end(text);
	char *end = text + strlen(text);
	while (end > text && end[-1] == '#') {
		end--;
	}
	if (end > text && isblank((unsigned char)end[-1])) {
		*end = '\0';
		trim_end(text);
	}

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
	font = FONT_B;
	print_inline(text);
	font = 0;
	end_line();
	if (is_title) {
		print_author();
		args.output = held_text;
		link_macro_defined |= held_macro;
		release_output();
	}
	need_para = true;
}

// Scan text for inline markup only, may be called from within a rule
void print_inline(const char *text) {
	YY_BUFFER_STATE buffer = YY_CURRENT_BUFFER;
	int state = YY_START;
	char last = last_char;

	yy_scan_string(text);
	BEGIN(INLINE);
	last_char = '\0';
	yylex();
	yy_delete_buffer(YY_CURRENT_BUFFER);

	yy_switch_to_buffer(buffer);
	BEGIN(state);
	last_char = last;
}

void print_item(const char *mark) {
	int indent = line_indent + indent_width(yytext);

	// Only a list starting at 1 can interrupt a paragraph
	if (isdigit((unsigned char)*mark) && !need_para && list_depth == 0 && atoi(mark) != 1) {
		print_text(mark, false);
		print_text(" ", false);
		return;
	}

	begin_block();
	end_lists(indent);
	end_line();
	if (list_depth == 0 || (indent > list_indents[list_depth - 1] + 1 && list_depth < MAX_LIST_DEPTH)) {
		if (list_depth > 0) {
			PRINT_OUTPUT(".RS\n");
		}
		list_indents[list_depth++] = indent;
	}
	PRINT_OUTPUT(".IP %s\n", mark);
	need_para = false;
	line_indent = indent + yyleng - strspn(yytext, " \t");
	yy_set_bol(1);
}

void print_styled(char *text, int count, int style) {
	int outer = font;
	begin_text();
	set_font(font | style);
	print_inline(strip_surround(text, count));
	set_font(outer);
}

// Print text so that it can't be interpreted by roff
void print_text(const char *text, bool code) {
	if (*text) {
		begin_text();
	}
	while (*text) {
		unsigned char c = *text;
		if (c >= 0x80) {
			text = print_utf8(text);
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

void print_url(const char *url) {
	for (; *url; url++) {
		if (*url == '\\' && ispunct((unsigned char)url[1])) {
			url++;
		}
		unsigned char c = *url;
		if (isalnum(c) || strchr("!#$%&*+,-./:;=?@[]_", c)) {
			PRINT_OUTPUT("%c", c);
		} else {
			PRINT_OUTPUT("%%%02X", c);
		}
	}
}

// Print one non-ASCII character as a groff escape, returns the next character
const char *print_utf8(const char *text) {
	const unsigned char *s = (const unsigned char *)text;
	int len = s[0] >= 0xF0 ? 4 : s[0] >= 0xE0 ? 3 : 2;
	unsigned int code = s[0] & (0xFF >> (len + 1));
	bool valid = s[0] >= 0xC2 && s[0] <= 0xF4;
	for (int i = 1; valid && i < len; i++) {
		valid = (s[i] & 0xC0) == 0x80;
		code = code << 6 | (s[i] & 0x3F);
	}
	if (!valid) {
		// Not UTF-8, assume Latin-1
		len = 1;
		code = s[0];
	}
	PRINT_OUTPUT("\\[u%04X]", code);
	return text + len;
}

// Read input without byte order mark and control characters, and with a
// newline at the end
int read_input(char *buf, int size) {
	static bool started = false;
	static int last = '\n';
	int c, len = 0;
	while (len < size && (c = getc(yyin)) != EOF) {
		if (c >= ' ' || c == '\n' || c == '\t') {
			buf[len++] = last = c;
		}
	}
	if (!started && len >= 3 && memcmp(buf, "\xEF\xBB\xBF", 3) == 0) {
		len -= 3;
		memmove(buf, &buf[3], len);
	}
	started = true;
	if (len == 0 && last != '\n') {
		buf[len++] = last = '\n';
	}
	return len;
}

// Print the text that was held back and stop holding back output
void release_output(void) {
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

void set_font(int style) {
	font = style;
	switch (style) {
		case FONT_B | FONT_I: PRINT_OUTPUT("\\f(BI"); break;
		case FONT_B:          PRINT_OUTPUT("\\fB");   break;
		case FONT_I:          PRINT_OUTPUT("\\fI");   break;
		default:              PRINT_OUTPUT("\\fR");   break;
	}
	at_line_start = false;
}

void trim_end(char *text) {
	size_t len = strlen(text);
	while (len > 0 && isblank((unsigned char)text[len - 1])) {
		text[--len] = '\0';
	}
}

void usage(FILE *stream, char *argv0) {
	fprintf(stream, "Usage: %s [-bhnT] [-t title] [-a author] [-o outputfile] [inputfile]\n", argv0);
}

int main(int argc, char *argv[]) {
	int status = EXIT_SUCCESS;
	args.input = stdin;
	args.output = stdout;
	args.flags = 0;

	if (!parse_args(argc, argv)) {
		return EXIT_FAILURE;
	}

	print_head();
	if (args.flags & FLAG_FIRST_HEADER_TITLE && !args.title) {
		hold_output();
	}
	yyin = args.input;
	yylex();
	if (YY_START == CODEBLOCK) {
		end_code();
	}
	yylex_destroy();
	if (in_quote) {
		end_quote();
	}
	end_line();
	if (held_output) {
		release_output();
	}
	if (args.author && !args.title && args.flags & FLAG_FIRST_HEADER_TITLE && !first_header_parsed) {
		fprintf(stderr, "Warning: No heading found for the title, the author is not printed\n");
	}

	if (ferror(args.input)) {
		fprintf(stderr, "Error: Can't read input\n");
		status = EXIT_FAILURE;
	}
	if (args.input != stdin) {
		fclose(args.input);
	}
	if (fflush(args.output) != 0 || ferror(args.output) || fclose(args.output) != 0) {
		fprintf(stderr, "Error: Can't write output\n");
		status = EXIT_FAILURE;
	}
	return status;
}

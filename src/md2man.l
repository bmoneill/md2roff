%{
#include <getopt.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "util.h"

#ifndef VERSION
#define VERSION "unknown"
#endif

typedef enum {
	PRE_SH1,
	PRE_SH2,
	PRE_SH3,
	PRE_SH4,
	PRE_SH5,
	PRE_IP,
	SUR_BI,
	SUR_B,
	SUR_I,
	SUR_M
} ManTag;

void do_link(char *);
void do_pre(char *, ManTag);
void do_surround(char *, ManTag);
int parse_args(int, char **);
void print_head(void);
void usage(FILE *, char *);
%}

%option noyywrap
%option yylineno
%option no
STRING [a-zA-Z0-9!@#$%^&\:(),.?/\\\-<>|\{\}\[\]\"\'* \t]
%x CODEBLOCK
%%
"```"[^\n]*\n    {
    if (!codeblock.active) {
        codeblock.length = 0;
        codeblock.active = true;
        codeblock.buffer[0] = '\0';
        BEGIN(CODEBLOCK);
    }
}

<CODEBLOCK>{
    "```"[^\n]*\n   {
        // End of code block
        BEGIN(INITIAL);
        codeblock.buffer[codeblock.length] = '\0';
        fprintf(args.output, ".RS\n.ft CR\n.nf\n.eo\n%s\n.ec\n.fi\n.ft R\n.RE", codeblock.buffer);
        codeblock.active = false;
    }
    ^([^\n]*\n) {
        if (codeblock.length + yyleng < sizeof(codeblock.buffer) - 1) {
            memcpy(codeblock.buffer + codeblock.length, yytext, yyleng);
            codeblock.length += yyleng;
        }
    }
    . {
        if (codeblock.length + yyleng < sizeof(codeblock.buffer) - 1) {
            memcpy(codeblock.buffer + codeblock.length, yytext, yyleng);
            codeblock.length += yyleng;
        }
    }
}
"["{STRING}+"]("{STRING}+")" { do_link(yytext); }
"# "{STRING}+"\n"            { do_pre(yytext, PRE_SH1); }
"## "{STRING}+"\n"           { do_pre(yytext, PRE_SH2); }
"### "{STRING}+"\n"          { do_pre(yytext, PRE_SH3); }
"#### "{STRING}+"\n"         { do_pre(yytext, PRE_SH4); }
"##### "{STRING}+"\n"        { do_pre(yytext, PRE_SH5); }
"\n* "                       { do_pre(yytext, PRE_IP); }
"\n- "                       { do_pre(yytext, PRE_IP); }
"***"{STRING}+"***"          { do_surround(yytext, SUR_BI); }
"**"{STRING}+"**"            { do_surround(yytext, SUR_B); }
"*"{STRING}+"*"              { do_surround(yytext, SUR_I); }
"__"{STRING}+"__"            { do_surround(yytext, SUR_B); }
"`"{STRING}+"`"              { do_surround(yytext, SUR_M); }
"."                          { PRINT_OUTPUT("\\."); }
%%

void do_link(char *text) {
    char *text_start = text + 1;
    char *text_end = strchr(text_start, ']');
    *text_end = '\0';
    fprintf(args.output, "%s", text_start);
}

void do_pre(char *text, ManTag type) {
	switch (type) {
		case PRE_SH1: PRINT_OUTPUT("\n.TH %s\n", strip_whitespace(&text[2])); break;
		case PRE_SH2: PRINT_OUTPUT("\n.SH %s\n", strip_whitespace(&text[3])); break;
		case PRE_SH3: PRINT_OUTPUT("\n.SH %s\n", strip_whitespace(&text[4])); break;
		case PRE_SH4: PRINT_OUTPUT("\n.SH %s\n", strip_whitespace(&text[5])); break;
		case PRE_SH5: PRINT_OUTPUT("\n.SH %s\n", strip_whitespace(&text[6])); break;
		case PRE_IP:  PRINT_OUTPUT("\n.TP\n");                                break;
	}
}

void do_surround(char *text, ManTag type) {
	switch (type) {
		case SUR_BI: PRINT_OUTPUT("\\fB%s\\fP", strip_surround(text, 3)); break;
		case SUR_B:  PRINT_OUTPUT("\\fB%s\\fP", strip_surround(text, 2)); break;
		case SUR_I:  PRINT_OUTPUT("\\fI%s\\fP", strip_surround(text, 1)); break;
		case SUR_M:  PRINT_OUTPUT("\\fB%s\\fP", strip_surround(text, 1)); break;
	}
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
		args.output = open_file(output, "w");
	}
	return 1;
}

void print_head() {
	if (args.title) {
		PRINT_OUTPUT(".TH %s\n", args.title);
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

	print_head();
	yyin = args.input;
	yylex();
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

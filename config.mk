# dist records the version in .version, for building outside of git
VERSION := $(shell cat .version 2>/dev/null || \
	git describe --tags --always 2>/dev/null || echo unknown)

PREFIX    ?= /usr/local
MANPREFIX ?= $(PREFIX)/share/man

# CC and LEX default to make's own cc and lex
CPPFLAGS ?=
CFLAGS   ?= -pedantic -Wall -Wextra -O2
LDFLAGS  ?= -s
LIBS     ?=

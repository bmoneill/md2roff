include config.mk

TARGS = md2ms md2man md2roff
MAN = doc/md2ms.1 doc/md2man.1 doc/md2roff.1
SRC = src/markdown.l src/output.h src/main.c src/md2ms.c src/md2man.c \
	src/md2roff.c src/util.c src/util.h

# md2ms and md2man share the Markdown parser and differ only in their output
PARSER_OBJ = src/markdown_lex.yy.o src/main.o src/util.o
MD2MS_OBJ = src/md2ms.o $(PARSER_OBJ)
MD2MAN_OBJ = src/md2man.o $(PARSER_OBJ)
MD2ROFF_OBJ = src/md2roff.o
OBJ = src/md2ms.o src/md2man.o src/md2roff.o $(PARSER_OBJ)

DIST = md2roff-$(VERSION)
EXAMPLES_DIR = examples

# Needed by the sources, so kept when CFLAGS or CPPFLAGS are overridden
COMPILE = $(CC) -std=gnu99 -DVERSION='"$(VERSION)"' $(CPPFLAGS) $(CFLAGS)

all: $(TARGS)

md2ms: $(MD2MS_OBJ)
	$(CC) $(LDFLAGS) -o $@ $(MD2MS_OBJ) $(LIBS)

md2man: $(MD2MAN_OBJ)
	$(CC) $(LDFLAGS) -o $@ $(MD2MAN_OBJ) $(LIBS)

md2roff: $(MD2ROFF_OBJ)
	$(CC) $(LDFLAGS) -o $@ $(MD2ROFF_OBJ) $(LIBS)

src/markdown_lex.yy.c: src/markdown.l
	$(LEX) -o $@ src/markdown.l

$(OBJ): %.o: %.c src/output.h src/util.h
	$(COMPILE) -o $@ -c $<

gen-examples: all
	sed "/\.svg/d" README.md | ./md2man > "$(EXAMPLES_DIR)"/README.1
	sed "/\.svg/d" README.md | ./md2ms -nT > "$(EXAMPLES_DIR)"/README.ms
	groff -ms -Tpdf "$(EXAMPLES_DIR)"/README.ms > "$(EXAMPLES_DIR)"/README.pdf
	rm -f "$(EXAMPLES_DIR)"/README.ms

clean:
	rm -f $(TARGS) src/*lex.yy.c src/*.o

dist:
	rm -rf $(DIST)
	mkdir -p $(DIST)/src
	cp -R bench doc examples test $(DIST)
	cp $(SRC) $(DIST)/src
	cp config.mk LICENSE Makefile README.md $(DIST)
	echo '$(VERSION)' > $(DIST)/.version
	COPYFILE_DISABLE=1 tar -czf $(DIST).tar.gz $(DIST)
	rm -rf $(DIST)

install: all
	install -d "$(DESTDIR)$(PREFIX)/bin" "$(DESTDIR)$(MANPREFIX)/man1"
	install -m 755 $(TARGS) "$(DESTDIR)$(PREFIX)/bin"
	install -m 644 $(MAN) "$(DESTDIR)$(MANPREFIX)/man1"

bench: md2man
	./bench/bench.sh

check-examples:
	./test/check-examples.sh

test: all
	MD2MS="$(CURDIR)/md2ms" MD2MAN="$(CURDIR)/md2man" \
		MD2ROFF="$(CURDIR)/md2roff" ./test/test.sh

uninstall:
	rm -f "$(DESTDIR)$(PREFIX)/bin/md2roff" \
		"$(DESTDIR)$(PREFIX)/bin/md2ms" \
		"$(DESTDIR)$(PREFIX)/bin/md2man" \
		"$(DESTDIR)$(MANPREFIX)/man1/md2roff.1" \
		"$(DESTDIR)$(MANPREFIX)/man1/md2ms.1" \
		"$(DESTDIR)$(MANPREFIX)/man1/md2man.1"

.PHONY: all bench check-examples clean dist gen-examples install test uninstall

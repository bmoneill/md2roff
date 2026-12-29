include config.mk

TARGS = md2ms md2man md2roff
MAN = doc/md2ms.1 doc/md2man.1 doc/md2roff.1

MD2MS_OBJ = src/md2ms_lex.yy.o src/util.o
MD2MAN_OBJ = src/md2man_lex.yy.o src/util.o
MD2ROFF_OBJ = src/md2roff.o
OBJ = src/md2ms_lex.yy.o src/md2man_lex.yy.o src/md2roff.o src/util.o

# Needed by the sources, so kept when CFLAGS or CPPFLAGS are overridden
COMPILE = $(CC) -std=gnu99 -DVERSION='"$(VERSION)"' $(CPPFLAGS) $(CFLAGS)

all: $(TARGS)

md2ms: $(MD2MS_OBJ)
	$(CC) $(LDFLAGS) -o $@ $(MD2MS_OBJ) $(LIBS)

md2man: $(MD2MAN_OBJ)
	$(CC) $(LDFLAGS) -o $@ $(MD2MAN_OBJ) $(LIBS)

md2roff: $(MD2ROFF_OBJ)
	$(CC) $(LDFLAGS) -o $@ $(MD2ROFF_OBJ) $(LIBS)

src/md2ms_lex.yy.c: src/md2ms.l
	$(LEX) -o $@ src/md2ms.l

src/md2man_lex.yy.c: src/md2man.l
	$(LEX) -o $@ src/md2man.l

$(OBJ): %.o: %.c src/util.h
	$(COMPILE) -o $@ -c $<

gen-examples: all
	sed "/\.svg/d" README.md | ./md2man > examples/README.1
	sed "/\.svg/d" README.md | ./md2ms -nT > examples/README.ms
	groff -ms -Tpdf examples/README.ms > examples/README.pdf
	rm -f examples/README.ms

clean:
	rm -f $(TARGS) src/*lex.yy.c src/*.o

dist:
	mkdir -p dist
	cp -r doc/ dist/doc
	cp -r src/ dist/src
	cp config.mk LICENSE Makefile README.md dist/
	tar -czf md2roff-$(VERSION).tar.gz -C dist .
	rm -rf dist/

install: md2ms md2man md2roff
	cp md2roff md2ms md2man $(PREFIX)/bin
	cp doc/md2ms.1 doc/md2man.1 doc/md2roff.1 $(DESTDIR)$(MANPREFIX)/man1
	chmod 755 $(DESTDIR)$(PREFIX)/bin/md2roff
	chmod 755 $(DESTDIR)$(PREFIX)/bin/md2ms
	chmod 755 $(DESTDIR)$(PREFIX)/bin/md2man
	chmod 644 $(DESTDIR)$(MANPREFIX)/man1/md2roff.1
	chmod 644 $(DESTDIR)$(MANPREFIX)/man1/md2ms.1
	chmod 644 $(DESTDIR)$(MANPREFIX)/man1/md2man.1

test: all
	MD2MS="$(CURDIR)/md2ms" MD2MAN="$(CURDIR)/md2man" \
		MD2ROFF="$(CURDIR)/md2roff" ./test/test.sh

uninstall:
	rm -f $(PREFIX)/bin/md2roff $(PREFIX)/bin/md2ms $(PREFIX)/bin/md2man \
		  $(MANPREFIX)/man1/md2roff.1 $(MANPREFIX)/man1/md2ms.1 \
		  $(MANPREFIX)/man1/md2man.1

.PHONY: all clean dist gen-examples install test uninstall

.if !F CR .ftr CR R
.PP
\fBa\fR middle \fBb\fR, \fIc\fR middle \fId\fR, \fBe\fR middle \fBf\fR, \fIg\fR middle \fIh\fR.
.PP
snake_case_words, a * b * c, 2 ** 3 ** 4, ** **, \fBinit\fR and foo_(bar)_ and \fIfoo_bar\fR.
.PP
\fBbold \f(BIboth\fB bold\fR, \fIitalic \f(BIboth\fI italic\fR, \f(BIboth\fR, \f(BIboth\fR and \fB2*3\fR.
.PP
\fBbold with \f(CRcode\fB in it\fR, \f(CRcode with a \(ga tick\fR and \f(CR*not italic*\fR.
.PP
\fBbold
over lines\fR, *unclosed, **unclosed, _unclosed and \(gaunclosed
.IP -
Files named *.c
.IP -
Files named *.h
.NH 1
Heading with \f(BIitalic\fB, \f(CRcode\fB and \fBbold\fB text
.PP
Hard break
.br
with spaces
.br
and a backslash
.LP
\l'\n(.lu-\n(.iu'
.RT
.QS
.PP
Quote with \fItext\fR
on two lines
lazily continued
.IP 1.
Item
.QE
.PP
After the quote. <b class="a_b_c">HTML \fItext\fR</b> http://example.com/_a_/b
.LP
\l'\n(.lu-\n(.iu'
.PP
\(ti\(tiNo strikethrough\(ti\(ti and &amp;

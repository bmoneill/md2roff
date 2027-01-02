.if !F CR .ftr CR R
.NH 1
Shared parser
.RT
.QS
.PP
Quote
.QS
.PP
Nested quote
.QE
.QE
.RT
.QS
.PP
Another quote
.QE
.IP -
Item
.IP
.DS L
.ft CR
indented code
.ft
.DE
.PP
.de MDLINK
.ie d pdfhref .pdfhref W -D "\\$1" -A "\\$3" -- "\\$2"
.el \{\
.ie '\\$1'\\$2' \&\\$2\\$3
.el \&\\$2 (\\$1)\\$3
.\}
..
.MDLINK "http://example.com/a" "title" "\c"
, \c
.MDLINK "http://example.com/b" "parens" ""
and \c
.MDLINK "http://example.com/c[1]" "brackets" ""
<span title="*not italic*">
.PP
Files *.c and \fBbold\fR text, \[u201C]\fIquoted\fR\[u201D] and \f(CRtwo  spaces\fR.
.PP
Press the \(ga key.
.IP
.DS L
.ft CR
make
.ft
.DE
.PP
The last backslash is text\e
.PP
The end.

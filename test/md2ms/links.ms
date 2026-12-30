.if !F CR .ftr CR R
.NH 1
Heading with a \c
.de MDLINK
.ie d pdfhref .pdfhref W -D "\\$1" -A "\\$3" -- "\\$2"
.el \{\
.ie '\\$1'\\$2' \&\\$2\\$3
.el \&\\$2 (\\$1)\\$3
.\}
..
.MDLINK "http://example.com/heading" "link" "\c"
.PP
.MDLINK "http://example.com/1" "First" ""
and \c
.MDLINK "http://example.com/2" "second" "\c"
, (\c
.MDLINK "http://example.com/3" "third" "\c"
).
At the end of a line \c
.MDLINK "http://example.com/4" "fourth" ""
Next line, \fB\c
.MDLINK "http://example.com/5" "bold" "\c"
\fR and \c
.MDLINK "http://example.com/6" "\f(CRcode\fR" "\c"
\&.
.IP \(bu
.MDLINK "http://example.com/7" "Item" ""
.IP \(bu
Item with a \c
.MDLINK "http://example.com/8" "link" "\c"
\&.
.PP
.MDLINK "http://example.com/a_%28b%29_c" "Wrapped text" "\c"
, \c
.MDLINK "LICENSE" "relative" "\c"
, heading, http://example.com/9
and \c
.MDLINK "http://example.com/" "http://example.com/" "\c"
\&.
.PP
.MDLINK "image.png" "Image" ""
and \c
.MDLINK "http://example.com/badge" "Badge" ""
.PP
[not a link] (url) and [unclosed](url and a_b [text][reference]

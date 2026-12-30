.if !F CR .ftr CR R
.PP
\&.so secret.txt
\&'so secret.txt
\&.
\&...and "quotes" in C:\enew\etemp\e
.NH 1
\&.so secret.txt
.NH 2
C:\enew
.IP \(bu
\&.so secret.txt
.IP \(bu
\&'so secret.txt
.IP \(bu
\efBnot bold\efR and \en(.x and *(xx
.PP
\fI.so secret.txt\fR \fB'so secret.txt\fR \f(CR.so secret.txt\fR \f(CR\en\fR
.PP
\f(CR.so secret.txt\fR
.de MDLINK
.ie d pdfhref .pdfhref W -D "\\$1" -A "\\$3" -- "\\$2"
.el \{\
.ie '\\$1'\\$2' \&\\$2\\$3
.el \&\\$2 (\\$1)\\$3
.\}
..
.MDLINK ".so" "\&.so secret.txt" ""
\&.so secret.txt
.MDLINK "http://example.com/a%5Cb%22c%27d" "C:\enew \(dqx\(dq \(cqy\(cq" ""
\&'so secret.txt
.RT
.QS
.PP
\&.so secret.txt
.QE
.IP
.DS L
.ft CR
\&.so secret.txt
\&\(aqso secret.txt
\&.ft
\&.DE
C:\enew\etemp
.ft
.DE
.PP
Escapes: *text* _text_ \(gatext\(ga # [text](url) \e .
# Text

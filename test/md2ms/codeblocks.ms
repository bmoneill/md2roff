.if !F CR .ftr CR R
.IP
.DS L
.ft CR
Longer fences keep \(ga\(ga\(ga and \(ti\(ti\(ti
	Tab, "quotes", \(aqquotes\(aq, \(gaticks\(ga, \(titilde and \(hacaret

Text after a blank line
.ft
.DE
.IP -
Item
.IP
.DS L
.ft CR
printf("%s\en", text);
    indented();
.ft
.DE
.RT
.QS
.IP
.DS L
.ft CR
Quoted
.ft
.DE
.QE
.RT
.QS
.IP
.DS L
.ft CR
The quote ends before the block
.ft
.DE
.QE
.IP
.DS L
.ft CR
Unterminated
\(ga\(ga\(ganot a closing fence
  .last line without a newline
.ft
.DE

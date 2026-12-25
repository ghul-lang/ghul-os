# Prints the lines that a terminal would show after everything in the input was written to it. It leaves out the
# colors, and never scrolls lines away. It handles the control sequences that the shell's editor and the console
# write.
BEGIN { RS = "\001"; row = 1; column = 1; last = 1 }
{
    count = split($0, part, "\033")
    for (i = 1; i <= count; i++) {
        text = part[i]
        if (i > 1) {
            if (match(text, /^\[[?0-9;]*[A-Za-z]/)) {
                number = substr(text, 2, RLENGTH - 2); how = substr(text, RLENGTH, 1)
                text = substr(text, RLENGTH + 1)
                by = number == "" ? 1 : number + 0
                if (how == "A") row = row > by ? row - by : 1
                else if (how == "C") column += by
                else if (how == "D") column = column > by ? column - by : 1
                else if (how == "K" || how == "J") {
                    line[row] = substr(line[row], 1, column - 1)
                    if (how == "J") while (last > row) line[last--] = ""
                }
            } else text = substr(text, 2)
        }
        while (text != "") {
            at = match(text, /[\r\n\b]/)
            some = at ? substr(text, 1, at - 1) : text
            while (length(line[row]) < column - 1) line[row] = line[row] " "
            line[row] = substr(line[row], 1, column - 1) some substr(line[row], column + length(some))
            column += length(some)
            if (!at) break
            control = substr(text, at, 1); text = substr(text, at + 1)
            if (control == "\n") { row++; if (row > last) last = row }
            else if (control == "\r") column = 1
            else if (column > 1) column--
        }
    }
}
END { for (i = 1; i <= last; i++) { sub(/ +$/, "", line[i]); print line[i] } }

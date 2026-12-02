# Print evidence from the entire saved stream in one pass, keeping bounded output.
BEGIN { focus = tolower(ENVIRON["SSAK_FOCUS"]); limit = 12; width = 420 }

function excerpt(line, pos,    start) {
    if (length(line) <= width) return line
    start = pos > width / 2 ? int(pos - width / 2) : 1
    return (start > 1 ? "..." : "") substr(line, start, width) (start + width <= length(line) ? "..." : "")
}

function show(n, line, pos) {
    if (n > last) {
        print n ":" excerpt(line, pos)
        last = n
    }
}

{
    line = tolower($0)
    if (mode == "check") {
        pos = status != 0 ? match(line, /(^|[^a-z])(fail(ed|ure|ures)?|error|exception|panic|fatal|not ok)([^a-z]|$)|[a-z]+(error|exception):/) : 0
    } else {
        pos = index(line, focus)
    }
    if (pos) {
        hits++
        if (hits <= limit) {
            if (NR > 1) show(NR - 1, previous, 1)
            show(NR, $0, pos)
            through = NR + 1
        }
    }
    if (NR <= through) show(NR, $0, 1)
    previous = $0
    tail[NR % 6] = $0
}

END {
    if (mode == "check" || (mode == "search" && !hits)) {
        for (n = (NR > 6 ? NR - 5 : 1); n <= NR; n++) show(n, tail[n % 6], 1)
    }
    printf "lines %d; matching lines %d; use find or range on the saved log for more\n", NR, hits
}

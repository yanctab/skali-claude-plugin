#!/usr/bin/env bash
# command-code.sh
# Keeps the part of a Bash tool command that the shell runs, for hooks that
# look for a program being run. Source it; it defines a function and runs
# nothing.
#
#   command_code "<command>"
#
# Prints the command with:
#
#   - the lines of each heredoc left out, up to its end word
#   - the quote marks taken away, and in quoted text each character that
#     starts or ends a command (; & | ( ) { } < > ! a backquote and a line
#     break) made a space, so that a word in a --body, a commit message or a
#     grep pattern is never at the start of a command
#   - a comment left out
#
# What runs stays code: $( ) and backquotes inside double quotes, and the
# quoted text of eval and of a shell's -c (bash -c "gh pr list"), which is
# taken apart in the same way and printed on lines of its own. A heredoc's
# text is left out: commands written to a file or a script are not run by
# the shell.

command_code() {
    printf '%s' "$1" | awk '
        BEGIN {
            RS = "\001"; inert = ";&|(){}<>!`\n"; ends_word = ";&|()`\n"
            lead = "^[ \t]*(([A-Za-z_][A-Za-z0-9_]*=[^ \t]*|env|command|exec|builtin|time|sudo|if|then|do|else|elif|while|until|!)[ \t]+)*"
            run_eval = lead "eval[ \t]+$"
            run_shell = lead "([^ \t]*/)?(ba|z|k|da|a)?sh([ \t]+-[A-Za-z]+)*[ \t]+-[A-Za-z]*c[A-Za-z]*[ \t]+$"
        }
        { text = text $0 }
        END { printf "%s", code(text) }

        # the code in text; the names after the two spaces are local
        function code(text,    n, i, ch, top, mode, parens, tick, pending, ends, dashes, out, cw, nx, j, dash, word, c, pos, p, e, line, val) {
            n = length(text); top = 0; mode[0] = "c"; parens[0] = 0; tick[0] = 0
            pending = 0; out = ""; cw = ""
            for (i = 1; i <= n; i++) {
                ch = substr(text, i, 1)
                if (mode[top] == "s") {
                    if (ch == "\047") { top--; cw = cw "Q"; continue }
                    out = out (index(inert, ch) ? " " : ch); continue
                }
                if (mode[top] == "d") {
                    if (ch == "\\") { nx = substr(text, i + 1, 1); out = out (index(inert, nx) ? " " : nx); i++; continue }
                    if (ch == "\"") { top--; cw = cw "Q"; continue }
                    if (ch == "$" && substr(text, i + 1, 1) == "(") {
                        top++; mode[top] = "c"; parens[top] = 0; tick[top] = 0; out = out "$("; cw = ""; i++; continue
                    }
                    if (ch == "`") { top++; mode[top] = "c"; parens[top] = 0; tick[top] = 1; out = out "`"; cw = ""; continue }
                    out = out (index(inert, ch) ? " " : ch); continue
                }
                # code
                if ((ch == "\047" || ch == "\"") && (cw ~ run_eval || cw ~ run_shell)) {
                    # text that eval or the shell runs: take its value, and look into it
                    val = ""
                    if (ch == "\047") {
                        e = index(substr(text, i + 1), "\047")
                        val = e ? substr(text, i + 1, e - 1) : substr(text, i + 1)
                        i = e ? i + e : n
                    } else {
                        for (j = i + 1; j <= n; j++) {
                            c = substr(text, j, 1)
                            if (c == "\\" && index("\"\\$`", substr(text, j + 1, 1))) { val = val substr(text, j + 1, 1); j++; continue }
                            if (c == "\"") break
                            val = val c
                        }
                        i = j
                    }
                    out = out "\n" code(val) "\n"; cw = ""; continue
                }
                if (ch == "\\") { out = out substr(text, i, 2); cw = cw substr(text, i, 2); i++; continue }
                if (ch == "\047") { top++; mode[top] = "s"; continue }
                if (ch == "\"") { top++; mode[top] = "d"; continue }
                if (ch == "`" && tick[top]) { top--; out = out ch; cw = ""; continue }
                if (ch == "(") parens[top]++
                if (ch == ")") {
                    if (parens[top] == 0 && top > 0) { top--; out = out ch; cw = ""; continue }
                    parens[top]--
                }
                if (ch == "#" && (i == 1 || index(" \t\n;&|(", substr(text, i - 1, 1)))) {
                    while (i < n && substr(text, i + 1, 1) != "\n") i++
                    continue
                }
                if (ch == "<" && substr(text, i + 1, 1) == "<" && substr(text, i + 2, 1) != "<") {
                    j = i + 2; dash = 0
                    if (substr(text, j, 1) == "-") { dash = 1; j++ }
                    while (substr(text, j, 1) == " " || substr(text, j, 1) == "\t") j++
                    word = ""
                    while (j <= n && !index(" \t\n;&|<>()", substr(text, j, 1))) {
                        c = substr(text, j, 1); if (c != "\047" && c != "\"" && c != "\\") word = word c; j++
                    }
                    if (word != "") { pending++; ends[pending] = word; dashes[pending] = dash }
                    out = out "<< "; cw = cw "<< "; i = j - 1; continue
                }
                if (ch == "\n" && pending > 0) {
                    # the heredocs of this line: skip their lines, up to each end word
                    pos = i + 1
                    for (p = 1; p <= pending; p++) {
                        while (pos <= n) {
                            e = index(substr(text, pos), "\n")
                            line = e ? substr(text, pos, e - 1) : substr(text, pos)
                            pos = e ? pos + e : n + 1
                            if (dashes[p]) sub(/^\t+/, "", line)
                            if (line == ends[p]) break
                        }
                    }
                    pending = 0; out = out "\n"; cw = ""; i = pos - 1; continue
                }
                out = out ch
                cw = index(ends_word, ch) ? "" : cw ch
            }
            return out
        }'
}

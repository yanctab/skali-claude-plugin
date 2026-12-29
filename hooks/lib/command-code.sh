#!/usr/bin/env bash
# command-code.sh
# Keeps the part of a Bash tool command that the shell runs, for hooks that
# look for a program being run. Source it; it defines functions and runs
# nothing.
#
#   command_code "<command>" [words]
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
# taken apart in the same way and printed on lines of its own, also behind a
# program that runs another (timeout 5 bash -c "…"). A heredoc's text is left
# out: commands written to a file or a script are not run by the shell. That
# of a shell that reads its commands from it (bash <<E, sh -s <<E) is code.
# A command that pipes text into a shell, or gives it a here-string
# (echo … | bash, bash <<< …), may run any of its words: its whole text is
# printed after the code too, with the quotes opened up.
#
# With "words", quoted text also stays one word: each blank in it, and each
# separator, is made a _ instead.
#
#   simple_commands "<code>"
#
# Prints each simple command of the code that command_code gave, on a line of
# its own: split at ; & | ( ) a { on its own, a backquote and a line break. A $( ) or
# backquotes are printed before the command they are in, which has a _ in
# their place, so that its later words stay with it. The & of a redirection
# (2>&1) does not split.
#
#   runs_of "<command>" "<regex>"
#
# Prints each simple command of the command that runs <regex>, such as
# 'git[[:space:]]+merge', also behind VAR=value, keywords such as if and
# eval, and programs that run another one, such as env, sudo and xargs.

command_code() {
    printf '%s' "$1" | awk -v words="${2:-}" '
        BEGIN {
            RS = "\001"; inert = ";&|(){}<>!`\n"; ends_word = ";&|()`\n"
            lead = "^[ \t]*(([A-Za-z_][A-Za-z0-9_]*=[^ \t]*|env|command|exec|builtin|time|sudo|if|then|do|else|elif|while|until|!)[ \t]+)*"
            # a program that runs the one after it, with its own words: timeout 5 bash
            runner = "(([^ \t]*/)?(nohup|nice|timeout|xargs|stdbuf|setsid|flock|doas|find)([ \t]+[^ \t]+)*[ \t]+)?"
            shell = runner "([^ \t]*/)?(ba|z|k|da|a)?sh([ \t]+-[A-Za-z]+)*"
            run_eval = lead "eval[ \t]+$"
            run_shell = lead shell "[ \t]+-[A-Za-z]*c[A-Za-z]*[ \t]+$"
            # a shell that reads its commands from its input, here from a heredoc
            reads_code = lead shell "[ \t]*$"
            # a shell that reads text from a pipe or a here-string: that text may be
            # anything, so the words of the whole command are taken as code too
            feeds = "(([A-Za-z_][A-Za-z0-9_]*=[^ \t]*|env|command|exec|sudo|doas|nohup|nice|stdbuf|setsid)([ \t]+-[^ \t]+)*[ \t]+|timeout([ \t]+-[^ \t]+)*[ \t]+[^ \t]+[ \t]+)*"
            stdin_shell = feeds "([^ \t]*/)?(ba|z|k|da|a)?sh([ \t]+-[A-Za-bd-z]+)*[ \t]*"
            into_shell = "((^|[^|])[|][ \t]*" stdin_shell "($|[;&|)\n])|(^|[;&|(\n])[ \t]*" stdin_shell "<<<)"
        }
        { text = text $0 }
        END {
            out = code(text)
            if (out ~ into_shell) { loose = text; gsub(/[\047"]/, "\n", loose); out = out "\n" loose }
            printf "%s", out
        }

        # what is left of a character of quoted text
        function quoted(c) {
            if (words != "" && (c == " " || c == "\t" || index(inert, c))) return "_"
            return index(inert, c) ? " " : c
        }

        # the code in text; the names after the two spaces are local
        function code(text,    n, i, ch, top, mode, parens, tick, pending, ends, dashes, runs, out, cw, nx, j, dash, word, c, pos, p, e, line, val) {
            n = length(text); top = 0; mode[0] = "c"; parens[0] = 0; tick[0] = 0
            pending = 0; out = ""; cw = ""
            for (i = 1; i <= n; i++) {
                ch = substr(text, i, 1)
                if (mode[top] == "s") {
                    if (ch == "\047") { top--; cw = cw "Q"; continue }
                    out = out quoted(ch); continue
                }
                if (mode[top] == "e") {
                    # $\047...\047, in which a backslash keeps a quote from ending it
                    if (ch == "\\") { out = out quoted(substr(text, i + 1, 1)); i++; continue }
                    if (ch == "\047") { top--; cw = cw "Q"; continue }
                    out = out quoted(ch); continue
                }
                if (mode[top] == "d") {
                    if (ch == "\\") { nx = substr(text, i + 1, 1); out = out quoted(nx); i++; continue }
                    if (ch == "\"") { top--; cw = cw "Q"; continue }
                    if (ch == "$" && substr(text, i + 1, 1) == "(") {
                        top++; mode[top] = "c"; parens[top] = 0; tick[top] = 0; out = out "$("; cw = ""; i++; continue
                    }
                    if (ch == "`") { top++; mode[top] = "c"; parens[top] = 0; tick[top] = 1; out = out "`"; cw = ""; continue }
                    out = out quoted(ch); continue
                }
                # code
                if (ch == "$" && substr(text, i + 1, 1) == "$") { out = out "$$"; cw = cw "$$"; i++; continue }
                if (ch == "$" && substr(text, i + 1, 1) == "\047") { top++; mode[top] = "e"; i++; continue }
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
                if (substr(text, i, 3) == "<<<") { out = out "<<<"; cw = cw "<<<"; i += 2; continue }
                if (ch == "<" && substr(text, i + 1, 1) == "<" && substr(text, i + 2, 1) != "<") {
                    j = i + 2; dash = 0
                    if (substr(text, j, 1) == "-") { dash = 1; j++ }
                    while (substr(text, j, 1) == " " || substr(text, j, 1) == "\t") j++
                    word = ""
                    while (j <= n && !index(" \t\n;&|<>()", substr(text, j, 1))) {
                        c = substr(text, j, 1); if (c != "\047" && c != "\"" && c != "\\") word = word c; j++
                    }
                    # a number is the shift in $((1<<4)), not an end word
                    if (word != "" && word !~ /^[0-9]+$/) {
                        pending++; ends[pending] = word; dashes[pending] = dash; runs[pending] = (cw ~ reads_code)
                    }
                    out = out "<< "; cw = cw "<< "; i = j - 1; continue
                }
                if (ch == "\n" && pending > 0) {
                    # the heredocs of this line: skip their lines, up to each end word,
                    # and look into those that a shell reads as its commands
                    pos = i + 1
                    for (p = 1; p <= pending; p++) {
                        val = ""
                        while (pos <= n) {
                            e = index(substr(text, pos), "\n")
                            line = e ? substr(text, pos, e - 1) : substr(text, pos)
                            pos = e ? pos + e : n + 1
                            if (dashes[p]) sub(/^\t+/, "", line)
                            if (line == ends[p]) break
                            val = val line "\n"
                        }
                        if (runs[p]) out = out "\n" code(val)
                    }
                    pending = 0; out = out "\n"; cw = ""; i = pos - 1; continue
                }
                out = out ch
                cw = index(ends_word, ch) ? "" : cw ch
            }
            return out
        }'
}

simple_commands() {
    printf '%s' "$1" | awk '
        BEGIN { RS = "\001" }
        { text = text $0 }
        END {
            gsub(/\\\n/, " ", text)
            n = length(text); top = 0; line[0] = ""; tick[0] = 0
            for (i = 1; i <= n; i++) {
                ch = substr(text, i, 1)
                if (ch == "\\") { line[top] = line[top] substr(text, i, 2); i++; continue }
                if (ch == "`" && tick[top]) { print line[top]; top--; continue }
                if (ch == "(" || ch == "`") {
                    line[top] = line[top] "_"; top++; line[top] = ""; tick[top] = (ch == "`"); continue
                }
                if (ch == ")" && top > 0 && !tick[top]) { print line[top]; top--; continue }
                # the { of a group or a function body; not that of ${x}
                if (ch == "{" && index(" \t\n", substr(text, i + 1, 1)) && (i == 1 || index(" \t\n)", substr(text, i - 1, 1)))) {
                    print line[top]; line[top] = ""; continue
                }
                redirect = ch == "&" && i > 1 && index("<>", substr(text, i - 1, 1))
                if (!redirect && index(";&|)\n", ch)) { print line[top]; line[top] = ""; continue }
                line[top] = line[top] ch
            }
            for (; top >= 0; top--) print line[top]
        }'
}

runs_of() {
    local raw="$1" what="$2" segment
    local lead='^([[:space:]]|[{!]|(then|do|else|elif|exec|command|builtin|eval|if|while|until|time|coproc)[[:space:]]|[A-Za-z_][A-Za-z0-9_]*\+?=[^[:space:]]*[[:space:]]|[0-9]*[<>]+&?[[:space:]]*[^[:space:]]+[[:space:]])+'
    local runner='(([^[:space:]]*/)?(env|sudo|doas|nohup|nice|timeout|xargs|stdbuf|setsid|flock)[[:space:]](.*[[:space:]])?|find[[:space:]].*-exec(dir)?[[:space:]]+)'
    local run_re="^$runner?([^[:space:]]*/)?($what)([[:space:]<>}]|\$)"
    while IFS= read -r segment; do
        # without a process for each one: a long command has many
        while [[ "$segment" =~ $lead ]]; do segment="${segment:${#BASH_REMATCH[0]}}"; done
        if [[ "$segment" =~ $run_re ]]; then
            printf '%s\n' "$segment"
        fi
    done <<< "$(simple_commands "$(command_code "$raw" words)")"
}

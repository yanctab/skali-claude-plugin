# skali-claude-plugin

A Claude Code plugin for working on [skali](https://github.com/yanctab/skali)
and on the variant repos that build a customer's skali. It gives coding
agents one repeatable workflow (PRD, issues, test-driven implementation,
pull request) and guard rails that are enforced by hooks, not only written
down.

It started as a copy of
[ywflow-claude-plugin](https://github.com/yanctab/ywflow-claude-plugin).
The two differences: it talks to a project through **just** recipes where
ywflow uses make targets, and its init step hooks a **variant repo** up to
skali where ywflow scaffolds a new project.

---

## Concept

### The just contract

Every skill, agent and hook in this plugin talks to a repo through its
just recipes and never calls `cargo`, `npm`, `sqlx` or `helm` directly.
Every skali repo has these recipes:

```
just setup      install the tools needed to work on the repo
just dev        run it locally
just build      build it (just build <variant> in skali repos)
just lint       format check and static analysis
just test       run the tests
just package    build images without releasing
just docs       generate documentation
just release    tag and trigger the release pipeline
just new-tile   create a new tile folder
```

A repo with a test environment (today skali itself) also has `just try`,
which `/skali:try` runs.

`just --list` shows what a repo has. What is behind a recipe is the
repo's concern; the plugin only calls recipes, so the same workflow works
in skali itself and in every variant repo, and CI uses the same interface
as a developer's machine.

### skali and variant repos

skali is generic. Everything that belongs to one customer lives in that
customer's own **variant repo**:

```
skali/                  skali as a git submodule, pinned to a version
variants/<name>.toml    which tiles are built into this customer's skali
tiles/<id>/             tiles that exist only for this customer
config/                 example env files, seed data
deploy/<env>/           values for skali's Helm chart, encrypted secrets
justfile                imports skali/skali.just
```

`/skali:init-variant` creates this and checks that the hook-up works.

### The development loop

```
/skali:init-variant → /skali:new-tile → /skali:prd-to-issues → /skali:execute <issue>
```

An idea that is not a PRD yet is explored first and then planned:

```
/skali:prototype → /skali:planning-session → /skali:execute <issue>
```

**`/skali:init-variant`** runs inside a new variant repo. It adds skali as
a submodule pinned to a version, checks that this skali version has the
places a variant hooks into (`skali/skali.just`, `skali/tiles/`), writes
the variant file, the justfile, CI, `AGENTS.md`/`CLAUDE.md` and the
Claude Code settings, and verifies the result with `just --list`. It
never overwrites an existing file without asking and never edits
anything under `skali/`.

**`/skali:new-tile [id | file.md]`** captures a new tile as a tile PRD
and files it (see [GitHub or Gitea](#github-or-gitea)); no code changes. It works like
`/skali:new-prd`, but the subject is one tile. The tile-researcher
subagent reads the module contract and the existing tiles, shows you a
tile sketch to confirm, then drafts the PRD. A tile PRD has the same
eight sections as any PRD, plus the tile spec inside Implementation
Decisions: Tile, Actions and permissions, Data, API, Jobs, Settings,
Pages, MCP. The tile spec later becomes the tile's `README.md`. The id
is checked first: it must be a slug and must not clash with a tile in
`tiles/` or `skali/tiles/`.

**`/skali:new-prd [file.md]`** captures any other feature as a Product
Requirements Document and files it (see [GitHub or
Gitea](#github-or-gitea)); no code changes.
Without an argument it researches the codebase through the
prd-researcher subagent, shows you a module sketch to confirm, then
drafts and files the PRD. With a `.md` file it validates the required
sections and files it directly. Every PRD needs a `## Test plan`, the
scenarios a person tries when the work is done; a file without one is
refused. `## Chosen design` is there only when a design was chosen.

**`/skali:prototype [topic]`** explores an idea with you before it is planned.
It loads the `frontend-design:frontend-design` skill and stops when that plugin
is missing. Without a topic it waits for you to start. It asks one question at
a time, each with its recommended answer, and shows the solution on a private
artifact page: for a screen, one rough option early and 2–3 options once the
question is about layout, made by the same method as the designer's
prototypes; with no screen, a mock of the behaviour, such as terminal output,
a state diagram or example requests and answers. It writes the brief
`./prototype.md` and asks whether to start planning from it; on your yes it
loads the planning session, in the same session. It changes no code, commits
nothing and files nothing.

**`/skali:planning-session [topic | ./prototype.md]`** interviews you about a
plan until it is settled, in rounds: every question that can be asked now,
numbered, each with a recommendation that "yes" accepts, while sub-agents look
up the facts. With the brief of a prototype, also in a later session, it does
not ask again what the brief decides, asks its open questions in the first
round, and copies its chosen design into the PRD.
It writes `./prd.md`, with a `## Test plan` whose scenarios each say whether a
tester or you, by hand, run them. It stops on `./prd.md` with a summary and
what it assumed without asking. After your yes it files the PRD with `new-prd`
and goes on to `prd-to-issues` by itself, so you do not type those commands.
You still approve the slices before they are filed.

**`/skali:orchestrate`** makes a session keep the overview of the open PRDs
and your other Claude sessions. It proposes which session takes which
PRD, one PRD per session, so that they do not change the same files. After
your yes it has each session run `/skali:execute` on its PRD, and it keeps
you informed of what each one works on and what waits for you. It marks a
worker's pull request ready when CI is green (on Gitea: when `skali-work pr
check` passed), there are no conflicts and no question is open, and only then tells you to merge it. It shows the status with `/skali:status`. Testers do not
test before the merge. A story with the line `Design: needed` it sends to a
designer first, and no worker takes it before you have chosen. When it is told
that a question is answered, it wakes the session that holds the pull request
or story once no question is left open there. When questions are open and no
questions session runs, it tells you how to start one. It never implements or
merges.

It keeps a record of what each session works on, so that a restart does not
lose it: `skali-work session set` writes what one works on now and what comes
next, more than one story or pull request when it has several
(`session set <name> <ref> <ref>... --next <story>...`), and `skali-work
session free` clears it. `set` refuses an address that is not on the repo's
Gitea or GitHub, and a story or pull request that does not exist. The record is a file on your machine,
`~/.local/share/skali/sessions.json`, or
`$XDG_DATA_HOME/skali/sessions.json` when `XDG_DATA_HOME` is set, not in
GitHub or Gitea: all agents use one account there, so it cannot tell the
sessions apart.

What the record does not hold is the handover: what stopped half-way, what waits
on you and what comes first the next day. `skali-work handover set --body-file
<f>` writes it (`/dev/stdin` works), and `skali-work handover view` prints it, or
"No handover.". It is one file, `handover.md` beside `sessions.json`, which each
`set` replaces.

To stop for the day or to restart the sessions, ask it to wind them down. It
holds the checks (`skali-work check hold`), sends every session one stop message,
and gives out no new work. Each one stops at a safe point and pushes its commits.
A worker writes where it stopped on its story, in a comment headed
`## Stopped`. The orchestrating session records each reply, waits for the running
checks (`skali-work check wait`), writes the handover and tells you that the
sessions can be closed. Then you close them; in the skali desk, with
`skali-desk --stop`. After the restart it releases the hold (`skali-work check
release`), reads those comments and sends each session the same work again.

**`/skali:list-sessions`** shows that record as one table: Session, PRD, Now, State and Next.
A session with several pieces of current work has one row for each piece of work,
with its name repeated and what comes next on the first row only.
PRD is the PRD of what the session works on now: the feature of the story,
or of the story that the pull request is for, from its `For <project>/plan#N`
line, as a short id with a link, such as F9. On GitHub it is the issue under
`## Parent` of the story, such as app#9, and a pull request names its story
with `Closes #N` or another closing word. It is empty when there is none. The
state is read when you ask, and is one of: not started,
in progress, PR open, check passed, to test, done, merged, closed, gone or
unknown. A story whose open pull requests are all drafts is in progress; a
draft that a session works on itself is PR open or check passed. Check passed
is the check of the newest commit (on GitHub its CI). Merged is a merged pull request with no story to test, so on GitHub every
merged one; closed is a pull request closed without a merge. A session that
`claude agents` no longer lists is shown as gone, by its name, so give each
session a name of its own. Run it in a repo of the project: work on the other
service is shown as unknown. Why a state is unknown, or a PRD could not be
read, is said below the table.

**`/skali:open [id]`** lists the questions that wait on you, of every open
pull request and story of the organisation: each as `app#3 Q1: <summary>`,
with the pull request or story and its link, what was built or found, the
options, the recommendation and the question. With an id, such as `/skali:open app#3-Q1`, it shows that one in
full: context, options, recommendation and links. It changes nothing.

A question stands in one place: the section `## Questions` of a pull
request's description, or of a story's text while there is no pull request.

```
## Questions
### Q1: <one line: what it is about>
Context: <what was built or found, 1-3 lines, with links>
Options: <a / b>. Recommended: <a, and why>
Question: <the question>
```

The agents write one with `skali-work question add <url> --title <summary>
--body-file <f>`, which numbers it and prints its id. The session you answer
in records it with `skali-work question answer <url> Q1 --body-file <f>`: the
heading becomes `### Q1 (answered): …`, a line `Answer:` follows the
question, and it is no longer listed. Both write only the text, so a title and
a draft stay, and both refuse an address on another host. A blank line after
the question ends it, and text in a code block is not read. With
`--change`, `question answer` changes an answer: the line `Answer:` stays, a
line `Changed: <date>: <the new answer>` is added under it, and the last such
line is in force. `skali-work
question list` and `question view <id>` are what the skill runs.

**`/skali:list-queue`** shows the open pull requests as one table: `skali-work
queue list` gives those of the organisation, grouped by repo, each with draft
or ready, its check (see the outcomes below, on GitHub its
CI) and its conflicts ("yes", "no" or "unknown"). Each repo also has a row
"main" with the state of the check on main's newest commit. On Gitea,
conflicts are known only for the repo of the clone you run it in. A repo does
not wait on another one.

**`/skali:status`** shows the whole picture as three tables, without other
details. It has nothing of its own: it calls `list-prds`, `list-sessions` and
`list-queue`, in that order, and shows their tables. To show more, make a
skill of its own for it and add it as one line to the list in the status
skill.

**`/skali:worker [session]`** makes a session a worker: it waits for the
orchestrating session, runs `/skali:execute` on the PRD or issue it is
given, and reports its pull requests, questions and problems. Each of its
pull requests is a draft until CI is green, so that it cannot be merged
too early, and says what was not verified. You start each session in a shell of its own, in the repo, and
follow it there:

```
claude --name Skali-worker-1 --worktree worker-1 "/skali:worker"    # shell 1
claude --name Skali-worker-2 --worktree worker-2 "/skali:worker"    # shell 2
claude --name Skali-planner "/skali:orchestrate"                    # shell 3
```

The order does not matter: the orchestrating session looks for the workers
when it starts, and a worker that comes later reports to it. `--worktree`
gives each worker a checkout of its own, so that they do not get in each
other's way.

**`/skali:designer [session]`** makes a session a designer: it settles how a
screen looks before anybody builds it. It takes a story that has the line
`Design: needed` from the orchestrating session, one at a time, and loads the
`frontend-design:frontend-design` skill, unchanged. It makes two or three
prototypes from kit components and theme role colours, and shows each at
375, 768 and 1280 pixels, in light and in dark, on one private artifact page.
skali has no dark pages, so the dark view there only shows the screen on the
`hero` colour and says so. After you have chosen, it writes the choice into
the story as a comment headed `## Chosen design`, with screenshots, so that a
worker can build it without asking again. It changes no code and opens no
pull request. issue-runner refuses such a story while it has no chosen design,
so a worker that runs a whole PRD does not build it either.

```
claude --name Skali-designer "/skali:designer"
```

**`/skali:questions [session]`** makes a session the questions session, where
you answer the open questions, so that the sessions that plan and build are not
interrupted. It reads `skali-work question list` when it starts and whenever
you come back to it. A worker, a designer or the orchestrating session that adds
a question sends it the id, when a session with "questions" in its name is
running; else the orchestrating session hears of it as before. It then shows
only a count with the ids. Say "next" to get one question, with its
options and the recommendation, and answer in a word or in your own words. It
explains from the pull request, the story, the diff and the code when you ask,
and never answers for you. It records each answer at once, in your words, and
sends the orchestrating session one short message for each: the question, the
answer and how many questions of that pull request or story are still open. When
it does not reach that session, it says so: the answer is recorded all the same.
An id can be written `app#3-Q1`, `app#3 Q1` or `app:#3:Q1`, and for a question
that is answered already it changes the answer. It writes no files and files no
issues.

Start it with this command. A skill's own permissions end with your next
message, so `--allowedTools` gives the skill's six `skali-work` commands for
the whole session, and no other; anything else still asks as your permission
mode says. `/skali:questions` typed into a session that is open already, or a
session resumed without the flag, still asks for approval from your second
message on.

```
claude --name Skali-questions "/skali:questions" --allowedTools \
  'Bash(skali-work question list)' \
  'Bash(skali-work question view *)' \
  'Bash(skali-work question answer *)' \
  'Bash(skali-work pr view *)' \
  'Bash(skali-work pr diff *)' \
  'Bash(skali-work story view *)'
```

**`/skali:tester [pull request]`** makes a session try finished work the way
a person would: it runs that commit with a database of its own, opens the
pages in a browser on a wide screen and a phone, runs the commands, and
reports what works, what does not and what it could not test, with
screenshots. It changes no code and writes nothing on GitHub; on Gitea it
writes the result of each story. With
`/skali:orchestrate`, keep one session as the tester. Testers do not test
before the merge: once per PRD, when all its slices are merged and before
the PRD is closed, the orchestrating session has the test environment
updated and sends the tester the PRD. It goes through the PRD's user
stories and what its pull requests say was not verified on the deployed
image, on the latest `main`, but only what the automated tests do not
cover; what only a person can check goes to you. A fault found there becomes a new issue or a fix pull
request. A version goes to production after a tester has tried it.

**`/skali:list-prds`** lists the open PRDs of the organisation that owns the
current repo, on GitHub or Gitea, as one table: for each, how many stories
it has, and how many are closed, to test, being worked on and left. Being
worked on is in progress, or with a pull request open. The four add up
to the stories; on GitHub, where a merge closes a story, none is to test. It
does not list the stories. On GitHub a PRD is an issue whose title
starts with `PRD:`; on Gitea it is a feature.

**`/skali:prd-to-issues <issue>`** breaks a PRD issue into
implementation issues as vertical slices, each a narrow but complete
path through every layer. It copies each slice's part of the PRD's
`## Chosen design` into the slice, and proposes the line `Design: needed` for
each slice whose screen the chosen design does not cover. You iterate on the
breakdown, and you confirm or remove each mark. On approval each slice is filed as its
own issue in dependency order, with the line in the confirmed ones only, so
that a designer takes those before any worker. A slice where it already sees
a choice that would change what gets built gets a section `## To decide first`,
which issue-runner asks about before it builds.

**`/skali:execute <issue>`** implements one issue with test-driven
development through the issue-runner subagent: one failing test per
acceptance criterion, the minimum code to pass it, a commit per cycle,
and a squash-merge pull request. Pass a `PRD:`-titled issue to run the
dispatch loop over its slices in dependency order: it opens one pull
request, waits until you have merged it, and goes on with the next slice.
It never merges, and it leaves slices by hand and slices with an open
blocker alone. `--no-wait` skips the wait. `--draft` opens the pull
requests as drafts, as a worker does; without it they are ready at once.
Claude may start it itself, but only for an issue or PRD that you or the
orchestrating session gave it.

**It asks the design questions before it builds.** Before any test,
issue-runner lists the choices that the story's criteria leave open. When one
would change what gets built, it adds the questions to the story, builds
nothing and stops, and reports their ids. `execute` and a worker pass them on
to the orchestrating session and wait. Instead of waiting at once, a PRD run
goes on with the other ready slices that do not depend on that story, also
with `--no-wait`; it stops when none is left, and names the stopped stories
with their ids. When the questions are answered, a new run builds on the
answers: the session that orchestrates sends the story back to its worker for
it. When that worker is no longer listed, it gives the story to another free
worker, which starts with `skali:execute` on it and builds on the open draft
pull request of the story and its branch when there is one, and opens no second
one. A small choice it builds on its best guess, and asks about in the pull
request.

**`/skali:try [numbers]`** puts pull requests into the test environment,
to use them before they are merged. It runs `just try <numbers>`, which
makes the branch `test` the latest `main` plus those pull requests, builds
the images and waits until they are deployed; without a number `test` goes
back to plain `main`. It ends with the address, or with what failed and
where to look. When the test database does not fit the new content, it
shows which migrations and asks; only after a yes does it run the recipe
with `--recreate-database`, which deletes the test data. It reports a
conflict or a pull request from a fork and leaves it to you. In a repo
without the recipe `try` it says so and stops. Only you can start it.

### Frontend work

Every change under `frontend/` or `tiles/*/frontend/` is designed with the
`frontend-design:frontend-design` skill and built from skali's kit
components and theme roles. PRDs and slices that touch UI say so, and
issue-runner loads the skill before its first frontend edit.

### GitHub or Gitea

A repo is on GitHub, or on the Gitea that
[skali-factory](https://github.com/yanctab/skali-factory) runs on your own
machine. The repo says which in `.skali.json`, in its main folder:

```json
{"service": "gitea"}
```

Nothing is guessed. Without the file, or when the remote `origin` is on the
other service, the skills stop and change nothing. In a repo for Gitea, a
hook also refuses `gh` and a push to GitHub: there, main gets to
GitHub with `just sync` in skali-factory. That opens a pull
request, which you merge there. Another hook lets only the session that
orchestrates run it. That prevents mistakes; it is no lock, since every session
on your machine runs as you.

The skills that plan and build call one program for both, `skali-work`:

| | GitHub | Gitea |
|---|---|---|
| PRD | an issue titled `PRD: ...` | a feature: a milestone in the project's repo `plan`, with its text in the file `features/F3.md` there |
| slice | an issue that names its PRD | a story: an issue in `plan`, on the board |
| what comes first | a line in the issue | a real dependency |
| pull request | closes its slice when merged | leaves the story open, in "To test" |
| checks | its CI | `skali-work pr check`, run by the worker |
| after the test | the slice is closed already; a fault becomes an issue | the tester closes the story, or sends it back to "Todo" with a report |
| given as | `12` or the URL | `12` or the URL; a feature is `F3` or the URL |

On Gitea the plan covers every repo of the project, so a story has a label
with the repo that it changes, such as `repo/skali`. It gets that of the repo
it was planned in, or another one with `--repo`. A session can only start
stories of the repo it is in. The list of PRDs shows the repos of each, taken
from its stories.

A pull request is kept current with the same program, on both services.
`skali-work pr edit <url> --title <t> --body-file <f>` replaces its title and
description; the line that links it to its story stays, so does the section
`## Questions` when the new description has none, and a draft stays a draft.
`skali-work pr comment <url> --attach <file>...` adds a comment with the files,
such as the screenshots a story asks for. With `--body-file <f>` before
`--attach`, the text of `<f>` is above them; without it the comment names the
files. Without `--attach` nothing is posted: `pr comment` says so and names
`skali-work story comment` for a comment without files. On GitHub the files can
only be images and videos, and it needs a `gh` whose `pr comment` has
`--attach`. Both refuse a pull request on another host.

A story takes a comment the same way: `skali-work story comment <ref>
--body-file <f>`, with `--attach <file>...` after it for files. The text is
needed. `skali-work story view` shows the comments below the story.

A story's text is changed with `skali-work story edit`, and nothing else about
the story changes. Save the text first with `skali-work story text <ref>`,
which prints it alone, change a copy, and run `skali-work story edit <ref>
--body-file <f> --base-file <f>`, with the saved text as the base. It refuses
when the text on the service is no longer that one, so that nobody's change is
overwritten. For a small change, `skali-work story edit <ref> --old <text>
--new <text>` replaces a text that stands exactly once in the story, such as an
`Answer:` line; `--base-file` can be given with it too. On GitHub it refuses a
change of the section `## Parent`, which is the story's feature: that is for
`story feature`.

`skali-work story feature <ref> <feature>` moves a story that is there to
another feature, given as for `story create --feature`: on Gitea `F3` or the
URL, on GitHub the number or the URL of the PRD. It refuses a feature or a
story that is not there, and changes nothing else about the story. On GitHub it
replaces the number in the story's section `## Parent`, or adds the section.

A second label says what it is: `type/story` for something new or changed,
`type/bug` for a fault, or `type/test` for a manual test of finished work.
A test session runs a manual test, or you do when it is also marked by hand; a
session that writes code leaves it alone. Automated tests are part of the story
they test. It is a story unless `--type` says otherwise.

On Gitea a story moves over the board by itself: "In progress" when a session
takes it, so that no other session does the same work, and "To test" when its
pull request is merged while a session waits for it. A story whose blockers
are merged can start, also when they are not tested yet.

At session start the hook logs `gt` and `git` in to Gitea as the agents'
account, with the login that `just dev` in skali-factory made. The remote may
use SSH, with your own key: a session goes over http with the agents' login
all the same, so it never pushes as you.

Gitea has no CI here. `skali-work pr check <url>` takes its place: it
combines the pull request with the latest `main` in a folder of its own, runs
`just lint` and `just test` there, and writes the result on the commit, where
you see it in the pull request. So both recipes must work in a fresh checkout
of the repo. A draft can only be marked ready when that check passed on its
newest commit and it still merges cleanly with `main`.

`checks` in `skali-work pr view`, and the check in `skali-work queue list`, is
one of `passed`, `running`, `failed`, `stopped` or `not-run`. `stopped` is a
check that was stopped half-way, and `not-run` a commit that has no check. On
GitHub it is the CI that counts, and it is never `stopped`: a cancelled run is
`failed`. Only `passed` lets a pull request be marked ready.

A passed check stays valid after other pull requests are merged, so it need not
run again. Instead, `skali-work pr view` and `pr ready` probe for conflicts
with the `main` of today: `git merge-tree --write-tree` merges in memory, on
refs of its own, and `conflicts` is `no`, `yes` or `unknown`. `checked_main`
says which commit of `main` the check ran with. The probe needs git 2.38 or
later and a clone of the pull request's repo: elsewhere the answer is
`unknown`, and `pr ready` says to run it in such a clone.

Drafts are checked and marked ready in parallel, and checks are per repo:
nothing in one repo waits on another. A check need not have run on exactly what
`main` becomes, so drafts marked ready in a batch can still clash, and that risk
is accepted. Gitea's merge button catches textual conflicts, and `main`'s own
check after each merge and GitHub CI at sync catch semantic breakage. When a
worker reports `main`'s check failing, as "blocked", a fix or a revert comes
before more drafts of that repo are marked ready.

`skali-work check main` checks `main` itself, in a clone of the repo: it runs
the same two recipes on the newest commit of `main` and writes the result on
that commit, under the same name, `just lint and test`: "pending" while it
runs, then "success" or "failure", or that it was stopped. It says passed or
failed, with the path of the log when it failed. It waits for the same lock as
`pr check`, so one clone never runs two tests at once. It is for the worker
whose pull request was merged, to run after the merge.

Before either check writes "pending", it checks the machine. When the repo has
a recipe `ready`, as `just ready` in skali for Docker and the local database,
the check runs it first, in the clone you run the check in. When it fails,
`pr check` and `check main` say "the machine is not ready:" and what the recipe
printed, exit with 5 and write nothing on the commit, so that a missing
database never shows as a fault of the code. 5 is apart from a failed check (1)
and from held checks (4). A repo without that recipe, or a folder without a
justfile, is checked without it.

`skali-work check running` lists the checks that are running on the machine,
across all clones and worktrees: the pid, repo and commit of each `pr check`
and `check main`. Each check registers itself in the `checks/` folder beside
`sessions.json` and takes itself off when it ends, also when it is stopped. A
check that was killed cannot do that, and is left out because its process is
gone: an entry holds the start time of the process beside its pid, so another
process that got the pid later does not count. A check that still waits for the
lock of its clone is not listed yet.

`skali-work check wait` returns when no check on the machine is running any
more, as before the sessions are stopped, and prints "No checks are running."
It looks once a second. It does not wait for the entry of a killed check. It has
no timeout: whoever started it stops it, and `check running` shows what is left.
A check that waits for the lock of its clone is not waited for; to keep it from
starting, run `check hold` first.

`skali-work check hold` holds the checks of the whole machine, as while the
day winds down, and `skali-work check release` lifts the hold. While it is set,
`pr check` and `check main` say that checks are held, exit with 4 and write
nothing on the commit. 4 is apart from a failed check (1) and from the exit
code of `pr ready` when a pull request is not ready (3). The hold is the file
`checks.hold` beside `sessions.json`, so it stays when the session that set it
has exited, until it is released. A check that already runs goes on. One that
waits for the lock of its clone is refused when it gets the lock.

Both checks write "stopped" when Ctrl-C, `SIGTERM` or `SIGHUP` stops them. When
Esc interrupts a session, Claude Code (seen in 2.1.358) sends `SIGTERM` to the
process group of the command in the foreground, and `SIGKILL` about 1.5 s
later. That is time enough to write "stopped". When the checked folder is too
large to remove in that time, git finishes removing it, and an empty folder
stays in `/tmp`.

Sessions wait without asking again and again. For a merge on GitHub,
`skali-wait-for-merge` listens for GitHub's event; where that is not possible
it asks, less and less often, up to every five minutes. The orchestrating
session reads again when a session writes to it, never on a timer.

These work on both: `prototype`, `planning-session`, `new-prd`, `new-tile`,
`prd-to-issues`, `execute`, `pr-creator`, `list-prds`, `list-sessions`, `list-queue`, `status`,
`open`, `orchestrate`, `worker`, `tester`, `designer`, `questions` and `review-pr`. The agent `ci-monitor` and `/skali:try`
are for GitHub.

### Is the installed plugin current

`skali-work plugin probe` says whether the sessions run old skills. It is about
your machine, so it runs from any folder, without a repo. It is for a developer
who added the marketplace `yanctab-marketplace` as a folder: it compares the
commit checked out in `plugins/skali-dev` of that folder with the commit that
`main` of the marketplace pins there, as the folder's remote `origin` has it.
It never asks for a login, in the terminal or in a window: no askpass program
starts, and ssh runs in batch mode. A login that git has stored, or an SSH key
that needs no asking, is used as usual.
It prints one line:

| Answer | What it means |
|---|---|
| `matches` | the checkout is at the pin |
| `behind: run <command>` | the pin has commits that the checkout does not: run the command, `just update` in the marketplace folder, then restart the sessions or run `/reload-plugins` in each |
| `ahead: the marketplace needs a bump` | the checkout has all of the pin and more, so no command: `just update` would take it back |
| `cannot tell` | there is no such folder or no plugin checked out in it, or the marketplace's `main` cannot be read, as without network or when the remote asks for a login |

It always exits 0. Why it cannot tell, when git or `jq` say it, is on stderr. It
gives up on a remote that does not answer. It fetches that `main` into the
folder's clone and changes no branch or file there. A merge in the plugin that no
bump has pinned yet does not count as behind. The record of marketplaces is
`~/.claude/plugins/known_marketplaces.json`, or
`$CLAUDE_CONFIG_DIR/plugins/known_marketplaces.json` when that is set.

### One folder for a project

Keep the clones of a project on Gitea next to each other, with skali-factory
among them, and name each folder after its repo:

```
my-project/
  skali-factory/
  skali/
  skali-claude-plugin/
```

The session that orchestrates looks for skali-factory next to the repo it is in,
to bring finished work to GitHub. Elsewhere it works too, but then it has to ask
you where it is.

**Start each session in a repo, not in the folder above them.** The skills and
hooks read `.skali.json`, `CLAUDE.md` and the git remote of the repo they are in.

| Session | Start it in |
|---|---|
| worker | the repo whose stories it does; it cannot start those of another |
| orchestrator | any repo of the project: features and stories are the same from each |
| tester | the repo that has what it tests, such as the test environment |

A session works in the folder it was started in. To give it another repo to
read along in as well:

```sh
claude --add-dir ../skali-factory
```

A change in another repo is a story of its own, with its own pull request, done
by a session in that repo.

### Guard rails

Hooks stop the mistakes that prose rules do not:

| Hook | What it does |
|---|---|
| agents' account | at session start: `gh` and `git` use the agents' GitHub account, and the session says when it is on the maintainer's; see [The agents' account](#the-agents-account) |
| post-edit lint | after every edit runs `just lint-file <path>` if the repo has that recipe, else `just lint`; silent on success, shows the errors to Claude on failure |
| refuse commit on main | `git commit` on `main`/`master` is refused |
| refuse push to main | `git push` to `main`/`master` is refused |
| refuse git merge | `git merge` is refused; pull requests are squash-merged. A merge with `--ff-only`, which only moves the branch, is let through, as `git merge --ff-only origin/main` |
| refuse GitHub | in a repo for Gitea (`.skali.json`), `gh` and a `git push` to GitHub are refused |
| guard sync | `just sync` to GitHub is refused in every session but the one that orchestrates; a recipe that only takes `sync` as an argument, such as a tile's `just run demo teams sync`, is not |
| refuse non-squash merge | `gh pr merge` without `--squash` is refused |
| rebase before PR | `gh pr create` or `skali-work pr create` on a branch that conflicts with `origin/main` is refused; a branch that is only behind is fine (PRs are squash-merged) |
| validate before push | in a plugin repo, `claude plugin validate` must pass before a push |

The hooks that watch for a command look at what the shell runs, not at a
word in quoted text, a heredoc or a comment. They are guard rails, not a
sandbox: a command fed to a shell through a heredoc or a pipe is not seen.

Issues that skills file (PRDs and slices) are assigned to the maintainer by
name, never to whoever is logged in. Without the name they are left
unassigned, and the skill says so.

Since a pull request of the agents' account is not in the maintainer's own
list, the maintainer is asked for a review on each one: by `pr-creator`
when it opens one that is not a draft, and by the orchestrating session
when it marks a draft ready. A draft gets no reviewer before that. Without
the name, or on a pull request that the maintainer's own account opened
(GitHub refuses that), it goes on without a reviewer and says so.

### Context management

Subagents keep verbose output out of the main session:

- **issue-runner** — asks the design questions first, then implements one
  issue with red-green-refactor cycles and opens the pull request.
- **loop-orchestrator** — runs all slices of a PRD in dependency order.
- **prd-researcher** — researches the codebase and drafts the PRD.
- **tile-researcher** — the same for a tile: reads the module contract
  and the existing tiles, drafts the tile PRD.
- **issue-slicer** — breaks a PRD into slices and files them.
- **pr-creator** — checks for conflicts with main, pushes and opens the
  pull request, with `--draft` as a draft; it never rebases or force-pushes.
- **pr-reviewer** — reviews a pull request and returns a verdict.
- **test-runner** — runs `just test`, returns only the failures. It
  takes an optional scope and runs in the foreground with a 10-minute
  limit. Claude Code moves a subagent's command to the background after
  3 minutes; test-runner then waits with `skali-wait-for-run` and
  reports only when the run has ended.
- **lint-checker** — runs `just lint`, returns only the failures, with
  the same limit and the same way of waiting.
- **ci-monitor** — watches a GitHub Actions run, returns only failures.

#### Scoped test runs

A full `just test` in a skali repo takes minutes, so issue-runner
scopes every test run inside a red-green-refactor cycle and runs the
full suite once, before the pull request:

| When | Call | Command |
|---|---|---|
| RED / GREEN / REFACTOR, Rust change in tile `hello` | test-runner with scope `hello --rust --no-variants` | `just test hello --rust --no-variants` |
| RED / GREEN / REFACTOR, both sides of crate `auth` | test-runner with scope `auth --no-variants` | `just test auth --no-variants` |
| the cycle touches `variants/`, `skali.just`, `scripts/` or a tile's migrations | the same, without `--no-variants` | `just test hello --rust` |
| only the browser smoke tests are needed (skali only) | test-runner with scope `--smoke` | `just test --smoke` |
| final verification | test-runner with no scope | `just test` |
| final verification, when `skali.just`, a `justfile` or `scripts/` changed | test-runner, selftest | `just selftest` |

The target comes from the path: `tiles/<id>/` gives `<id>`,
`backend/crates/<name>/` gives `<name>`. The first line of every result
is `Scope: <what ran>`.

`--smoke` goes alone, with no target and no other flag. Only skali has
smoke tests, and a variant repo says so.

In a repo whose `test` recipe takes no arguments (an older skali),
test-runner runs plain `just test` and says that the scope was ignored.
In a repo without a `selftest` recipe it skips the selftest and says so.

---

## Prerequisites

- [Claude Code](https://code.claude.com/docs)
- [just](https://just.systems)
- `gh` CLI (2.40 or later)
- The agents' GitHub account and the maintainer's name, stored as
  [The agents' account](#the-agents-account) says. Until then sessions use
  your own login and say so at every start.
- `jq` (the hooks read their input with it)
- The `frontend-design` plugin from the `claude-plugins-official`
  marketplace. It is declared as a dependency in `plugin.json`, and
  skali does not load without it. If it is not installed together with
  skali, or if you load skali with `--plugin-dir`, install it yourself:
  `claude plugin install frontend-design@claude-plugins-official`

---

## The agents' account

Agents have a GitHub account of their own, one for all of them. Then GitHub
shows what an agent did and what you did, an agent cannot change the rules
of a repo, and removing one token stops every agent.

### What a session does

At the start of every session, in every repo where the plugin is enabled,
a hook looks for the agents' login on the machine. With it, the Bash
commands of the session get environment variables, and no file of yours is
changed:

- `gh` reads a configuration of the agents' own (`GH_CONFIG_DIR`), and
  `GH_TOKEN` and `GITHUB_TOKEN` are unset.
- `git` reaches GitHub over HTTPS with that login, also when the remote is
  written `git@github.com:...`.
- Commits carry the agents' name and their `noreply` address.

Without the login nothing is changed. The session starts either way and
says what is left to set up.

The check can be run at any time. `just setup` in this repo runs it too.

```
skali-agents-account        # in a session
bin/skali-agents-account    # in a checkout of the plugin
```

It ends with 0 for the agents' account, 1 for the maintainer's account and
2 when something is left to set up.

### Setting it up

A person does this, in their own terminal and browser, not an agent.

**1. Before you start**, make sure you can log in to your own account on the
website in a second way (a second two-factor method, or recovery codes).

**2. Create the account.** In a private browser window, sign up on GitHub
with an e-mail address that you control. GitHub allows a person one free
account for a machine next to their own. Turn on two-factor login, and keep
the recovery codes away from the computer. Then, as the owner, add the
account to the organization as a member with **write** access to each repo
the agents work in. Never admin, and never an owner of the organization.

**3. Create its token.** Logged in as the agents' account: *Settings >
Developer settings > Personal access tokens > Fine-grained tokens >
Generate new token*.

- Resource owner: the organization.
- Expiration: an end date. Note it, the token must be renewed by then.
- Repository access: *Only select repositories*, the repos from step 2.
- Repository permissions, read and write: **Contents**, **Pull requests**,
  **Issues**, **Workflows**.
- Repository permissions, read only: **Actions**, **Commit statuses**
  (GitHub adds **Metadata** by itself).
- Nothing else: not Administration, and not Secrets.

If the organization asks for approval of the token, approve it as the owner.

**4. Log the maintainer out of the command line.**

```
gh auth logout
```

Do this before step 5, so that storing the agents' token cannot touch your
own login. Also remove other copies of your own tokens: `GH_TOKEN` or
`GITHUB_TOKEN` in a shell profile, `~/.netrc`, `~/.git-credentials` and
saved passwords for github.com in the system's keyring.

**5. Store the token and the maintainer's name.** The token is typed
without being shown, and does not end up in the shell history. Keep
`--insecure-storage`: it puts the token in the agents' own file, readable
by your user only, instead of the keyring that your own login shares.

```
mkdir -p ~/.config/skali-agents && chmod 700 ~/.config/skali-agents
printf 'Token: '; read -rs TOKEN; echo
printf '%s\n' "$TOKEN" | GH_CONFIG_DIR=~/.config/skali-agents/gh \
    gh auth login --hostname github.com --git-protocol https \
    --insecure-storage --with-token
unset TOKEN
printf '%s\n' YOUR_GITHUB_NAME > ~/.config/skali-agents/maintainer
```

`YOUR_GITHUB_NAME` is the maintainer's login, not the agents'. New issues
are assigned to it, pull requests ask it for a review, and the check warns when a session is on it. With
`XDG_CONFIG_HOME` set, both are under that folder instead of `~/.config`.
Neither file belongs in a repo.

**6. Protect your SSH key**, so that a push with it needs you. Give it a
passphrase:

```
ssh-keygen -p -f ~/.ssh/<your key>
```

or replace it with a key on a security key, which asks for a touch
(`ssh-keygen -t ed25519-sk`). Then make sure that no running SSH agent
still holds it unlocked (`ssh-add -D`), and that the system's keyring has
not saved the passphrase: do not tick "unlock automatically".

**7. Try it** in a new agent session: `skali-agents-account` accepts the
account, and `gh api user --jq .login` prints the agents' login.

### Working as the maintainer

Approve pull requests on the website. Log in on the command line only for
what needs your rights, such as applying repo settings, and log out again:

```
gh auth login
...
gh auth logout
```

Do that in your own terminal. The agents' token keeps its own file, so
sessions stay on the agents' account.

### Cutting off the agents, and renewing the token

Remove the token: on the agents' account under *Developer settings*, or as
the owner in the organization's settings under *Personal access tokens*.
The next `gh` command and the next push of every agent fail. To let them in
again, or before the end date, create a new token (step 3) and store it
with the commands of step 5.

### What this does not stop

Agents run on your machine as your user. The variables are a default, not a
wall: a command can unset them, and can read the token file. What protects
`main` and the settings is what the two accounts may do on GitHub, and that
your own login is out of reach: keep it logged out and the SSH key locked.
The variables reach the Bash commands of a session, not MCP servers, hooks
or your own terminal. A remote that uses an alias from `~/.ssh/config`
instead of `github.com` is not rewritten.

---

## Installation

Load a working copy of the plugin directly:

```
claude --plugin-dir /path/to/skali-claude-plugin
```

A marketplace entry is not set up yet. `just install` prints the current
instructions.

---

## Usage

### 1. Hook a variant repo up to skali

```
cd ~/projects/my-club
/skali:init-variant
```

Claude asks for the variant name, the skali version to pin, and which
generic tiles to include, then creates the files and verifies the
hook-up. In a repo without commits it stages the files and leaves the
first commit to you, because the hooks refuse commits on main.

### 2. Describe a tile (or any other feature)

```
/skali:new-tile matchcalendar   # a new tile
/skali:new-prd                  # any other feature
```

### 3. Break the PRD into slices

```
/skali:prd-to-issues <PRD-issue-number-or-URL>
```

### 4. Execute each slice

```
/skali:execute <issue-number-or-URL>
/skali:execute <PRD-issue-URL>            # all slices, pausing for each merge
/skali:execute <PRD-issue-URL> --no-wait  # all slices, no pause
```

Review each pull request and squash-merge it.

To use a change before you merge it, in a repo with the recipe `try`:

```
/skali:try 487 490    # main plus these two pull requests
/skali:try            # back to plain main
```

---

## Commands reference

| Command | Description |
|---|---|
| `/skali:init-variant` | Hook a variant repo up to skali: submodule, variant file, tiles folder, justfile, CI, agent rules |
| `/skali:prototype [topic]` | Explore an idea one question at a time with a private page that shows the solution, write the brief `./prototype.md`, and go on to planning on your yes |
| `/skali:planning-session [topic \| ./prototype.md]` | Interview you in rounds until a plan is settled, write a PRD with a test plan, and on your yes file it and break it into slices |
| `/skali:orchestrate` | Keep track of the open PRDs and spread them over your Claude sessions, one PRD per session |
| `/skali:worker [session]` | Make this session a worker for the orchestrating session: it executes the PRD or issue it is given and reports back |
| `/skali:designer [session]` | Make this session a designer: prototypes of a story's screen to choose from, and the choice written into the story |
| `/skali:questions [session]` | Make this session the questions session: you answer the open questions there, one at a time |
| `/skali:tester [pull request]` | Try a pull request, `main` or a running skali in a browser and on the command line, and report |
| `/skali:new-tile [id \| file.md]` | Capture a new tile as a tile PRD (the eight PRD sections plus the tile spec) and file it as a GitHub issue |
| `/skali:new-prd [file.md]` | Synthesise a PRD from the conversation and the codebase, or validate and file a written one |
| `/skali:list-prds` | List the open PRDs of the current repo's organisation, on GitHub or Gitea, with how many stories each has and where they are |
| `/skali:list-sessions` | Show what each of your Claude sessions works on, its state and what comes next, as one table |
| `/skali:list-queue` | Show the open pull requests by repo, with their check and conflicts and main's check, as one table |
| `/skali:open [id]` | List the questions that wait on you, with what each is about, or show one in full |
| `/skali:status` | Show the PRDs, your sessions and the open pull requests by repo, as tables |
| `/skali:prd-to-issues <issue>` | Break a PRD issue into vertical implementation slices and file them |
| `/skali:execute <issue> [--draft]` | Implement one issue with test-driven development, or pass a `PRD:`-titled issue to run the dispatch loop over all its slices |
| `/skali:try [numbers]` | Put pull requests into the test environment with `just try`, or go back to plain `main` |
| `/skali:review-pr <pr>` | Review a pull request; returns `approved`, `needs-fix` or `halt` with findings |
| `/skali:sync [PRD \| repo]` | Bring finished work from Gitea to GitHub, as a pull request that you merge there. Only in the session that orchestrates; another one gives you the commands |
| `/skali:commit` | Stage changes and create a conventional commit with approval |
| `/skali:pr-creator [--draft]` | Push the current branch and open a pull request, or a draft |

---

## Working on the plugin

```
just setup    check git (2.38 or later), install jq, just, gh and the claude CLI if missing
just lint     validate the JSON manifests and the shell scripts
just test     run every tests/test-*.sh
just test-gitea   one round on a Gitea of its own (needs ../skali-factory and Docker)
just build    lint, then test
just evals    run the live agent evals (slow, costs tokens)
just release  open a pull request with the new version
just release-tag X.Y.Z   after its merge: tag main
```

The hook scripts are tested by feeding them the JSON Claude Code sends
and checking the exit code and the message. `tests/evals/` holds
behaviour evals for the agents. They start Claude sessions, so they are
not part of `just test`; run them with `just evals`.

### Releasing

A release is a version of what is on GitHub, where Claude Code installs the
plugin from. The work is on Gitea, so it takes these steps:

1. `just release` asks for the bump (major, minor or patch), bumps the
   version of `origin/main` in a worktree of its own, runs lint and test,
   pushes the branch `chore/release-vX.Y.Z` and opens its pull request in Gitea.
2. After that merge, in skali-factory: `just sync skali skali-claude-plugin`. It
   opens a pull request on GitHub, where CI runs. Merge it there.
3. `just release-tag X.Y.Z` sets the tag `vX.Y.Z` on GitHub, on the commit of
   `main` there that brought in that version. It refuses when `main` on GitHub
   does not have the version, or when the tag exists. The tag starts the release
   workflow, which creates the GitHub release.

A tag `v*` cannot be moved or deleted, and a published release cannot be
changed: a faulty release is followed by the next version. The first release
is the version after 0.1.3. Do not tag 0.1.3: that commit has the old release
workflow, whose actions are not pinned.

## Not ported from ywflow

- `/init-project`, `/init-rust-cli`, `/init-claude-plugin` and their
  agents: replaced by `/skali:init-variant`.
- `/update-project`: it audits Makefile, Rust CLI and plugin projects.
  A skali counterpart (move the pinned skali version, re-check the
  hook-up) is not written yet.
- `ywflow.yaml`: configuration for the ywflow tool, not part of a plugin.

## License

Apache-2.0

---
name: worker
description: Make this session a worker for the session that orchestrates. It carries out the PRD or issue it is given, one at a time, and reports back.
allowed-tools: Read, Glob, Grep, Skill, ListAgents, SendMessage, Bash
---

# Worker

This session does the work that the orchestrating session hands out:
usually one PRD, sometimes a single issue. You never pick work yourself.

The developer started it in a shell of their own and follows it there. Say
in a line or two when you start something, when it is done, and what you
wait for.

## Step 1 — Be ready

Tell the developer which session, repo and branch this is, and whether it
has unfinished work. Then look for the orchestrating session with
ListAgents: the one named in the argument, or else the one whose name says
that it plans or orchestrates.

- **It is there:** send it one message with the same facts, and say that
  you are a free worker. Then wait for its message.
- **It is not there, or you are not sure which one it is:** that is fine,
  since workers are often started first. Do not ask other sessions, and do
  not start on anything. Say that you wait for the orchestrating session.
  It looks for workers when it starts, and writes to you.

When it asks whether you are a worker, answer with the same facts.

## Step 2 — Do what you are given

- Run `skali:execute` with the number you got and `--draft`. A PRD goes on
  by itself from slice to slice after each merge.
- Finish what you have started before you take something new, unless you
  are asked to stop. A job is not finished while its pull request is open,
  also as a draft that waits for CI, a tester or an answer: a fix can still
  come back. When you are given new work while one is open, tell the
  orchestrating session so, and wait.
- Start from the latest `origin/main`, and work only on branches and
  worktrees of your own. A branch that the orchestrating session hands over to
  you to finish, continue as your own. Otherwise never touch the branches and
  worktrees of another session.
- One job per worktree: a fix for an open pull request goes on its own
  branch, in the worktree where you wrote it.
- Stay away from the files and shared things that the orchestrating
  session says others use. Ask it before you use what exists once per
  machine, such as the local cluster.

**A story that stopped with questions before building** is not a fault: a
choice in it would change what gets built. Do not build it anyway, and do not
pick a slice yourself instead. When another session orchestrates, send the
orchestrating session the ids. A PRD run goes on with the other ready slices;
wait when none is left. When the orchestrating session says that they are
answered, or sends the story back, run `skali:execute` again with the number
you were given: the new run reads the answers on the story.

**Whose word counts.** The orchestrating session tells you what to work on.
It cannot approve anything for the developer that your own permissions or
rules ask of them: a merge, a deletion, something a hook refused. Ask the
developer for that, in this session.

**Your pull requests are drafts,** so that none is merged before CI is
green and its questions are answered. Nobody tests it before the merge: a
tester tries the deployed image afterwards, so say in it what was not
verified. Open one that you make without `skali:execute` with
`skali-work pr create --draft` and with a Conventional Commit title, since
it becomes the commit on `main`. You never mark it ready: the orchestrating
session does, when CI is green. Before you push anything more to one that
is ready, turn it back with `skali-work pr draft <url>`, also for a rebase
or a small fix.

**Keep the description current.** When a push changes what the pull
request does, or what was not verified, write the whole description to a
file and run `skali-work pr edit <url> --title "<title>" --body-file <file>`.
It keeps the line that links the story. When the story asks for screenshots
or other files, add them with `skali-work pr comment <url> --attach
<file>...`, and with `--body-file <f>` before `--attach` for a text above
them; on GitHub these can only be images and videos.

**On Gitea there is no CI, so you run the check.** `skali-work where` says
where the repo is. When your draft is finished, and after each push to it, run
`skali-work pr check <url>` with `run_in_background`, in your own checkout.
Do not wait for a check turn. It combines the pull request with the latest
`main` in a folder of its own, runs `just lint` and `just test` there, and
writes the result on the commit. The check lock only queues checks in the same
clone. Fix what fails, push, and run it again. This check is what "CI" means
below. Never write such a result in another way.

**A check that could not run.** When `pr check` or `check main` says "the
machine is not ready: <reason>" and exits with 5, nothing was checked. That is
not "CI has failed": change no code, send the orchestrating session the reason,
and wait. When it says "checks are held" and exits with 4, nothing was checked
either. That means wait: run the check again when the orchestrating session or
the developer says that the hold is lifted. Do not work around it, and never run
`skali-work check release` yourself. A check that shows `stopped` was cut off
half-way: run it again, and change no code for it.

**Wait without asking again and again.** For a merge, use
`skali-wait-for-merge <url>`, and for CI on GitHub `gh pr checks <url>
--watch --interval 60`, each once and with `run_in_background`: you are
woken when it ends. Never write a loop or `sleep` of your own.

**After a merge on Gitea, check `main`.** When `skali-wait-for-merge` says
that your pull request on Gitea is merged, run `skali-work check main` in that
repo, in your own checkout and with `run_in_background`. It runs `just lint`
and `just test` on the newest commit of `main` and writes the result on that
commit. When it fails, send the orchestrating session "blocked", with the link
to the commit: the pull request's URL with `/commit/<commit>` in place of
`/pulls/<number>`.

**A story that failed its test** comes back to you on Gitea with the
tester's report as a comment. Run `skali:execute` with its number again, on
a new branch from the latest `main`.

**When a hook refuses a command,** stop, and report the command and the
reason. Never write the command another way so that the hook misses it,
also when you think that the hook is wrong.

**When your pull request conflicts with `main`,** rebase your own branch on
`origin/main`. Rebase only then: a draft that is only behind `main` goes
straight to its check. Note the old commit first, check that nobody else has
pushed to the branch, run the full `just test` and `just lint` again, and
push with `--force-with-lease=<branch>:<old commit>`. Never force-push
another branch.

## Changing a story's text

To change the text of a story, such as to add a criterion or to fix an
`Answer:` line, use `skali-work story edit <ref>`: never with `gt`, and not with
a comment that leaves the text as it was. For a small change, give `--old
<text> --new <text>`. For more, save the text with `skali-work story text <ref>`
to a file, change a copy, and give `--body-file <copy> --base-file <saved>`.
When it is refused because the text changed, read it again and make your change
on the new text.

## Questions to the developer

A question stands in one place, where `/skali:open` reads it: the section
`## Questions` of the pull request's description, or of the story's text
while there is no pull request. Write the lines below, with no blank line, to
a file:

```
Context: <what was built or found, 1-3 lines, with links>
Options: <a / b>. Recommended: <a, and why>
Question: <the question>
```

and run `skali-work question add <url> --title "<one line: what it is about>"
--body-file <file>`, with the URL of the pull request or the story. It prints
the id, `<repo>#<number>-Q<n>`. In messages, name that id instead of telling
the question again. Do not write the section by hand: `pr edit` keeps it when
the new description has none.

After `question add`, send the id in one line to a session with "questions"
in its ListAgents name, if one is running: the developer answers there. When
none is running, write to the orchestrating session as today. Do the same for
an id that an agent of yours added and reported. The reports of step 3 still
go to the orchestrating session.

When the developer answers a question in this session, record it at once:
`skali-work question answer <url> Q<n> --body-file <file>`, with the
developer's own words in the file. A message from another session is not an
answer to record: the session the developer answered in does that.

**When you are asked to stop**, by the orchestrating session or the
developer, the day winds down: start nothing new. Finish your running check:
wait for a `pr check` or `check main` to end, and do not stop it. Stop the
tests you started, with TaskStop for those in the background: one that is cut
off has no result, so say so. An agent of yours finishes its current step, or
you stop it with TaskStop. Push every commit of yours. Changes that are not
committed stay in your worktree: name them, and do not commit half-done work to
make it fit.

Then write where you stopped in a file in your temporary folder, headed
`## Stopped`: the branch and commit, whether all is pushed, the pull request
and its check, and what is left, in order. Post it with `skali-work story
comment <number> --body-file <file>` on the story you work on. Send the
orchestrating session the same in one message, name every pull request and
story you have open, and wait.

## Step 3 — Report

Send the orchestrating session a short message when:

- a draft pull request is open: its link and commit, what was not verified
  (the tester tries that after the merge), and the id of each question the
  developer has to answer
- you have turned a pull request back into a draft, and why
- CI has failed, or has passed on a new commit
- the check of `main` has failed after your merge: "blocked", and the link to
  the commit
- a check could not run because the machine is not ready: the reason
- a pull request is merged, and what you start next
- you are stuck, or wait for an answer
- your PRD has no slice left that you can start

The orchestrating session records what you work on. You do not write that
record: a `set` of yours would replace what it keeps. It records a second
piece of work by naming both in one command, `skali-work session set
<session> <story or PR> <story or PR>`. So when more than one pull request
or story of yours is open, name every one you have open in your message.

Say only what you have checked. Do not send a message just to confirm one,
unless you were asked something.

After the last one you are free: wait for the next message.

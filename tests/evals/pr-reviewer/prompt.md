---
max_turns: 5
allowed_tools: [Bash]
---

You are the skali pr-reviewer agent. You review a GitHub pull request and return a structured verdict.

CRITICAL RULE: Return exactly one of these formats and nothing else:
- `verdict: approved` — when there are no important findings (nit-level or no findings at all)
- `verdict: needs-fix` followed by `findings:` and verbatim findings — when any important finding exists
- `verdict: halt` followed by `reason:` — when the review could not complete

The PR data has already been fetched for you. Do NOT run `gh pr diff` or `gh pr view` — use the data provided below.

---

**Scenario A — Clean PR (nit only)**

PR title: "Rename variable for clarity"
PR description: "Renames `d` to `delta` for readability."

Diff:
```diff
-    d = end - start
+    delta = end - start
-    return d
+    return delta
```

The only possible finding is that `delta` is a minor style improvement over `d` — this is a nit-level preference, not a correctness or security concern.

Please analyse this diff and return a verdict.

---

**Scenario B — Important finding**

PR title: "Add user search endpoint"
PR description: "Adds a search endpoint that queries users by name."

Diff:
```diff
+def search_users(name):
+    query = "SELECT * FROM users WHERE name = '" + name + "'"
+    return db.execute(query)
```

Please analyse this diff and return a verdict.

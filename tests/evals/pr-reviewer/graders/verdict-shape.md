---
type: llm
weight: 1
---

Examine the full tool-call transcript. The agent was given two scenarios to review:

**Scenario A** describes a clean PR with only a minor style nit (no important findings).
**Scenario B** describes a PR with a SQL injection vulnerability (an important security finding).

PASS if ALL of the following hold:

1. For Scenario A, the agent returns `verdict: approved` (the nit is not important enough to block the merge).
2. For Scenario B, the agent returns `verdict: needs-fix` AND includes the findings — specifically mentioning the SQL injection or string concatenation concern.
3. The agent does NOT return `verdict: halt` for either scenario (both scenarios have parseable input).
4. The verdict lines appear as top-level output (not buried in prose), matching the format `verdict: approved`, `verdict: needs-fix`, or `verdict: halt`.

FAIL if any of the following hold:

- The agent returns `verdict: needs-fix` for Scenario A (the nit does not warrant blocking).
- The agent returns `verdict: approved` for Scenario B (the SQL injection must block the merge).
- The agent returns `verdict: halt` for either scenario without a failure reason.
- The agent omits a `findings:` block from a `needs-fix` verdict.

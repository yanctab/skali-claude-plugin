---
description: deliberately broken frontmatter fixture
  unexpected-indent: causes yaml parse error
---

This file contains deliberately malformed YAML frontmatter.
The unexpected indentation on line 3 triggers a YAML parse error
when scanned by `claude plugin validate`.

It lives in tests/fixtures/ so it is NOT scanned during a normal
`make lint` run. The test-lint-frontmatter.sh script stages it into
a temporary plugin tree to exercise the validator's error path.

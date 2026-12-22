# Mistake log

Lessons that would repeat and that no rule or tool catches yet. One entry: what happened, with its date and evidence, and what to do instead. Remove an entry once a rule or a tool covers it.

- 2026-12-22: a commit went straight to `main` without a pull request (`2bd14b74`). A guard had refused a whole compound command, so the branch checkout inside it never ran either, and the next command committed and ran `git push origin HEAD` on `main`. After a command is refused, nothing in it has happened: check `git branch --show-current` before running the rest again.

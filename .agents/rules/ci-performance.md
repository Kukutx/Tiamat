---
path: ".github/workflows/**"
---

# CI/CD, build and test efficiency

Applies when adding or changing CI/CD, the build and release chain, the test strategy or runners, or automated gates, and when reviewing how long they take. An ordinary local implementation still picks the smallest related verification and does not load the whole-repository flow because of this page. Commands, project boundaries and existing gates follow the current workflows, the `tools/` scripts and each game's `project.godot` and `export_presets.cfg`.

## P0 — speed does not break correctness or release safety

- Speed is not bought by deleting a necessary test, missing an affected consumer, swallowing errors, retrying until green without a basis, `continue-on-error`, lowering a coverage requirement, weakening the rule that an `ERROR:` or `SCRIPT ERROR:` line fails a Godot step, or loosening a safety or release gate. Before moving an existing required gate or changing how often it runs, prove equivalent coverage; a change of release policy follows the separate authorization boundary of `.agents/rules/project.md`.
- A reused verification result or build artifact must match the commit, the build inputs, the configuration, the engine and tool versions and the target that are being verified, and its origin must be trustworthy; a result from an old commit, a different configuration or an untrusted pull request is not a basis for a release. An export may stand in for a repeated import or validation only when it gives equivalent evidence; it does not stand in for the separate test, schema, configuration or release safety checks.
- Cancelling outdated runs applies only to verification and builds that can be interrupted safely. Publishing, a tag push and package uploads have side effects and do not copy the `cancel-in-progress` of a pull request; first confirm the concurrency group, idempotency and recovery after an interruption, so that concurrent runs do not overwrite each other and no release is left half done.

## Minimum verification

When a workflow changes, run the workflow assertions in `tools/repository.test.js` (`node --test "tools/*.test.js"`, also part of `node tools/validate.js`).

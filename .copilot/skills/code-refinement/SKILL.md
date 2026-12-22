---
name: code-refinement
description: "Review staged files against four quality angles (simplification, reuse, efficiency, altitude), apply the fixes, and fix linting issues. Use to clean up staged work before review or commit. Unlike code-review, this one edits the code: it applies refactors, runs the linter, and fills test gaps."
---

# Code Refinement

Improve the quality of the staged changes, then fix what you find. This is not
a bug hunt: correctness review is `code-review`'s job.

## Phase 1: review against four angles

Run `git diff --staged` to get the changes under review. That diff is the
scope for every angle below.

Cover all four angles. One pass by you is the default, because every subagent
has to rebuild the context you already have. Subagents (Claude Code's Agent
tool, or your CLI's equivalent) are worth that cost when the diff spans areas
that each need a lot of separate reading, more than you can hold well at once.
Split the work by area of the codebase, give each agent the diff for its area
and all four angles, run them on a mid-tier model (Claude: `sonnet`), and tell
them to report findings without editing, so that fixes don't collide.

Each finding needs a file, a line, a one-line summary, and the concrete cost:
what is duplicated, wasted, or harder to maintain.

### Simplification

Confirm the changes adhere to KISS, DRY, and YAGNI, and that Clean Code
standards are met (clear, consistent naming and comments where needed). Flag
unnecessary complexity the diff adds: redundant or derivable state, copy-paste
with slight variation, deep nesting, dead code left behind. Name the simpler
form that does the same job.

### Reuse

Check for opportunities to use established framework utilities, composables,
or library functions instead of hand-rolled logic. If the staged code
reimplements behavior that the project's framework or core libraries already
provide, flag it and name the existing alternative to call instead. This covers
the UI framework too: flag custom CSS or hand-built HTML that duplicates a
component or utility class the framework already ships. Before concluding
nothing existing covers the change, grep shared/utility modules and files
adjacent to it; a reuse finding names the existing alternative and its path.

### Efficiency

Flag wasted work the diff introduces: redundant computation or repeated I/O,
independent operations run sequentially, blocking work added to startup or hot
paths, and long-lived objects built from closures or captured environments,
which keep the whole enclosing scope alive for the object's lifetime. Name the
cheaper alternative.

### Altitude

Check that each change fixes the root cause at the right depth rather than
patching a symptom with a fragile bandaid. Special cases layered on shared
infrastructure are a sign the fix isn't deep enough: prefer the simpler, more
general change to the underlying mechanism over adding special cases, and name
that change.

## Phase 2: apply the fixes

Dedup findings that point at the same line or mechanism, then fix each
remaining one directly. Skip any finding whose fix would change intended
behavior, require changes well outside the staged diff, or that you judge to
be a false positive; note the skip rather than arguing with it.

## Phase 3: lint and tests

Run the project's linter and fix what it reports on the code this change
touches. Discover the command from package scripts, a Makefile, CI config, or
pre-commit config; if the project has no linter, note that and move on. Use a
lint-suppression comment (e.g. eslint-disable, noqa, @ts-ignore) only when the
rule is wrong for that line, and justify it in the code.

Add tests for new or modified behavior that has none, and update tests the
change makes wrong. Then run only the tests that exercise the code in the diff
or your fixes. Leave the full suite, and UI or end-to-end suites the change
doesn't reach, to CI: the code will change again during review, so a full run
here is slow and soon out of date. If the project has no CI, say in the summary
that the full suite still needs a run.

You are done when each finding is fixed or skipped with a reason, and lint and
those tests pass or you have reported why they don't. Finish with a brief
summary: what was fixed, what was skipped, and which tests ran. If the code was
already clean, say so.

Do not stage, commit, or push. Leave every change in the working tree: the
review loop stages what it needs on its own, and the commit is the developer's
call.

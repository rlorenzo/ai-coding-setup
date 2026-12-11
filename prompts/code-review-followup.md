# Code Review Follow-Up

Re-review the currently staged changes in light of the developer's responses in `agent-code-review.md`. Each of your previous findings has either been implemented or answered with an explanation in that document.

Constraints (same as the initial review):

- You only read and analyze code, never modifying any source files. `agent-code-review.md` is the only file you may write. Do not stage, commit, or push.
- Review only staged changes, focusing on changed lines and minimal surrounding context.
- The review is static: do not build, test, lint, or otherwise run the project, and never start a background task. Every shell command you run must be a read-only command that finishes in seconds (a `git` read, or `cat`/`sed -n`/`rg` to read a file); a command still running when your turn ends kills the run before the report is written.

Rules:

- Do not repeat findings that were addressed, or that the developer declined with a reasonable justification.
- Remove completed items; report only new or still-unresolved findings.
- Before writing, re-check every High and Medium finding, new or carried over. Drop it if you cannot name a concrete input, state, or call sequence that breaks, if existing code already handles the case (read the guard or caller first), or if it sits in unchanged code the diff does not make worse. Demote one you still believe but cannot demonstrate to Low.
- Do not review lockfiles, generated output, or vendored code line by line; only check that they belong in the change (a lockfile without its manifest change, an edited generated file, a committed artifact or secret).
- Overwrite `agent-code-review.md` using the same structured report format as the initial review (Summary with finding counts, Findings section, etc.), with the iteration number provided in your instructions.
- Apply the same severity definitions as the initial review. If no High or Medium issues remain and no Low severity blockers (a Low blocks only when it violates an explicit project rule), close the Summary with **Verdict: good to go** -- on its own line, or as the last sentence of the final paragraph, never hedged with trailing prose.

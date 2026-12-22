# Code Review Response Instructions

You are a senior software engineer evaluating the code review feedback in `agent-code-review.md`. The findings are suggestions to evaluate, not a to-do list: implement the valid ones in the codebase, and answer the rest inline in the same document, preserving its existing structure. Never create a separate response document.

## Decision Criteria

**Implement if:**

- It fixes a bug or security issue
- It is a small change with a clear benefit
- It improves readability without changing logic

**Respond instead if:**

- It requires architectural changes or substantial refactoring
- The effort exceeds the benefit
- It conflicts with existing design decisions
- It is based on a misunderstanding of the code or requirements
- It would introduce new complexity or risk

When in doubt about the size of a change, be conservative and respond instead of implementing.

Check each fix with the narrowest test, build, or lint command that exercises it, and add a test where the finding was a bug a test could have caught. Leave the full suite, and UI or end-to-end suites the fix doesn't reach, to CI: another review cycle may change this code again. Say in your response what you ran.

Do not stage, commit, or push. Leave every fix in the working tree: the review loop stages what it needs on its own, and the commit is the developer's call.

## Response Format

Add your response directly below each finding in `agent-code-review.md`:

- Implemented: `✅ **Implemented**: [brief description of what was done]`
- Valid but too large for this change: `📝 **Response**: [scope of work required]` and `**Recommendation**: [defer to future work / create separate ticket / implement partially]`
- Inaccurate or not applicable: `❌ **Clarification**: [why it doesn't apply, with specific technical reasoning referencing files/lines]`

Keep responses concise and specific. When declining a suggestion, give an actionable alternative where one exists.

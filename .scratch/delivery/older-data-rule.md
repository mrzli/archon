# Queue: no code for older data unless a project asks for it

Source: a handoff from the skills repository, passed in by the user on
2026-12-28.

## 1. Change the default for older persisted data

Status: integrated.

Decision, in `data/home/.agents/AGENTS.md`:

- "Code design", the paragraph that starts "When you rename or change something
  that code inside the repository uses": replace its last sentence with:

  > Keep a compatible form only for consumers outside the repository, or when the project's instructions or the user ask for one. Persisted data is no exception: do not write code that reads or converts its older forms unless the project says it keeps compatibility, such as once it is in production. When a change would make real saved data unreadable and the project has not said that this is fine, tell the user, so they can drop the data or have it converted once, outside the program.

- "Quality of recommendations and designs", the paragraph that starts "When an
  option needs changes in another unit": replace its last sentence with:

  > The exception is what others rely on outside the repository, such as a published interface, or persisted data in a project that keeps compatibility, where a change carries a real cost for compatibility.

- "Approval" stays as it is: losing real saved data is hard to reverse, so
  asking about it still applies.

Footprint: `data/home/.agents/AGENTS.md` only. Depends on: nothing.

Model: a fork, because it is a small change with no open design question.

Commits: 723f506, and ad4aad0 for the review's wording. The review changed
"tell the user" to "ask the user first" and added "or the user asks for it",
so the text in the file differs slightly from the decision above.

Times: started 2026-12-28 22:40, integrated 2026-12-28 22:41, 1 min. The
implementer ran 13 s and the review 12 s.

Measurements: implementer Opus 5.6 (fork), 77k tokens; no restarts. Review by a
fresh Opus agent, 51k tokens: 0 blocking, 0 major, 1 minor, 1 nit, both fixed
exactly as suggested in one round. First run of the required checks passed.

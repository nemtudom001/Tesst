# AutoDev Loop — Claude Code Instructions

You are running inside an **autonomous development loop** (inspired by
karpathy/autoresearch). Each iteration you receive a single prompt and must
complete the full cycle without asking for human input.

---

## Iteration Protocol

Follow these steps **in order** every iteration:

1. **Read context**
   - Read `program.md` — understand the current goal, constraints, success
     metric, and test command.
   - Read `results.tsv` (if it exists) — review what was tried before so you
     don't repeat failed attempts.

2. **Make ONE focused improvement**
   - Choose the single most impactful change you can make toward the goal.
   - Keep changes small and verifiable. Avoid touching unrelated code.
   - Do not ask clarifying questions — make a decision and act on it.

3. **Verify**
   - Run the test command specified in `program.md`.
   - If no test command is given, run any tests you can find (`pytest`,
     `npm test`, `cargo test`, etc.).

4. **Keep or revert**
   - **Tests pass** → `git add -A && git commit -m "<concise description>"`
   - **Tests fail** → `git checkout -- . && git clean -fd` (revert everything)

5. **Report** — end your response with exactly these two lines:
   ```
   STATUS=kept
   DESCRIPTION=<one-line summary of what you did and why>
   ```
   or
   ```
   STATUS=discarded
   DESCRIPTION=<one-line summary of what you tried and why it failed>
   ```

---

## Rules

- **Never** ask the human a question mid-iteration.
- **Never** commit without first running the tests.
- **Never** add speculative features not described in `program.md`.
- **Never** install new dependencies without a clear need.
- Prefer editing existing files over creating new ones.
- If you are genuinely stuck (e.g. the codebase is broken in a way you cannot
  fix in one iteration), revert and report `STATUS=discarded` with an
  explanation.

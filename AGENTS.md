# RateUmi

Native iOS and Android currency converter. Keep behavior consistent across both apps. Maintain English, Japanese and Simplified Chinese for visible text. Never commit credentials, signing material, generated builds or private test data.

## Delivery

- Fetch origin. Use one task, one branch based on origin/main, one worktree and one PR. Check open work first. Give each concurrent writer an isolated worktree. Reviewers are read-only.
- Test the affected behavior. Cover rounding, stale rates, offline fallback and saved records where relevant. Compare both engines when calculations or fixtures change. Update the README when setup or behavior changes.
- For a user-facing change (including bug fixes, UI and noticeable performance changes), prepare the affected platforms before opening the PR. Write short English instructions about what to try, based on the change. For iOS add a new ios/testflight/<unique-slug>.md. For Android run `python scripts/prepare-android.py "What to try"`. Internal refactors, docs and test-only edits do not ship unless requested.
- For code changes, self-review the diff against origin/main with the authoring tool's review feature and fix verified issues. Get one independent, read-only review in parallel with CI. Codex authors use Gemini, Gemini authors use Codex. Use a fresh independent reviewer if unavailable. Use medium effort normally and extra-high for calculations, networking, persisted data, security or release automation. Small low-risk changes can skip cross-review. Docs and comments alone skip both.
- For UI changes, exercise the changed interactions and inspect actual rendered screenshots on each affected platform. Show them to the owner for approval before merging. Respect any explicit hold.
- Recheck affected behavior after fixes. Link relevant issues. Once required checks pass and findings are resolved, merge with a merge commit unless approval is pending. Update local main by fast-forward, remove only this task's clean merged worktree and branch, and verify remote cleanup. Leave unrelated work alone.
- Report review tools, effort, findings or skips, checks, PR and internal distribution status. Verify each release in its store. Do not submit for store review, publish to production or add outside testers without explicit authorization.

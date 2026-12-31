# RateUmi

Native iOS currency converter. Maintain English, Japanese and Simplified Chinese for visible text. Never commit credentials, signing material, generated builds or private test data.

## Delivery

- Fetch origin. Use one task, one branch based on origin/main, one worktree and one PR. Check open work first. Give each concurrent writer an isolated worktree. Reviewers are read-only.
- For iOS code, run `bash scripts/check-ios.sh` on dev-01 before opening the PR. Routine PR checks run on Linux. Use the `ios-mac-checks` label or manual iOS PR run for a Mac build when needed.
- Test the affected behavior. Cover rounding, stale rates, offline fallback and saved records where relevant. Update the README when setup or behavior changes.
- For a user-facing change (including bug fixes, UI and noticeable performance changes), prepare the TestFlight notes before opening the PR. Write short English instructions about what to try, based on the change. Add a new ios/testflight/<unique-slug>.md. Internal refactors, docs and test-only edits do not ship unless requested.
- For code changes, self-review the diff against origin/main with the authoring tool's review feature and fix verified issues. Get one independent, read-only review in parallel with CI. Codex authors use Gemini, Gemini authors use Codex. Use a fresh independent reviewer if unavailable. Use medium effort normally and extra-high for calculations, networking, persisted data, security or release automation. Small low-risk changes can skip cross-review. Docs and comments alone skip both.
- For UI changes, exercise the changed interactions and inspect real screenshots in x86Sim on dev-01. Show them in chat for approval before merging. Reuse approval for the same UI. Do not add temporary screenshot workflows. Respect any explicit hold.
- Recheck affected behavior after fixes. Link relevant issues. Once required checks pass and findings are resolved, merge with a merge commit unless approval is pending. Update local main by fast-forward, remove only this task's clean merged worktree and branch, and verify remote cleanup. Leave unrelated work alone.
- Report review tools, effort, findings or skips, checks, PR and internal distribution status. Verify each release in App Store Connect. Do not submit for store review, publish to production or add outside testers without explicit authorization.

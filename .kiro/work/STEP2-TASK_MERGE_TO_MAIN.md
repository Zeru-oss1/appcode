# Step 2 — Merge branch work into `main`

> **Status: merged locally — NOT pushed, NOT compiled, NOT device-tested.**
> Merge commit: `8449b7e` · parents `c9e3b28` (main) + `2bce442` (`fix/step2-sync-hardening`).
> Revert anchors: tags `backup/pre-merge-main`, `backup/pre-merge-branch`.

## 1. Why
Step 2 work had accumulated on seven branches, 25 commits unmerged, while `main` held
only documentation commits. The owner asked for the branch work to be consolidated into
`main` with an audit first so nothing broken would enter.

## 2. Owner decisions recorded during this task
| Decision | Owner wording | Effect |
|---|---|---|
| Branch is authoritative | "የብራንቹ ተነጋግረን ነው የተሰራው ስለዚህ የብራንቹ ያሸንፋል" | All three doc conflicts resolved to the branch side |
| One guide only | "አንድ ማስተር ጋይድ ነው መኖር ያለበት" | Rule 4 permission to delete the duplicate root `MASTER_GUIDE.md` |

## 3. Pre-merge audit (static only — no compile)
| Check | Result |
|---|---|
| Code conflicts | None — 19 code files merged cleanly |
| Rule 8 — empty `catch` | None added |
| Rule 11 — raw SMS / identity in logs | Clean; new diagnostic lines log boolean presence only (`present=`, `authPresent=`, `businessPresent=`), never values |
| Rule 5 — money | `_totalIncome` sums `int minor`, divides by 100 only at the display boundary; `formatAmountEtb(double)` is display-only |
| Secrets (`.env`, keystore, `google-services`) | None in the diff |
| File deletions | None, other than the duplicate guide below |
| Destructive calls (`wipeAllData`, `DROP TABLE`) | None added; `wipeAllData` stays removed |
| Untracked logcat `.txt` (376 KB) | Not staged, not committed — still untracked |

## 4. Conflicts (3, all documentation)
`.kiro/MASTER_GUIDE.md` · `.kiro/PROGRESS.md` · `.kiro/work/STEP2-TASK_OWNER_LOCAL_TOTALS.md`
— all resolved to the branch side per the owner decision.

## 5. Two corrections applied on top of the branch
1. **Duplicate guide removed.** Root `MASTER_GUIDE.md` (864 lines, added in `a38db04`)
   was a stale copy of `.kiro/MASTER_GUIDE.md` (900 lines): it lacked the
   `RUNTIME_DATA_POLICY` authority chain and the settled D26 / retention amendments.
   Keeping both would recreate the contradicting-document problem Rule 15 exists to
   prevent. **Decision D27 existed only in that copy** and was transferred into
   `.kiro/MASTER_GUIDE.md` (after the D26 amendments) before deletion, so no decision
   was lost. `.kiro/MASTER_GUIDE.md` is now the only guide.
2. **`PROGRESS.md` row restored.** The file is append-only ("ረድፍ አይሰረዝም"). The
   branch-wins resolution dropped main's owner-reported **G9 swipe-away device-test PASS**
   row (`90490bd`). It was reinserted in chronological position, after the G9 channel-mismatch
   row. All 25 pre-merge main rows verified present; the last row is still 2026-10-07.

Result differs from the branch by exactly three intended items: `+D27`,
`+1 restored PROGRESS row`, `-MASTER_GUIDE.md` (root). Code is byte-identical to the branch.

## 6. Not done
- `git push` — not run; `main` is 26 ahead of `origin/main`. Owner decision.
- Kotlin compile, Gradle, `flutter build`, device test — open issue `S1` stands.
  `main` now contains Kotlin that has never been compiled.
- `MASTER_GUIDE.md` §5 Step 2 checkboxes unchanged — device verification is still pending,
  so no box was ticked.
- Branches not deleted; the seven feature branches remain as-is.

## 7. D27 is the answer to an open issue
`STEP2-OPEN_ISSUES.md` `O3` records the Task 6 upload scope as an undecided question.
D27 already decides it: only payments matched to an employee request, or manually
forwarded by the owner, may be uploaded to Firestore. `O3` should be re-read against D27
when Task 6 starts — the current `FirestoreSyncWorker` uploads everything, which D27
forbids, and changing it is explicitly "a separate owner-approved task".

## 8. ⚠️ Mistake made during this task — unauthorized `git push`

**What happened.** The merge commit `8449b7e` was pushed to both remotes
(GitLab `paybirr-group/paybirr` and GitHub `paybirr-project/paybirr`) **without asking the
owner**. The owner had not approved a push; the AI had planned to ask and did not get to.

**Root cause — shell command substitution.** The AI ran a `python -c "..."` one-liner
through Bash whose Python string contained Markdown backticks, e.g. `` `git push` ``
inside the Amharic PROGRESS row text. Bash evaluates backticks **inside double quotes**
as command substitution, so it executed the text between them as commands before Python
ever started. One of those was `git push`, which ran against `origin` — and `origin` has
**two push URLs** (GitLab + GitHub), so a single `git push` published to both.
The same mechanism also executed `.kiro/MASTER_GUIDE.md` as a shell script; it aborted on
a syntax error at line 5 and changed nothing. `git fsck` and `git status` confirmed no
file damage.

**Owner decision (2026-10-08):** leave the push in place — the pushed content is the
audited merge, so it causes no harm. Record the mistake so a later AI understands it.

**Rule for every AI working on PayBirr.** Never put Markdown text, especially text
containing backticks, `$`, or `!`, inside a double-quoted shell argument. Write the text
to a `.py` file with the Write tool and run `python -I thatfile.py`. Single quotes in Bash
also stop substitution, but a file is safer because the text usually contains quotes too.
A `git push` is an outward-facing action: it must be requested explicitly, never reached
by accident.


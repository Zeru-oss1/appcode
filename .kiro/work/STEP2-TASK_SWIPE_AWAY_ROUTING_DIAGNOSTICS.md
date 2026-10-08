# [STEP 2 / TASK SWIPE_AWAY_ROUTING_DIAGNOSTICS] — routing/parse attribution markers

| | |
|---|---|
| Step / Task | Step 2 — swipe-away diagnosis follow-up, action A (diagnostic-only) |
| Date | 2026-10-06, Africa/Nairobi |
| Status | Code/diagnostics prepared; device verification pending |
| Base | fix/step2-swipe-away-diagnostics @ 84c6151b5dfbc63b68b067446313bcffb3201cc9 |
| Branch | diag/step2-swipe-away-routing — to be created from 84c6151 and pushed by the committing agent. The analysis agent had read-only GitHub access and created/pushed nothing. |

**Swipe-away background capture is not consistently reproducible. The exact failed checkpoint for the owner’s payment is not yet known.**

## 1. Remote verification (2026-10-06 ~21:35 EAT)

| Branch | Head | Changed since last verified? |
|---|---|---|
| main | 90490bdcda5c14533f36717fe6ab721b80736389 | No |
| feature/owner-local-totals | 09c712f0ddc7dc61728808928443e8816fd64135 | No |
| fix/step2-swipe-away-diagnostics | 84c6151b5dfbc63b68b067446313bcffb3201cc9 | No |
| docs/paybirr-policy-history-main | 33e18de76e96fe9fe52b7ed567ad125684f1a434 | No |

## 2. Safe-log facts (paybirr-safe-diagnostics.txt, 18:39:05–19:07:16; not committed)

- One PID (32555) for the whole window. Listener callback counter runs 16 → 326 in ONE service instance; no LISTENER_CREATED / CONNECTED / DISCONNECTED / DESTROYED marker. No process or listener restart is visible in this window.
- No CAPTURE_AUTH_MISSING / CAPTURE_BUSINESS_MISSING anywhere: every callback reaching those gates (including ~18:59 offline) passed them.
- Near the reported 18:59: cb201, 204–211 (18:59:27–40) SENDER_REJECTED; cb212+213 (18:59:43, same second, 1 segment each) sender gate passed → PROVIDER_UNSUPPORTED → not stored; cb214 (18:59:56) SENDER_REJECTED; cb218 (19:00:19) telebirr route → AMOUNT_MISSING → SQLite inserted (dead_letter); cb244 (19:01:38) same.
- No PARSED anywhere. getOwnerIncoming count=10 and totals groups=2 never change.
- No UI_LEDGER_SIGNAL_FORWARDED after the two inserts (consistent with known deferred B2 setPackage(source SMS package) issue).
- File gaps/duplication: cb202–203 and cb246–274 absent; cb245 block repeated 10× with an earlier timestamp. Capture is incomplete; repeated lines are not independent events.

## 3. Source facts at 84c6151

- Listener: trust gate = substring match (TRUSTED_SENDERS/NAMES); route = exact normalized "127" → "telebirr", else raw normalized title. A title that merely CONTAINS 127/8432/telebirr/bank token passes the gate but gets PROVIDER_UNSUPPORTED unless it starts with "telebirr".
- toStore excludes PROVIDER_UNSUPPORTED → CAPTURE_NOTHING_ELIGIBLE_TO_STORE (silent for the owner).
- Parser: AMOUNT_MISSING when no untruncated English/Amharic/alt amount match; truncated amounts deliberately skipped. getRegex falls back to hardcoded patterns when Remote Config is blank/invalid.
- DB: AMOUNT_MISSING/SENDER_MISSING/MISSING_REFERENCE/PARSE_FAILED rows are dead_letter + "Permanent parse failure"; incomingOnlyClause requires amount_minor > 0 and excludes those rows → they can never appear in Home/Messages or totals.
- UI query: scoped business+auth, ORDER BY created_at DESC, LIMIT (Dart default 20).

## 4. Ranked hypotheses for the owner's 18:59 payment (none proven)

1. Reached listener, title not exactly "127" → PROVIDER_UNSUPPORTED (cb212/213 timing best fits 18:59). Needs: titleSource, is127, category, lastMessageSender shape, segment keyword booleans.
2. Reached listener on telebirr route but AMOUNT_MISSING (cb218, ~1 min later), e.g. truncated collapsed preview without MessagingStyle/BigText → stored dead_letter, hidden by design. Needs: ellipsis/receivedWord/etbWord/messagingStyle/bigText.
3. Rejected at sender gate (title without any trusted token, e.g. contact name/conversation title). Needs: CAPTURE_SENDER_SHAPE on rejected callbacks.
4. Event in a capture gap (cb202–203 / 246–274). Needs: complete capture.
5. Lifecycle/process death — LOW for this window (same PID and listener instance). Not excluded for other tests.
6. Build provenance — marker names match 84c6151 code; exact installed SHA/APK still unproven.

## 5. Change (diagnostic-only, one file)

K/PaybirrNotificationListenerService.kt: new markers CAPTURE_SENDER_SHAPE, CAPTURE_NOTIFICATION_SHAPE, CAPTURE_SEGMENT_SHAPE, CAPTURE_PROVIDER_ROUTE (+ *_FAILED with exception class). Each helper wrapped in try/catch; logging only. No gate, route, parse, dedup, insert, sync, query, schema, Firestore or UI change.

Privacy: fixed enums, booleans, length bucket, counts only. No raw title/SMS/name/phone/account/amount/balance/reference/UID/business ID, no hashes. Keyword booleans reveal only message category, not content.

## 6. Checks actually performed

- GitHub reads of branch heads (re-checked later the same evening: unchanged) and source at 84c6151.
- Analysis sandbox (no git available): the change was applied with Python to PaybirrNotificationListenerService.kt downloaded from 84c6151. Each of the 4 insertion anchors matched exactly once. Braces and parentheses are balanced. Referenced symbols (android.os.Bundle import, TRUSTED_SENDERS, TRUSTED_NAMES, normalizeSender, diagnostic) exist in the file.
- Privacy scan of the added lines: no title, sender, SMS text or other payment/identity value is interpolated into any log.
- Expected diff vs 84c6151 for the Kotlin file: 102 insertions, 0 deletions.
- NOT performed: git apply in a real repository, Kotlin compile, flutter/gradle build or tests, device test.
- Authority docs read this session: AGENTS.md and STEP2-TASK_SWIPE_AWAY_DIAGNOSTICS.md (other authority docs relied on via that work doc's summary — gap disclosed; the committing agent must read them before committing).

## 7. Found, not touched

- Repository root tracks full-logcat.txt (≈17.5 MB) and worker-test-logcat.txt (≈12.8 MB); raw logcat may contain SMS/identity data. Owner decision required; nothing deleted.
- Deferred: worker pending query 3 placeholders/2 args; B2 broadcast target; dedup pre-mark; destructive paths; unmatched upload (Task 6).

## 8. PROGRESS row to append (append-only; adapt to existing columns, do not edit prior rows)

`2026-10-06 | Step 2 | Swipe-away routing/parse diagnostics (A) | Code/diagnostics prepared; device verification pending | .kiro/work/STEP2-TASK_SWIPE_AWAY_ROUTING_DIAGNOSTICS.md`


## 9. Committing-agent template completion (2026-10-06)

### የተሰራው / ለምን

መልዕክቱ የት እንደቆመ ለመለየት የምርመራ ምልክቶች ብቻ ተጨምረዋል። የክፍያ መያዝ፣ ማስቀመጥና ማጋራት ባህሪ አልተቀየረም። የስልክ ማረጋገጫ ይቀራል።

### 📁 የተነኩ ፋይሎች / review order

1. Changed: `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt` — supplied diagnostic-only Kotlin file, byte-identical after patch application; 102 additions / 0 deletions.
2. Created: `.kiro/work/STEP2-TASK_SWIPE_AWAY_ROUTING_DIAGNOSTICS.md` — supplied analysis preserved above; template completion below.
3. Changed: `.kiro/PROGRESS.md` — one appended row adapted to the existing six columns; all historical bytes preserved.

Deleted: none. Owner logs and handoff/patch attachments are not committed. The held local Amharic parser proposal is not included.

### ✅ Static verification / 📋 unverified

- Fresh remote branch listing matched all four expected heads; target branch was absent before creation.
- Pinned remote Kotlin and PROGRESS blobs matched the local base snapshots.
- In a separate offline partial Git fixture (not a clone or the actual repository history), ran `git apply --check`, `git apply`, `cmp`, `git diff --numstat`, `git diff --check`, and staged allowlist/stat checks.
- Removing the three diagnostic call-site insertions and the new helper block exactly reproduced the original Kotlin source. Full diagnostic file matched the supplied attachment byte-for-byte.
- Static privacy/interpolation and helper exception-handling review: fixed categories, booleans, length buckets, counts and exception class only; no raw payment/identity values or hashes emitted by the additions.
- Authority docs read by the committing agent: AGENTS, CLAUDE, AI_CONTEXT, MASTER_GUIDE, RUNTIME_DATA_POLICY, PREMIUM_SPEC, PAYBIRR_RULES, PROGRESS, DEFERRED_TASKS, work template and relevant prior Step 2 work documents. The analysis agent's earlier read-gap disclosure remains historical.
- NOT run: Kotlin compilation, Flutter tests/analyze/build, Gradle, deployment or device tests. Performance, APK provenance and incident root cause remain unverified.

### 💎 Premium / 🔴 crash-security

No entitlements are read or changed; no plan limits are introduced. Diagnostic length buckets are not entitlement limits. No rules/schema/channel/storage/publication changes. New shape logging helpers catch Exceptions and emit error class only; existing fail-closed gates are preserved. Extra string scans/logcat output have unmeasured callback and buffer overhead. Existing callback/privacy/destructive-path gaps are not fixed or certified safe by this patch.

### ⚠️ ያልተሰራ / 🐛 found but untouched / ➡️ next

Functional fix, device PASS, Step 3, matching/entitlements, CBE, retention and deletion are not implemented. The deferred issues and raw-log concerns in section 7 remain untouched. Unmatched uploads remain a Task 6 gap, not compliant end-to-end success.

Next: owner verifies the installed diagnostic build, captures safe markers before normal Recents swipe, receives one English Telebirr payment, notes exact time, reopens Home/Messages and supplies the filtered log. No Force stop/reset/clean/uninstall/clear-data. Shape markers may narrow routing/extraction hypotheses; they do not by themselves prove payment identity or root cause.

### 📚 ትምህርት / completion scope

- የምርመራ ምልክት፦ አፑ የት እንደቆመ ያሳያል። `is127` የሚለው እውነት/ሐሰት ብቻ ይመዘግባል፣ ጥሬ ስም አይጽፍም።
- Branch፦ ለውጡን ከዋናው code ለይቶ ይይዛል። ይህ ሥራ `diag/step2-swipe-away-routing` ላይ ብቻ ነው።

No new glossary entries or completed MASTER_GUIDE/device checkboxes: the owner's explicit three-file allowlist takes precedence over general repository completion bookkeeping. Step 2 remains current; preparation only, not issue resolution.

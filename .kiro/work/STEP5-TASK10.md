# STEP 5 / TASK 10 — Payment History (owner Messages page)

| | |
|---|---|
| **Step / Task** | Step 5 / Task 10 — Step 2 of 4 (owner-approved plan, 2026-11-13) |
| **ቀን** | 2026-11-13 |
| **ሁኔታ** | 🔄 Step 2 code written (not run, not phone-tested) · Steps 3–4 not started |
| **የሰራው** | Reason (AI) |
| **Base** | `main` `5f79561` (contains PR #11 / Task 4 B) |

## 1. የተሰራው — በቀላል ቋንቋ

በ«መልዕክቶች» ገጽ ላይ ያለው የፈረንጅ calendar በኢትዮጵያ ቀኖች ዝርዝር ተተክቷል (ዛሬ፣ ትናንት፣ ጥቅምት 28፣ 2019 ዓ.ም. …)። ዝርዝሩ ስንት ቀን እንደሚያሳይ ከ `Entitlements.retentionDays` ይነበባል፤ የPremium ተጨማሪ ቀኖች ለFree ተቆልፈው ይታያሉ። ማጣሪያ ቁልፎቹ የዋና ገፁን ቃላት ይጠቀማሉ፦ «ሁሉም · ተረጋግጧል · ግምገማ የሚፈልግ · ያልተጋሩ»። ቀን ሲመረጥ የገቢ ካርዱ የዚያን ቀን ገቢ ያሳያል።

## 2. ለምን አስፈለገ

የቀድሞው calendar የፈረንጅ ነበር፣ ከ2024 ጀምሮ ሁሉንም ቀኖች ይከፍት ነበር (`notifications_log_page.dart` `_pickDate`)፣ ማጣሪያዎቹ አሮጌ ቃላት ነበሩ («የተላለፉ / ያልተላለፉ»)፣ ቀን ሲመረጥም ካርዱ የዛሬን ገቢ ብቻ ያሳይ ነበር።

## 3. Owner decisions applied (2026-11-13)

- Step 2 time basis (historical): list grouped by `source_event_time` (fallback `created_at`); totals by `created_at`. **D-R3 supersedes this:** selected day, ordering and headers now use `created_at`, as the totals already do. The payment card and detail still show bank time. See §12.
- «በመፈተሽ ላይ» (`checking`/`sent`) stays as-is; no chip of its own; shown only under «ሁሉም».
- Ethiopian calendar always; English uses the existing `EthiopianDateFormatter` month names unchanged (`Miazia`, `Pagumen` kept on purpose — other pages use the formatter).
- Shared widgets: new behaviour is opt-in (`ownerStateChips`, `incomeTitle`, `incomeUnknown`); defaults keep the old output for every other user.
- Old Task 10 plan items dropped/moved: «ለመጋራት እየጠበቀ / በሂደት / አልተሳካም / በስልኩ ብቻ» dropped (not in code); 7/14 toggle → replaced by the day list; deletion warning → retention work (nothing is deleted today); «ያልተጠናቀቁ» + «ስለ Premium» → Step 4; native range/cursor read → Step 3.

## 4. 📁 የተነኩ ፋይሎች

| | ፋይል | ምን |
|---|---|---|
| 🆕 | `lib/owner_screens/widgets/messages/messages_day_picker.dart` | Ethiopian day list (bottom sheet), labels |
| 🆕 | `test/task10_step2_history_days_test.dart` | day list / labels / totals rules / shared-widget defaults |
| ✏️ | `lib/owner_screens/notifications_log_page.dart` | day list, owner-state chips, picked-day totals, failed-read state (no "not all loaded" note) |
| ✏️ | `lib/owner_screens/widgets/messages/messages_search_filter_section.dart` | opt-in owner-state chips (default unchanged) |
| ✏️ | `lib/owner_screens/widgets/messages/messages_stats_strip.dart` | opt-in title + "…" loading / "ማግኘት አልተቻለም" failed read (default unchanged) |
| ✏️ | `lib/services/owner_local_ledger_service.dart` | `dayTotals(day)` + `todayTotalsOrNull()` + pure `totalsFromGroups` (same rules as `todayTotals`; `todayTotals` itself unchanged) |

Not touched: Kotlin, SQLite, `firestore.rules`, sync, `EthiopianDateFormatter`, `MessageCard`, detail sheet, Home page.

## 5. ✅ / 📋 / 🧪

| | |
|---|---|
| ✅ Verified | `dart format -o none` (parse) · `git diff --check` |
| 📋 Claimed | all code + test written; `flutter analyze` / `flutter test` / phone not run (AGENTS rule 14) |
| 🧪 Owner tests | see PR description: day list (Free 7 open + locked Premium days), Amharic/English labels, chips, picked-day income, airplane mode works, failed read → "ማግኘት አልተቻለም" |

## 6. Historical Step 2 limits (superseded by R3 in §12)

- In Step 2 the list loaded at most the latest 200 rows, so an older picked day could be partial. The day's income was already the full native total.
- In Step 2 the total and list used different clocks. After D-R3, they use the same local capture-day bounds; only the display on a card or detail can show the bank's earlier date/time.

## 7. Review (other model: GPT-6.1 Sol, 2026-11-13, read-only, on `5917d00`)

1. Blocker — while the picked day's totals were still loading the card showed «0 ብር» → **fixed**: picked day with no read result yet = «— አልታወቀም».
2. Should-fix — native `getOwnerTotals` returns `[]` when owner scope is missing, which reads as a real empty day → **not changed** (same behaviour as the existing `todayTotals`; fixing needs a scope check the owner has not approved). Told the owner; registry row proposed, not written.
3. Should-fix — the "not all loaded" note could hide wrongly (rows capped by capture time, grouped by bank time) → **fixed**: note shows whenever a day is picked and the loaded window is full; wording says «ላይጫኑ ይችላሉ» (may).

## 8. Owner corrections (2026-11-13, after review)

1. The "some messages not loaded" note is **removed**. «ማግኘት አልተቻለም» / "Could not load" shows ONLY when a local read really fails (list: with «እንደገና ይሞክሩ» = existing refresh; income card: same text). Empty day = the existing empty state. A picked day still loading shows «…», never a fake 0.
2. Offline-first: Step 2 reads only the phone's own SQLite (`getOwnerIncoming`, `getOwnerTotals`). No network, no connectivity check, no spinner waiting on the network — works in airplane mode.
3. **Server fallback for history: rejected for now (owner).** Reason: the server holds only shared payments, the phone holds all → mixing gives duplicates and wrong totals and touches sync/rules. **Not built.** Owner clarification 2026-11-13: a once-only, UI-only restore of shared payments (`offers`) on a new/cleared phone, saved as already finished, never re-synced → registered as `O127` (⏸️ owner; Option A pending his decision; no code now).
4. Market risks: midnight while the page is open (timer re-reads at the next local midnight; picked day that is no longer allowed falls back to all days) · clock/timezone changed (re-check on app resume; list always starts at the phone's today) · Pagume 5/6 + Ethiopian new year (tests) · Free→Premium on the page (entitlement stream already re-renders; 7→14 from `Entitlements`) · English locale (existing `EthiopianDateFormatter` spellings) · busy shop >200 (totals from native COUNT/SUM groups, not from loaded rows). All in `test/task10_step2_history_days_test.dart` — written, not run.
5. «በመፈተሽ ላይ»: existing card label `owner_local_ledger_service.dart` `stateLabel` → «ጥያቄ በመፈተሽ ላይ…» shown by `message_card.dart` `_stateLabel`; only under «ሁሉም», never counted as ተረጋግጧል. Nothing added.
- Review finding 2 (missing native scope returns [] = looks like an empty day): unchanged, same as today's existing total; registered as `O126` (⏸️ V2, owner 2026-11-13: never show "shop account not found"; no code now).

## 9. Review 2 (other model family: Gemini 4, 2026-11-13, read-only, on `70bcc87`)

1. Blocker — no day picked: a failed today read showed «0 ብር» → **fixed**: new `todayTotalsOrNull()` (Messages page only; `todayTotals()` unchanged for Home); strip shows «ማግኘት አልተቻለም».
2. Should-fix — failed list read skipped the picked day's totals (stuck on «…») → **fixed**: day totals re-read on every reload; stale rows/timers cleared on a failed read.
3. Should-fix — Premium ended: dropped day kept `_dayTotalsFailed` / late read; `_syncLimitToFilters` inside `setState` → **fixed** (seq bump, reset, called after `setState`).
4. Should-fix — locked-day message hidden behind the sheet → **fixed**: sheet closes first.
5. Should-fix — sheet open across midnight, tap silently ignored → **fixed**: short message + labels re-read.
6. Nit — stale docs → **fixed** (this file, PROGRESS).
7. Nit — tests → **added** loading «…», English «Could not load», `todayTotalsOrNull` failed/empty; controller disposed; Entitlements getters. Page-level widget test with a mocked failing channel **not added** (page needs Firebase; out of this step).

## 10. Review-badge fix (owner «አዎ» 2026-11-14; base `main` `00c2c1d`)

- **Problem:** the «ግምገማ የሚፈልግ» chip badge (e.g. 7) counted every loaded review payment; opening a card changed nothing, so the number never went down (not mock — real rows, `ownerStateOf`).
- **Now → after:** badge = all review rows → badge = review rows the owner has **not opened yet**. Opening a review card marks its local row id as seen in `SharedPreferences` (`owner_review_seen_v1_<businessId>`, this phone only, capped at 1000 ids). The payment stays under «ግምገማ የሚፈልግ» with its label; a new review payment raises the badge again.
- **Files:** 🆕 `lib/services/review_seen_service.dart` · ✏️ `lib/owner_screens/notifications_log_page.dart` (`_reviewCount`, `_openDetailSheet`, load on open) · 🆕 `test/review_badge_seen_test.dart`.
- **Not touched:** Kotlin, SQLite, `firestore.rules`, sync, Home, shared widgets, card/detail sheet, payment states.
- ✅ `git diff --check` · 📋 tests written, not run (AGENTS rule 14; `dart` not on the AI machine, so `dart format` not run either) · 🧪 owner: open one review card → badge 7 → 6; restart app → stays 6.
- **Gemini 4 Carbon review (`google/gemini-4-carbon`) — all 5 findings fixed:**
  1. Another shop's seen ids can never be used: `seenIdsFor(businessId)` returns empty unless that exact shop is loaded; `load('')` (sign-out) clears memory; page checks `_LogPageCache.currentKey` after every await.
  2. A failed/corrupt read no longer counts as loaded, so `markSeen` returns false and never overwrites the stored list; `load`/`markSeen` run one at a time (a tap during page open is kept); badge starts from the in-memory copy (no 6 → 7 → 6 flash on tab switch).
  3. Ids trimmed the same way in `markSeen` and `unseenReviewCount`; a non-String id is treated as id-less.
  4. Stored list deduplicated, blanks dropped and capped on load (insertion-ordered `Set`).
  5. +5 tests: sign-out/shop isolation, corrupt value, concurrent load+taps, whitespace/blank ids + noRequest/sent ignored, duplicate cleanup.

## 11. Owner phone test of PR #13 (2026-11-14) — findings

- **#2 «ቁጥሩ ይዘባርቃል» — real bug (in `4b9ae50` and `98163ae`; not found by Gemini):** the badge counted review rows in `_messages` = the list's current page. On «ሁሉም» the list loads 15 rows (`_pageSize`); with any chip selected it loads 200 (`_maxRows`, `_syncLimitToFilters`). So switching chips changed the counted rows → 5, 2, … → **fixed**: the badge now counts over `_reviewRows`, always read from the newest `_maxRows` rows (one extra bounded local read when the list has fewer; a failed badge read keeps the last good rows). Kotlin/SQLite untouched.
- **#1 «7 አይጠፋም»:** (a) by the approved design a seen payment **stays** in the «ግምገማ የሚፈልግ» list; only the red number goes down. (b) leaving/returning to «ሁሉም» changed the number because of #2. Sign-out does **not** delete the seen list (only memory; prefs key kept), and row ids are stable SQLite primary keys. Diagnostic count-only logs added: `[ReviewSeen] LOADED seen=N`, `MARKED seen=N`, `MARK_SKIPPED reason=…` (no id/shop/payment data).
- **#3 unseen marker on the card:** new UI → plan only, waits for owner «አዎ» (AGENTS rule: plan + approval before code).
- Hot restart re-reads Dart files from disk, so for this Dart-only change it is not the cause; the phone must be on the latest commit (owner was last seen on `4b9ae50`).
- **Gemini 4 Carbon re-review of `af4f593` (`google/gemini-4-carbon`) — 1 should-fix + 3 nits, all fixed:**
  1. `_reloadLedger` snapshots `_limit` once per read (`final int limit`), so a chip tap during a read cannot mix 15-row/200-row results or save a wrong `c.limit`.
  2. First load with a failed 200-row read falls back to the visible page's review rows (never 0 next to visible review cards); later failures keep the last good rows (`ReviewSeenService.badgeRowsAfterReload`).
  3. On first open the seen list is loaded together with the rows (same `setState`), so the badge never flashes 7 → 2; separate `_loadReviewSeen` removed.
  4. +4 tests: same count on «ሁሉም» (15-row page) and with a chip (200 rows, review rows past row 15), failed-read keeps previous, first-load fallback, `isLoadedFor`.

## 12. R3 — selected-day lookup and pagination (2026-11-25)

- The phone reads its owner/shop SQLite rows by `created_at` in `[local midnight, next local midnight)`. With no day chosen it reads the allowed retention window; list sections and full-day totals use capture time. R2's Ethiopian picker, locked days and upgrade entry remain unchanged.
- The raw page exposes 15 rows plus one lookahead. `(created_at DESC, id DESC)` is the order and cursor; equal timestamps do not skip or duplicate rows. Text, status and bank filters run on bounded raw pages, including the cached employee-name lookup. Search scans at most four raw pages per action. **Search more** remains available after zero matches if a raw continuation exists; retries resume from the last successful cursor, not the last match.
- A changed day, query, filter or account invalidates old results. A different local time range cannot reuse the previous cursor. Full-day totals and the independent review badge (newest 200 rows) are not recalculated by typing or paging. A failed list read is not an empty result.
- No new Firestore read, schema change, or change to the original incoming-payment predicate. Verification limits and owner device checks: [Retention §18](STEP4-TASK_RETENTION.md#18-r3--r4-2026-11-25).

### 12.1 Follow-up review — reuse unchanged results

- One memory-only owner/shop/session snapshot for the last list and continuation (up to 300 remembered rows), today's aggregate, one picked-day aggregate and the independent review badge (200 raw rows). The same day's callers join one read, including the default and explicitly selected Today; previous results are not taken from a different day, account or ledger revision.
- Short returns and tab changes re-use valid data; an actual long pause (five minutes) or a clock jump gets one conservative local pass. A ledger change invalidates that revision; a date/time range change or the end of a checking window invalidates the affected list or summary. A pull explicitly refreshes. The native day total reports the earliest checking change even if that item is outside the visible page. No repeated timer-driven poll and no Firestore history query.
- Read rows and summaries off the Android UI thread. The raw page and continuation still follow §12; no extra SQLite field/table or new dependency. On-device: compare an unchanged return, a new payment while away, Today selected twice, a date change and a filtered match beyond the first batch.

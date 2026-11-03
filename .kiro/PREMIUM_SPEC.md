# PayBirr — PREMIUM SPEC

**ተዘጋጀበት ቀን:** 2026-09-22
**ሁኔታ:** ACTIVE
**ግንኙነት:** ይህ የ [`MASTER_GUIDE.md`](MASTER_GUIDE.md) **ንዑስ ሰነድ** ነው። MASTER_GUIDE በየ Step ላይ ወደዚህ ያመለክታል።
**ለማን:** ይህን ፕሮጀክት ለሚሰራ ማንኛውም ሰው ወይም AI

---

## 1. ዋናው ህግ

> ### 💎 ፕሪሚየም **feature አይደለም — ውሂብ (data) ነው።**

ፕሪሚየም "በኋላ የሚጨመር ባህሪ" ተደርጎ ከተያዘ፣ Task 2–10 ን ሰርታችሁ ስትጨርሱ **ሁሉንም አፍርሶ መገንባት** ይኖርባችኋል። ስለዚህ፦

```dart
❌ ስህተት — በየቦታው መበተን
   if (isPremium) { maxDaily = 50; } else { maxDaily = 20; }
   if (isPremium) { showAwashBank(); }
   if (user.isPremium) { retention = 14; }

✅ ትክክል — አንድ ቦታ ብቻ
   final e = EntitlementsService().current;
   maxDaily  = e.dailyPaymentLimit;
   banks     = e.allowedBanks;
   retention = e.retentionDays;
```

**ውጤቱ፦** Task 6 ን ስትጽፉ ፕሪሚየም ማሰብ አይጠበቅባችሁም። `entitlements` ን ብቻ ታነባላችሁ። Task 11 (Premium) ከዚያ "ፕሪሚየም ስራ" ሳይሆን **"upgrade screen ስራ" ብቻ** ይሆናል።

### 1.1 የማይታለፍ ደንብ

> **ማንኛውም task "COMPLETE" የሚባለው §8 Definition of Done ን ካሟላ በኋላ ብቻ ነው።**
> ማንኛውም task ውስጥ ቋሚ ቁጥር (`20`, `50`, `7`, `14`, `2`) በቀጥታ መጻፍ **የተከለከለ ነው**።

---

## 2. ብቸኛው የእውነት ምንጭ (Single Source of Truth)

### 2.1 🔴 አሁን ያለው ችግር

በ codebase ውስጥ **ሶስት የተለያዩ premium flag** አሉ፦

| # | ቦታ | የሚቆጣጠረው | ማን ያነበዋል |
|---|---|---|---|
| 1 | `users/{uid}.isPremium` | ባንክ unlock፣ retention | `PaymentLimitService`, `BankFilterService` |
| 2 | `businesses/{businessId}.subscriptionTier` | **የዕለት ገደብ (20 vs 50)** | `firestore.rules` |
| 3 | `AppSession.isPremium` (client memory) | employees page ገደብ | `manage_employees_page.dart:50` |

**ውጤቱ፦** ባለቤቱ #1 ን ብቻ ከሞላ — ባንኮች ይከፈታሉ ግን **ገደቡ 20 ላይ ይቀራል**። #2 ን ብቻ ከሞላ — ገደቡ 50 ይሆናል ግን ባንኮች አይከፈቱም። አሁን **ሁለቱንም በእጅ መሙላት** ያስፈልጋል።

### 2.2 ✅ መፍትሄው — `businesses/{businessId}` ብቻ

```
businesses/{businessId}
  subscriptionTier:  "free" | "premium"     ← ብቸኛው flag
  premiumExpiresAt:  Timestamp | null       ← null = ጊዜ የለውም
  todayEventCount:   int                    ← client Firestore transaction; rules-validated (RDP-57)
  lastSyncTimestamp: Timestamp              ← same Firestore event/counter transaction (RDP-57)
```

**ለምን `users/{uid}` ሳይሆን `businesses/{businessId}`፦**

1. **Rule 18** — entitlements የንግድ (business) ንብረት ነው፣ የግለሰብ አይደለም
2. **Directive 1** — businessId ከ `auth.uid` ተለያይቷል (ownership transfer እንዲቻል)። ፕሪሚየም በ `users/{uid}` ላይ ከሆነ፣ ንግዱ ሲተላለፍ **ፕሪሚየሙ ይጠፋል**
3. የዕለት counter (`todayEventCount`) **አስቀድሞ እዚያ ነው**
4. `firestore.rules` በአንድ `get()` ሁለቱንም ያነባል — ተጨማሪ read cost የለም

### 2.3 የ Dart ንብርብር

```dart
class Entitlements {
  final int  maxEmployees;
  final int  dailyPaymentLimit;
  final int  retentionDays;
  final List<String> allowedBanks;
  final bool canManualEntry;
  final bool canExportData;
  final ReportsLevel reportsLevel;

  factory Entitlements.fromBusinessDoc(DocumentSnapshot snap);
  static const Entitlements free;      // fail-closed default
}
```

`EntitlementsService` — singleton፣ `businesses/{businessId}` ላይ አንድ `snapshots()` listener፣ `Stream<Entitlements>` ያወጣል።

> ⚠️ **Fail-closed (Rule 2)፦** doc ካልተነበበ፣ expire ከሆነ፣ ወይም field ከጠፋ → **`Entitlements.free`**። በፍጹም premium አትገምት።

---

## 3. የ Entitlements ሠንጠረዥ

| Entitlement | 🆓 Free | 💎 Premium | የሚፈጸምበት |
|---|---|---|---|
| `maxEmployees` | **1** | **2** | client + rules |
| `dailyPaymentLimit` | **20** | **50** | 🔴 **rules (server)** — client soft-check ብቻ |
| `retentionDays` | **7** | **14** | **Physical Firestore delete** by bounded owner-client cleanup + independent server-age/ownership rules፤ local SQLite D26 የተለየ policy (RDP-41 · RDP-42) |
| `allowedBanks` | Telebirr, CBE | + Awash, BOA (4 ባንኮች — ባለቤቱ 2026-11-03፣ Dashen ወጥቷል → `O95`) | client filter + rules |
| `canManualEntry` | ❌ | ❌ **V2** (D21 ☑) | field ይኖራል፣ ሁሌም `false` |
| `canExportData` | ❌ | ❌ **V2** (D22 ☑) | field ይኖራል፣ ሁሌም `false` |
| `reportsLevel` | basic | **basic** — V2 (D23 ☑) | field ይኖራል፣ ሁሌም `basic` |
| Support | community | priority | ⚙️ ops — ኮድ አይደለም |

> ✅ **የተወሰነ (2026-09-23)፦ V1 premium በ *መጠን* ብቻ ይለያያል።** የመጀመሪያዎቹ አራት ረድፎች (ሰራተኛ፣ ገደብ፣ ታሪክ፣ ባንክ) ብቻ ናቸው የሚቀየሩት።
> ሶስቱ የ*ባህሪ* ረድፎች በ `Entitlements` ውስጥ **ቦታቸው ተይዞ `false`/`basic` ይቀመጣሉ** — V2 ላይ ኮድ ሳይፈርስ `true` ይሆናሉ። **V1 ላይ ለእነሱ ምንም UI፣ ምንም screen፣ ምንም rule አይሰራም።**

**ዋጋ፦** ⚠️ **አልተወሰነም።** `299 ብር/ወር` እና `2,999 ብር/ዓመት` **ሞክ (mock) እሴቶች ናቸው** — ለ UI · ለሰነድ · ለ store listing እንደ የመጨረሻ ዋጋ አይወሰዱ (RDP-51)።

> 🔴 **የገደብ ማስፈጸሚያ ህግ፦** `dailyPaymentLimit` **በ `firestore.rules` ውስጥ መፈጸም አለበት**። client-side check ለ UX ብቻ ነው። client ብቻ ከሆነ — clock manipulation፣ app data clear፣ modded APK ሁሉም ያልፋሉ።
>
> ⚙️ **ገደቡ *ማጋራትን* ይቆጣጠራል፣ *መመዝገብን* አይደለም።** Valid owner/auth/business መስፈርቶችና የተሳካ parsing/local insertion ሲኖሩ ክፍያው local ይቀመጥ። ሙሉ ህጉ፦ [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) §8.3 (RDP-53 … RDP-57)።

---

## 4. በየ Task ውስጥ ምን ይሰራል (Per-Task Contract)

> **ይህ የዚህ ሰነድ ዋና ክፍል ነው።** MASTER_GUIDE §5 ከዚህ ጋር በ Step ይገናኛል።

### 4.1 Task 2 — Models & persistence 🔴 **ፕሪሚየም እዚህ ይወለዳል**

| | |
|---|---|
| **ይገነባል** | `Entitlements` model + `EntitlementsService` |
| **ያነባል** | `businesses/{businessId}` |
| **ለምን እዚህ** | ከዚህ በኋላ ያለው **ሁሉም** task ይህን ያነባል። እዚህ ካልተሰራ፣ እያንዳንዱ task የራሱን premium check ይጽፋል → ትርምስ |

- [x] `Entitlements` model (immutable፣ `fromBusinessDoc`) → [work/STEP4-TASK2.md](work/STEP4-TASK2.md)
- [x] `Entitlements.free` fail-closed default
- [x] `EntitlementsService` singleton + `Stream<Entitlements>`
- [x] `premiumExpiresAt` ማረጋገጫ (ያለፈ = free)
- [x] Unit tests: free default, premium valid, premium expired, doc missing, field missing

### 4.2 Task 4 — Employee payment request form

| | |
|---|---|
| **ያነባል** | `dailyPaymentLimit` · `maxEmployees` (P7/P8 fix) → [work/STEP4-TASK4.md](work/STEP4-TASK4.md) |
| **አብሮ ይሰራል** | ቀሪ ቦታ አመልካች ("14/20 ዛሬ")፣ ገደብ ሲደርስ submit መዝጋት |
| **⚠️ ወጥመድ** | `20` ብለው አይጻፉ። `e.dailyPaymentLimit` ይጠቀሙ |

> **OWNER-SET request admission:** at most 3 concurrent active PaymentRequests per employee in both tiers; lifecycle slot release does not reset daily sharing allowance. Server-enforced implementation is deferred → RUNTIME_DATA_POLICY §8.7.

### 4.3 Task 6 — Matching + atomic claims

| | |
|---|---|
| **ያነባል** | `dailyPaymentLimit` |
| **አብሮ ይሰራል** | Unmatched payment = SQLite-only. Owner Firestore transaction validates eligible matched request/exclusive claim + business entitlement/daily limit before creating PaymentEvent and incrementing counter (RDP-57 · runtime §8.7) |
| **⚠️ ወጥመድ** | **client limit ≠ server rule limit = ጸጥ ያለ 403**። ሁለቱ ከአንድ ምንጭ ይነበቡ |

### 4.4 Task 7 — Owner verification UI

| | |
|---|---|
| **ያነባል** | `allowedBanks` |
| **አብሮ ይሰራል** | verification queue በተፈቀዱ ባንኮች ይጣራ |
| **⚠️ ወጥመድ** | free ተጠቃሚ Awash event አይቶ ምንም ማድረግ አለመቻል |

### 4.5 Task 8 — Status updates

| | |
|---|---|
| **ያነባል** | `retentionDays` |
| **አብሮ ይሰራል** | የሰራተኛ ታሪክ መስኮት = entitlement፣ ቋሚ ቁጥር አይደለም |

### 4.6 Task 9 — Remote Config regex 🔴 **የባንክ ቅርጸት ሲቀየር**

| | |
|---|---|
| **ያነባል** | `allowedBanks` |
| **አብሮ ይሰራል** | የተፈቀዱ ባንኮች pattern ብቻ fetch/activate ይደረግ |
| **⚠️ ወጥመድ** | የ premium ባንክ regex ወደ free ተጠቃሚ መላክ |

የዚህ ሙሉ ዝርዝር በ §4.6.1።

#### 4.6.1 ለምን ይህ ወሳኝ ነው

ባንኮች የ SMS አጻጻፋቸውን ሲቀይሩ — **app update ሳያደርጉ** regex መቀየር መቻል አለብዎት። ያለበለዚያ ባንክ ቅርጸት በቀየረ ቁጥር Play Store review (2–7 ቀን) ይጠብቃሉ፣ በዚያ ጊዜ ሁሉ **ክፍያዎች ይጠፋሉ**።

```
Firebase Remote Config
  parser_patterns_v{N}  (JSON)
        ↓  fetch on app start + every 12h
  PatternStore  →  signature verify  →  version check
        ↓  ውድቅ ከሆነ
  hardcoded fallback patterns (በ APK ውስጥ)
```

- [ ] Remote Config key: `parser_patterns` (JSON፣ per-provider)
- [ ] `patternVersion` — ወደኋላ መመለስ (rollback) እንዲቻል
- [ ] **Signature verification** — Remote Config የተጠለፈ regex እንዳያስገባ
- [ ] Hardcoded fallback — fetch ቢወድቅ ወይም signature ቢወድቅ
- [ ] Fail-closed: አዲሱ pattern parse ካልቻለ → አሮጌው ይቀጥል
- [ ] Free vs premium: `allowedBanks` ውጭ ያሉ pattern አይጫኑ

> ⚠️ **የደህንነት ስጋት፦** Remote Config regex = **remote code-ish injection**። የተጠለፈ pattern ሐሰተኛ ክፍያ ሊፈጥር ይችላል። Signature verification **አማራጭ አይደለም**።
> ደግሞ ReDoS — catastrophic backtracking ያለው regex መተግበሪያውን ያቆማል። Pattern length + complexity cap ያስፈልጋል።

### 4.7 Task 10 — Payment history

| | |
|---|---|
| **ያነባል** | `retentionDays`, `reportsLevel`, `canExportData` |
| **አብሮ ይሰራል** | የታሪክ መስኮት፣ የ report ደረጃ፣ export ቁልፍ |

**Future Task 10 UI contract:** [Payment History specification](work/STEP2-TASK_OWNER_LOCAL_TOTALS.md#payment-history-ui-architecture-and-impact-specification) — 7/14-day controls/status-separated totals; V1 export remains disabled.

### 4.8 Task 11 — Premium ✅ **አሁን ትንሽ ነው**

ከላይ ያሉት በትክክል ከተሰሩ፣ እዚህ የሚቀረው፦

- [ ] Upgrade screen (plan ምርጫ፣ ዋጋ)
- [ ] የክፍያ መመሪያ (manual approve)
- [ ] `premium_status_card` ከ `EntitlementsService` ይነበብ
- [ ] Expire ማስጠንቀቂያ (7 ቀን ሲቀር)

**ምንም entitlement logic አይጻፍም።** ያ ሁሉ አስቀድሞ ተሰርቷል።

---

## 5. V1 vs V2 — እና መወሰን ያለባቸው

### 5.1 ✅ V1 Premium (ሲለቀቅ መስራት ያለበት)

2 ሰራተኞች · 50 ክፍያ/ቀን · 14 ቀን ታሪክ · 5 ባንኮች · priority support (ops) · manual upgrade

### 5.2 📋 V2 (target 2027)

Unlimited employees · Auto-approval · Export (PDF/Excel/CSV) · Advanced reports · 15+ ባንኮች · Chapa integration · Multi-location · Customer database · Offline mode

### 5.3 🔴 `PREMIUM_VS_FREE_FEATURES.md` ራሱን ይቃረናል

ያ ሰነድ በ **ሠንጠረዡ** ውስጥ V1 premium ብሎ ያስቀመጣቸውን፣ በ **V2 ዝርዝሩ** ውስጥ ደግሞ V2 ይላቸዋል፦

| # | ጉዳይ | ሠንጠረዡ (መስመር) | የV2 ዝርዝር (መስመር) | ውሳኔ | ☐ |
|---|---|---|---|---|---|
| **D21** | Manual Payment Entry | ✅ Premium (18) | V2 (168) | **V2** — V1 ላይ አይሰራም | ☑ |
| **D22** | Export Data | ✅ PDF/Excel/CSV (19) | V2 (166) | **V2** — V1 ላይ አይሰራም | ☑ |
| **D23** | Advanced Reports | Advanced analytics (16) | V2 (167) | **V2** — V1 `basic` ብቻ | ☑ |
| **D24** | Premium ሰራተኞች | 2 maximum (12) | Unlimited (163) | **2** (D10 ተወስኗል) | ☑ |

**✅ ተወስኗል (2026-09-23)፦ D21–D23 ሁሉም ወደ V2።** V1 premium ልዩነቱ በ *መጠን* (ሰራተኛ፣ ገደብ፣ ታሪክ፣ ባንክ) ብቻ ነው፤ በ *ባህሪ* አይደለም።

**ይህ ለ ገንቢው ምን ማለት ነው፦**

| | |
|---|---|
| ✅ **ተደርጎ** | `canManualEntry`, `canExportData`, `reportsLevel` በ `Entitlements` model ውስጥ **ይኖራሉ** — ሁሌም `false`/`basic` |
| ❌ **አይደረግም** | ለእነሱ screen፣ ፎርም፣ ቁልፍ፣ Firestore path፣ ወይም rule **አይጻፍም** |
| 🔒 **ለምን field ይያዝ** | V2 ላይ ኮድ ሳይፈርስ `true` ብቻ ይደረጋል። field ካልተያዘ V2 = አፍርሶ መገንባት |

> ⚠️ **ተጨማሪ ምክንያት — Manual Entry ለምን V1 ላይ አደገኛ ነው፦** የ PayBirr ዋና ቃል "ከባንክ SMS **የተረጋገጠ** ክፍያ" ነው። በእጅ የተጻፈ ክፍያ ግን ከማንም አልተረጋገጠም። V1 ላይ ካለ የምርቱን የመተማመኛ መሰረት ያዳክማል — MASTER_GUIDE §1.2 scope guard ይጥሳል።

---

## 6. ባለቤቱ ፕሪሚየም እንዴት ይሞላል (Manual Upgrade)

ፕሪሚየም በእጅ በ Firebase Console ይሰጣል (V1 — payment gateway የለም)።

1. Firebase Console → Firestore → `businesses` → የንግዱ doc
2. ሁለት field ብቻ፦
   ```
   subscriptionTier  = "premium"
   premiumExpiresAt  = <Timestamp>   (ወርሃዊ: +30 ቀን ፣ ዓመታዊ: +365 ቀን)
   ```
3. ጨርሷል። `EncryptedPrefs` ወይም `users/` ላይ ምንም መንካት **አያስፈልግም**

> §2.2 ከተተገበረ በኋላ ይህ **አንድ doc፣ ሁለት field** ይሆናል። አሁን ግን ሶስት ቦታ መንካት ያስፈልጋል — ያ ሊስተካከል ይገባል።

### 6.1 ማብቂያ (Expiry)

`premiumExpiresAt` ሲያልፍ `EntitlementsService` **በራሱ** ወደ free ይመለሳል — `subscriptionTier` ን መቀየር አያስፈልግም። ግን፦

> 🔁 **የባለቤቱ አዲስ ውሳኔ (2026-10-16) — የ D25 "2ኛው ሰራተኛ ይቆያል" ረድፍን ይተካል፦** ፕሪሚየም ሲያልቅ **መጀመሪያ የተገናኘው ሰራተኛ ይቆያል፣ 2ኛው ይወጣል**፤ ባለቤቱ "ወደ ነፃ ተመልሰዋል" + የነፃ/ፕሪሚየም ልዩነት ካርድ ያያል። ገና አልተተገበረም → `SIDE_TASKS.md` `O54`። ሌሎቹ የ D25 ረድፎች (ታሪክ · 20 · ባንኮች) እንዳሉ ናቸው።
>
> ✅ **ተወስኗል (D25 — 2026-09-23):** ወደ free ሲወርድ፦
>
> | ጉዳይ | ባህሪ |
> |---|---|
> | 2ኛው ሰራተኛ | **ይቆያል** (grandfather) — ግን **አዲስ መጨመር አይቻልም** |
> | የ8–14 ቀን Firestore ታሪክ | Free ሲሆን trusted age 7 ቀን ያለፈው **በowner-client physical delete** ይጠራ፤ local ledger በራሱ D26 policy ይያዝ (RDP-42) |
> | የዕለት ገደብ | ወዲያውኑ ወደ **20** ይመለሳል |
> | ባንኮች | Awash/BOA ወዲያውኑ ይቆለፋሉ |
>
> **Grandfather ትግበራ፦** `maxEmployees` ን ለማስፈጸም የሚጠቀመው ህግ **"አዲስ ጨምር" ላይ ብቻ** ይሁን —
> `if (currentEmployeeCount >= e.maxEmployees) block();` ← ይህ ነባሩን አያባርርም። ☑
> `firestore.rules` ላይም ተመሳሳይ፦ የ employee **create** ብቻ ይገደብ፣ ነባር employee doc **read/update** አይገደብ።

---

## 7. ❌ Anti-patterns — እነዚህን አታድርጉ

| # | ስህተት | ለምን |
|---|---|---|
| A1 | `if (isPremium) x = 50; else x = 20;` በየቦታው | ገደቡ ሲቀየር 20 ቦታ መቀየር |
| A2 | ከአንድ በላይ premium flag | አሁን ያለው ችግር — §2.1 |
| A3 | client-only limit enforcement | clock/data-clear/modded APK ያልፋሉ |
| A4 | ቋሚ ቁጥር (`kFreeLimit = 25`) | ከሰነዱ ይለያያል — አሁን እየሆነ ያለው |
| A5 | `debugSetPremium()` በ production | Firestore አያነብም |
| A6 | premium ሲጠፋ premium መገመት | Rule 2 fail-closed ይጥሳል |
| A7 | premium check በ UI widget ውስጥ | service ንብርብር ላይ ይሁን |

---

## 8. Definition of Done — በየ Task

> ማንኛውም task "COMPLETE" ከመባሉ በፊት እነዚህ **አራቱም** መመለስ አለባቸው፦

- [ ] **1.** ይህ task የትኞቹን entitlements ያነባል? (ወይም "ምንም" — በግልጽ)
- [ ] **2.** ሁሉም ከ `EntitlementsService` ተነብበዋል? ቋሚ ቁጥር የለም?
- [ ] **3.** ገደብ የሚያስፈጽም ከሆነ — `firestore.rules` **ተዘምኗል እና ተዘርግቷል**?
- [ ] **4.** Test አለ? (free path + premium path + expired path)

---

## 9. 🔴 አሁን በኮድ ውስጥ ያሉ ጉድለቶች

እነዚህ ከዚህ spec በፊት የተጻፉ ናቸው — ሊስተካከሉ ይገባል፦

| # | ጉድለት | ፋይል | ክብደት |
|---|---|---|---|
| P1 | `kFreeLimit = 25`, `kPremiumLimit = 60` — ትክክለኛው 20/50 | `payment_limit_service.dart:58-59` | 🔴 |
| P2 | ገደቡ **በቀን አይደለም** — በ retention window ጠቅላላ ነው | `payment_limit_service.dart:81` | 🔴 |
| P3 | `users/{uid}/payments/` — **ሶስተኛ** የክፍያ path | `payment_limit_service.dart:155` | 🔴 |
| P4 | `.add()` auto-ID — **Rule 19 idempotency ይጥሳል** | `payment_limit_service.dart:155` | 🔴 |
| P5 | ገደብ ሲደርስ ክፍያው **ይጣላል** — local fallback የለም | `payment_limit_service.dart:150` | 🔴 |
| P6 | premium ተጠቃሚ **ውሂብ ያጣል** — cutoff የሚሰላው listener ከመቀስቀሱ በፊት ነው | `payment_limit_service.dart:119,133` | 🔴 |
| P7 | `_freePlanLimit = 2`, `_premiumPlanLimit = 4` — ትክክለኛው 1/2 | `manage_employees_page.dart:32-33` | 🟠 |
| P8 | `debugSetPremium()` በ production ገጽ | `manage_employees_page.dart:50` | 🟠 |
| P9 | ሶስት premium flag | §2.1 | 🔴 |
| P10 | Local SQLite **አይሰርዝም** — `is_expired = 1` ምልክት ብቻ፣ `DELETE`/`VACUUM` የለም → ጠረጴዛው ለዘለዓለም ያድጋል | `local_database.dart:340-359` | 🟠 |

> **P6 ማብራሪያ፦** `initialize()` ውስጥ `_retentionCutoff(_isPremium)` የሚጠራው የ `isPremium` listener ከመቀስቀሱ **በፊት** ነው — በዚያ ቅጽበት `_isPremium == false`። እና query ዳግም አይመዘገብም። ውጤቱ፦ `_cleanOldPayments()` በ premium ተጠቃሚ ላይ በ **7-ቀን cutoff** ይሰራል → **የ8–14 ቀን ክፍያዎቹ ይሰረዛሉ**። ገንዘብ የከፈለ ደንበኛ ውሂቡን ያጣል።

---

## 10. ገደብ ሲያልፍ — Local Storage ባህሪ

> ⚙️ **የዚህ ክፍል ስልጣን ያለው ህግ [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) §6 · §7 · §8.3 ላይ ነው** (sync ሁኔታዎች · `local_only_over_limit` · D26 mechanics · latest owner all-status age retention · bounded retries/counter contention §8.6)። ከታች ያለው የ entitlement እይታ ነው።

### 10.1 ✅ የተወሰነው ባህሪ

| | Free | Premium |
|---|---|---|
| የዕለት ገደብ | 20 | 50 |
| ገደቡ ሲያልፍ | Firestore ላይ **አይገባም** → local SQLite ብቻ | ተመሳሳይ |
| ሰራተኛ ያያል? | ❌ አያይም (Firestore ላይ ስለሌለ) | ❌ አያይም |
| ባለቤቱ ያያል? | ✅ በ local ታሪክ ውስጥ | ✅ |
| Firestore physical retention | **7 ቀን**፣ bounded owner-client physical delete | **14 ቀን**፣ bounded owner-client physical delete |
| Local SQLite retention | D26 DELETE/cap/VACUUM፣ ALL statuses expire at Free 7/Premium 14 age | ተመሳሳይ D26፣ `retentionDays` ከEntitlements |
| አፑ ቢጠፋ (uninstall / clear data) | **በFirestore የቀሩት ብቻ** ሊመለሱ ይችላሉ፤ retention-deleted እና local-only records አይመለሱም | ተመሳሳይ፣ የpremium retention 14 ቀን |

> ይህ ሆን ተብሎ ነው። ገደቡ **መጋራትን (sharing)** ይቆጣጠራል እንጂ **መቅዳትን (recording)** አይደለም።
> ባለቤቱ በvalid owner/auth/business መስፈርቶች፣ በተሳካ parsing/local insertion እና በተፈቀደ retention ውስጥ የlocal መዝገቡን ማየት ይችላል። Clear-data/uninstall local-only records ሊያጠፋ ይችላል፤ ሰራተኛው over-limit payment አያይም → RDP-14 … RDP-16 · RDP-32 · RDP-41 · RDP-54።

> **FINAL OWNER DECISION:** Firestore retention **physical delete ነው፣ UI/query visibility ብቻ አይደለም**። Owner-client cleanup፣ server-authenticated timestamps፣ bounded queries/batches፣ independent rules checks፣ Spark free quota accounting፣ capture non-blocking/retry። No managed TTL/Cloud Functions/Blaze/paid cleanup infrastructure። Firestore delete owner local ledger/UI dataን በራሱ አይሰርዝ፤ D26 የተለየ local policy ነው። ሙሉ contractና exact-time limitation → [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) §7.3። Implementation/rules ገና አልተቀየሩም።

### 10.2 🔴 የ Local DB እድገት ችግር (P10)

[`local_database.dart:340-359`](../lib/services/local_database.dart) **አይሰርዝም** — `is_expired = 1` ምልክት ብቻ ያደርጋል። `DELETE` የለም፣ `VACUUM` የለም። ስለዚህ ባለቤቱ አፑን ሳያጠፋ ለዓመት ከቆየ ጠረጴዛው ያለገደብ ያድጋል።

**የመጠን ስሌት** (21 አምድ፣ `raw_text` የለም — ~290B data + ~200B × 5 index):

| ሁኔታ | ረድፍ | መጠን |
|---|---|---|
| ፕሪሚየም 14 ቀን × 50/ቀን | 700 | **0.35 MB** |
| 1 ዓመት × 50/ቀን (cleanup ከሌለ) | 18,250 | **~9 MB** |
| 3 ዓመት × 200/ቀን | 219,000 | **~110 MB** |

**መልሱ፦ ዲስክ ችግር አይደለም።** 9 MB/ዓመት ምንም አይደለም። **ግን ፍጥነቱ ይጎዳል፦**

| # | ችግር | ውጤት |
|---|---|---|
| 1 | የታሪክ ገጽ `SELECT *` ያለ `LIMIT` | 18,000 ረድፍ ወደ memory → **UI jank / OOM** |
| 2 | 5 index በየ INSERT ይዘመናሉ | background write ይከብዳል — SMS ሲበዛ ይቀዘቅዛል |
| 3 | `DELETE` ቢኖርም SQLite ፋይል አይኮማተርም | `VACUUM` ካልተደረገ ቦታው አይመለስም |

### 10.3 ✅ የሚደረገው (Task 2 ውስጥ)

- [ ] **ትክክለኛ DELETE — latest owner amendment:** at age >= Entitlements.retentionDays, delete native payment-message/event rows irrespective of sync/parse/review status; no is_expired-only marker or synced/expired whitelist. Exact native timestamp/cutoff and worker-race coordination are implementation prerequisites (RDP-41 · RDP-44).
- [ ] **`retentionDays` ከ `entitlements` ይነበብ** — ቋሚ `7` አይጻፍ
- [ ] **ጠንካራ ጣሪያ (hard cap)** — `retentionDays` ምንም ይሁን፣ ጠረጴዛው ከ **10,000 ረድፍ** አይለፍ። expired all-status rows are eligible. This does not grant early deletion of unexpired pending/processing/failed evidence; if eligible rows are insufficient, expose capacity warning and resolve bounded admission/overflow in the storage task → RDP-41 · RDP-44 · RDP-45።
- [ ] **ሁሉም history query `LIMIT` + pagination ይኑረው** — `SELECT *` ያለ `LIMIT` የተከለከለ ነው
- [ ] **`VACUUM`** — በወር አንዴ ወይም 1,000+ ረድፍ ከተሰረዘ በኋላ፣ background ላይ ብቻ
- [ ] **All statuses**, including pending/processing/failed/dead_letter/local-only, become age-delete-eligible at Free 7/Premium 14. Earlier retention exemptions are owner-superseded (RDP-44). Failure alone is not an early-deletion reason; stop expired uploads, coordinate workers, disclose unsent-loss risk and show the Payment Messages warning. D26 mechanics remain settled; RUNTIME_DATA_POLICY §8.6 owns bounded retry/counter design.

> ⚠️ **ፍጥነት ህግ፦** cleanup እና VACUUM **በፍጹም** UI thread ላይ አይሰሩ። app startup ላይም አይሰሩ (startup ያዘገያል) — ከ startup **30 ሰከንድ በኋላ** ወይም app background ሲገባ ይሁን።

---

## 11. የዚህ ሰነድ ጥገና

- አዲስ entitlement ስትጨምሩ → §3 ሠንጠረዥ + §4 የሚነካውን task
- ውሳኔ ስትሰጡ → D21–D25 ሙሉ፣ ☑ አድርጉ
- ጉድለት ስታስተካክሉ → §9 ላይ ሰርዙ
- **አዲስ premium `.md` ፋይል አትፍጠሩ** — ይህንን አዘምኑ

---

**ማጠቃለያ፦** ፕሪሚየምን እንደ ውሂብ ያዙት፣ እንደ feature አይደለም። በ Task 2 ላይ `Entitlements` ገንቡ፣ ከዚያ በየ task ላይ **ያንብቡት እንጂ አትድገሙት**። ያን ጊዜ Task 11 upgrade screen ብቻ ይሆናል — አፍርሶ መገንባት የለም።

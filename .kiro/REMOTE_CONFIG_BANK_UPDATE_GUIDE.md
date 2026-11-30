# PayBirr — Remote Config የባንክ SMS መመሪያ (Owner + AI Guide)

> **ዓላማ (Purpose):** አንድ ባንክ የSMS አጻጻፉን ሲቀይር Play Store update ሳይጠበቅ በFirebase Remote Config (Task 9) ህጉን ለማዘመን፣ ባለቤቱ ወደፊት ለማንኛውም AI የሚጠቅሰው የተለየ መመሪያ።
> **Reference implementation:** Task 9 (`SignedPatternStore.kt`, `SignedPatternValidator.kt`, `PatternSignatureVerifier.kt`, `RemotePatternSync.kt`, `scripts/sign_parser_patterns.mjs`).

---

## 🔒 1. የማይጣስ የደህንነት ህግ (Security — Non-Negotiable)

1. **ሚስጥራዊው ቁልፍ (`parser_patterns_private.pem`) ከባለቤቱ ኮምፒውተር ውጭ በጭራሽ አይወጣም።**
   - **AI MUST NEVER** ask for, read, store, commit, or generate a production private key.
   - የባለቤቱ ሚስጥራዊ ቁልፍ ያለበት ቦታ (ከGit ፎልደር ውጭ)፦
     `C:\Users\DELL\Desktop\app\paybirr-keys\parser_patterns_private.pem`
   - ባለቤቱ ይህን ፋይል በኦፍላይን backup (USB ወይም የግል ደህንነቱ የተጠበቀ ማስቀመጫ) ማስቀመጥ አለበት — GitHub ወይም ቻት ውስጥ በጭራሽ አይገባም።
2. አፑ ውስጥ ያለው **`PatternPublicKey.kt` (`SPKI_BASE64`)** የህዝብ ቁልፍ (public key) ነው፤ እሱ ፊርማ **ማረጋገጫ** ብቻ እንጂ መፈረሚያ አይደለም።
3. አፑ **Fail-Closed** ነው፦ ፊርማ ቢሳሳት፣ አንድ ፊደል ቢጨመር/ቢቀነስ፣ ወይም `patternVersion` ቢቀንስ (downgrade)፣ አፑ አዲሱን ህግ ውድቅ አድርጎ በራሱ ውስጣዊ (hardcoded) አንባቢ ክፍያ መቀበሉን ይቀጥላል።

---

## 🎛️ 2. ያለ AI በ1 ንካት የሚሰሩ ነገሮች (Firebase Console Only)

Firebase Console → **Run → Remote Config** (Project `paybirr-e2f5b`)፦

| ቁልፍ (Parameter) | ዓይነት | ነባሪ | ምን ያደርጋል |
|---|---|---|---|
| `remote_patterns_enabled` | Boolean | `false` | **ዋና ማብሪያ/ማጥፊያ** — `false` ሲሆን ሁሉንም የRemote Config ህጎች በአንድ ጊዜ አጥፍቶ ወደ አፑ ውስጣዊ አንባቢ ይመልሳል |
| `remote_bank_telebirr_enabled` | Boolean | `false` | የTelebirr remote ህግ ብቻ ON/OFF |
| `remote_bank_cbe_enabled` | Boolean | `false` | የCBE remote ህግ ብቻ ON/OFF |
| `remote_bank_boa_enabled` | Boolean | `false` | የBOA remote ህግ ብቻ ON/OFF |
| `remote_bank_awash_enabled` | Boolean | `false` | የAwash remote ህግ ብቻ ON/OFF |
| `remote_bank_<slug>_enabled` | Boolean | `false` | ለወደፊት አዲስ ባንክ (`^[a-z][a-z0-9_]{1,23}$`) |
| `parser_patterns` | String | `""` | የተፈረመው minified JSON (`{...}` ብቻ) |
| `parser_patterns_sig` | String | `""` | የECDSA P-256 ፊርማ Base64 (`MEU...` / `MEQ...` ብቻ) |
| `maintenance_enabled` | Boolean | `false` | `true` ሲሆን የባለቤትና የሰራተኛ አፕ «ለጥገና ተዘግቷል» ብሎ ያግዳል (የባለቤቱ ስልክ ክፍያ በውስጡ SQLite ላይ ብቻ መመዝገቡን ይቀጥላል) |
| `maintenance_message` | String | `""` | አማራጭ የአማርኛ ማብራሪያ ጽሁፍ (ከፍተኛ 300 ፊደል) |

> Force / Soft app update ቁልፎች (`app_min_supported_build` · `app_latest_build` · `app_update_url` …) → [`work/STEP5-TASK_O97.md`](work/STEP5-TASK_O97.md) §3

> ማንኛውንም ቁልፍ ከቀየሩ በኋላ ከላይ በቀኝ **Publish changes** መጫን ግዴታ ነው። ለውጡ በReal-time ሊስነር በሰከንዶች ወደ ስልኮች ይደርሳል።

---

## 🤖 3. አንድ ባንክ SMS ቅርጹን ሲቀይር — የAI እና የባለቤቱ ቅደም ተከተል

### ደረጃ 1 — ባለቤቱ ለAI የሚሰጠው
1. የባንኩን አዲስ የገቢ SMS ናሙና(ዎች) (እንግሊዝኛ እና/ወይም አማርኛ፣ ካለም የወጪ SMS ናሙና)።
2. አሁን Firebase Remote Config ላይ ያለውን `patternVersion` ቁጥር (ለምሳሌ `2` ከሆነ ቀጣዩ **`3`** መሆን አለበት — ቁጥሩ ሁልጊዜ **+1 መጨመር** አለበት፤ ከድሮው ቁጥር ያነሰ ወይም እኩል ከሆነ anti-downgrade ውድቅ ያደርገዋል)።

### ደረጃ 2 — AI የሚሰራው (Sandbox / No Private Key)
1. **Start from defaults:** Run `node scripts/sign_parser_patterns.mjs export-defaults --out <tmp>/patterns.json` (or copy the current active bundle) so all unaffected banks keep their exact working defaults.
2. **Edit ONLY the changed bank's regexes** inside `banks.<bank>.patterns` while strictly honoring **Section 4 (Capture-Group Contracts)** and **Section 5 (ReDoS & Size Caps)** below.
3. **Bump `patternVersion`** by `+1` strictly greater than the highest `patternVersion` ever published to Firebase (and `>= PatternPublicKey.MIN_EMBEDDED_PATTERN_VERSION`). Keep `schemaVersion: 1` and `minAppVersionCode: 1` (unless a newer APK is required).
4. **Create a matching `samples.json`** containing synthetic/redacted positive AND negative (e.g., outgoing transfer) SMS samples for the changed bank(s) with expected `amount`, `sender`, `ref`, `balance`.
5. **Verify locally (without the owner's private key):**
   - Generate a disposable temporary keypair in `$RUN_TMPDIR` (delete immediately after!) and run:
     `node scripts/sign_parser_patterns.mjs sign --key <tmp_key.pem> --in <patterns.json> --samples <samples.json>`
   - Confirm exit code `0` (all static ReDoS checks, capture-group counts, and sample extractions pass).
   - Confirm the old built-in regex fails on the new format (if testing a format change) and the new regex passes on both positive and negative cases.
6. **Deliver ONLY 2 JSON files to the owner:** `patterns_vN.json` and `samples_vN.json`, plus the exact one-line PowerShell sign command.

### ደረጃ 3 — ባለቤቱ ኮምፒውተሩ ላይ የሚያደርገው (1 ትዕዛዝ + Copy/Paste)
1. 2ቱን JSON ፋይሎች (`patterns_vN.json` እና `samples_vN.json`) ወደ `Downloads` ያውርዱ።
2. VS Code ተርሚናል (`C:\Users\DELL\Desktop\app\paybirr`) ውስጥ ይህን 1 መስመር ያስኪዱ፦
   ```powershell
   node scripts/sign_parser_patterns.mjs sign --key ..\paybirr-keys\parser_patterns_private.pem --in "$env:USERPROFILE\Downloads\patterns_vN.json" --samples "$env:USERPROFILE\Downloads\samples_vN.json"
   ```
3. ተርሚናሉ ላይ 2 ረዣዥም ጽሁፎች ይወጣሉ፦
   - ከ **`parser_patterns `** ቃል **በኋላ** ያለውን (ቀጥታ በ **`{`** የሚጀምረውን) ብቻ ገልብጠው Firebase Remote Config → `parser_patterns` Default value ውስጥ **Save** ያድርጉ። *(⚠️ `parser_patterns ` የሚለውን ቃል አብረው አያስገቡ!)*
   - ከ **`parser_patterns_sig `** ቃል **በኋላ** ያለውን (ቀጥታ በ **`MEU...`** ወይም **`MEQ...`** የሚጀምረውን) ብቻ ገልብጠው Firebase Remote Config → `parser_patterns_sig` Default value ውስጥ **Save** ያድርጉ። *(⚠️ `parser_patterns_sig ` የሚለውን ቃል አብረው አያስገቡ!)*
4. `remote_patterns_enabled` = **`true`** እና የተቀየረውን ባንክ ብቻ `remote_bank_<bank>_enabled` = **`true`** አድርገው **Publish changes** ይጫኑ።
5. በስልክ 1 የሙከራ SMS ሞክረው ካረጋገጡ በኋላ ዝግጁ ነው! ችግር ካለ `remote_patterns_enabled`ን ወይም የዚያን ባንክ ቁልፍ ወደ **`false`** መልሰው Publish ቢጫኑ ወዲያው ወደ ድሮው አንባቢ ይመለሳል።

> 💡 **ለረጅም ጊዜ ምክር:** ከአስቸኳይ Remote Config ማስተካከያ በኋላ በሚቀጥለው Play Store release ላይ አዲሱን ህግ ወደ አፑ ውስጣዊ ኮድ (`TelebirrSms.kt` / `CbeSms.kt` / `BoaSms.kt` / `AwashSms.kt`) ጨምረው `remote_bank_<bank>_enabled`ን ወደ `false` መመለስ ይችላሉ።

---

## 📋 4. Capture-Group Contracts (`SignedPatternValidator.kt`)

Every regex key for the 4 built-in banks MUST keep at least the required capturing groups in the exact order expected by the native parser:

| Bank (`banks.<id>`) | Key | Min Groups | Group Meaning (exact order) |
|---|---|---:|---|
| `telebirr` | `received` | 2 | `(1)` amount, `(2)` payer name (EN credit) |
| `telebirr` | `received_alt` | 1 | `(1)` amount fallback (EN) |
| `telebirr` | `txnid` | 1 | `(1)` transaction reference ID (EN) |
| `telebirr` | `balance` | 1 | `(1)` balance (EN) |
| `telebirr` | `outgoing` | 0 | matches outgoing/debit SMS to reject |
| `telebirr` | `am_received` | 2 | `(1)` payer name, `(2)` amount (AM credit — **note reversed order vs EN!**) |
| `telebirr` | `am_txnid` | 1 | `(1)` transaction reference ID (AM) |
| `telebirr` | `am_balance` | 1 | `(1)` balance (AM) |
| `cbe` | `received` | 3 | `(1)` amount, `(2)` masked account, `(3)` payer name |
| `cbe` | `receipt` | 1 | `(1)` receipt ID from `receipt.cbe.com.et` link |
| `cbe` | `balance` | 1 | `(1)` balance |
| `boa` | `credited` | 2 | `(1)` amount, `(2)` payer name |
| `boa` | `receipt` | 1 | `(1)` receipt ID from `cs.bankofabyssinia.com/slip/?trx=` |
| `boa` | `balance` | 1 | `(1)` balance |
| `awash` | `credited` | 9 | `(1)` amount, `(2)` payer name, `(3..8)` optional `YYYY-MM-DD HH:MM:SS` date/time groups, `(9)` Txn ID |
| `awash` | `outgoing` | 0 | matches outgoing/debit SMS to reject |
| `awash` | `balance` | 1 | `(1)` balance |
| `awash` | `receipt_link` | 1 | `(1)` full Awash receipt URL |

> **Note on Telebirr date/time:** Telebirr's printed date/time parser lives in `BankEventTime.kt` (not in `parser_patterns`). Awash's printed date/time IS captured inside `awash.credited` groups 3–8.

---

## 🛡️ 5. Static Validation & ReDoS Caps (`SignedPatternValidator.kt` & `sign_parser_patterns.mjs`)

Any pattern violating these rules is rejected by BOTH the offline signer and the phone:
- Max payload size: `65,536` bytes · Max banks: `20` · Max patterns per bank: `16`
- Max pattern length: `512` chars · Max alternations `|`: `20` · Max group nesting depth: `6`
- Max quantifier bound `{n,m}`: `100` · Max unbounded quantifiers: `30`
- **Forbidden constructs:** `(?x)` comment mode, `\Q...\E`, backreferences (`\1`), lookbehinds (`(?<=` / `(?<!`), nested quantifiers (`(a+)+`), optional-in-repeated-group (`(a?){n}`, `(a?)+`), and adjacent overlapping unbounded quantifiers.
- Runtime protection on phone: `RegexExecutionGuard` (150 ms daemon-thread timeout + circuit breaker) + persisted per-bank auto-rollback to built-in hardcoded parser.

---

## ➕ 6. ወደፊት አዲስ ባንክ ሲጨመር (Adding a Future Bank)

- `SignedPatternStore` እና `RemotePatternSync` ቀድሞውኑ ማንኛውንም አዲስ ባንክ (`^[a-z][a-z0-9_]{1,23}$` እና `remote_bank_<slug>_enabled`) ያለ crash ይቀበላሉ።
- ሆኖም አዲስ ባንክ ሙሉ በሙሉ እንዲሰራ (SMS title መለየት + UI + ህግ) ወደፊት አዲሱ ባንክ ሲታከል እነዚህን በአንድ አዲስ ታስክ ማያያዝ ያስፈልጋል፦
  1. `PaybirrNotificationListenerService.kt` (የባንኩ SMS ላኪ ስም + `capturableBanks`)
  2. አዲስ pure parser (`<Bank>Sms.kt` + `NativePaymentParser.kt` hook calling `RemotePatternSync.resolveRegex`)
  3. `SignedPatternValidator.kt` (`KNOWN_BANK_REQUIRED_GROUPS`) + `scripts/sign_parser_patterns.mjs`
  4. `Entitlements.premiumBanks`, `firestore.rules` (`bankAllowedForShop`), employee/owner bank selector UI, unit & rules tests.

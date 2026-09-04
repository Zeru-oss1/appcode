# Correction #2 Requirements Analysis

**Date:** 2026-09-02  
**Status:** 🔴 NOT COMPLETE (needs rework)

---

## የተጠየቁ Requirements

### 1. Provider Detection - NOT keyword-only ❌

**Requirement:**
> Provider detection በ "contains()" keyword ብቻ እንዳይሆን፣  
> የታመነ Sender ID / source እና message structure በጋራ ተጠቀም።

**Current status:**
```dart
// Current: keyword-only
if (text.contains('telebirr')) return TelebirrParser
```

**What's needed:**
- SMS Sender ID validation
- Message structure validation
- Multi-factor decision

**Gap:** 🔴 **MAJOR** - Sender ID not accessible in current architecture

**Action:** Document limitation, implement best-effort with text analysis

---

### 2. "127" Validation ❌

**Requirement:**
> "127" በmessage body ውስጥ ብቻ ስለተገኘ Telebirr ብለህ አትወስን።

**Analysis of real samples:**
- ❌ **"127" NOT FOUND** in any real sample
- Real indicators: "telebirr", "Ethio telecom", "ኢትዮ ቴሌኮም"

**Decision:** 
- Remove "127" as primary indicator
- Use structural indicators instead

**Action:** 🟡 **UPDATE** routing logic

---

### 3. CBE Keywords NOT Sufficient ❌

**Requirement:**
> "CBE", "Commercial Bank" keywords ብቻቸውን በቂ እንዳይሆኑ።  
> Valid transaction structure አክብር።

**Current status:**
```dart
// Current: keyword only
if (text.contains('cbe')) return CbeParser
```

**What's needed:**
- Check for "received" or incoming indicator
- Check for amount pattern
- Check for sender name pattern

**Action:** 🟡 **ADD** structure validation

---

### 4. Unknown Source Handling ✅

**Requirement:**
> Unknown source + payment-like text → null / DROP

**Current status:** ✅ Implemented (returns null)

**Action:** No change needed

---

### 5. Two-Layer Security ✅

**Requirement:**
> Provider detection እና parser validation ሁለት የተለያዩ security layers

**Current status:** ✅ Already separated
- Routing: selects parser
- Parser: validates payment

**Action:** No change needed

---

### 6. Tests Required ❌

**Requirement:**
```
- Valid Telebirr source + valid payment → TelebirrParser
- Valid CBE source + valid payment → CBEParser
- Unknown source + "500 Birr" → null
- Unknown source + "Telebirr 500 Birr" → null
- Personal message mentioning Telebirr → null
- Promotional message → null
- Amharic valid payment → correct parser
- Message containing "127" but not valid → NOT Telebirr
```

**Current status:** ❌ NOT IMPLEMENTED

**Action:** 🔴 **CREATE** dedicated routing tests

---

### 7. Routing-Specific Tests ❌

**Requirement:**
> 109 Flutter tests ብቻ እንደ evidence አትቁጠር።  
> የDynamic Parser Routing ላይ የተለየ Dart unit tests ጨምር።

**Current status:** ❌ NOT IMPLEMENTED

**Action:** 🔴 **CREATE** `test/notification_listener_routing_test.dart`

---

### 8. Don't Break Existing ✅

**Requirement:**
> TelebirrParser/CBEParser validation, deduplication, reference logic አትሰብር።

**Current status:** ✅ No changes to parsers

**Action:** No change needed

---

### 9. Report Format ⏳

**Required report:**
- Files modified
- Routing logic changes
- Tests added count
- flutter test result
- Routing-specific test result
- Remaining risks

**Current status:** ⏳ Pending completion

---

## 🔍 Gap Analysis

### በአሁኑ implementation የጎደሉ:

1. ❌ **SMS Sender ID validation** - Not accessible
2. ❌ **Message structure validation** - Not implemented
3. ❌ **"127" indicator removed** - Still in code
4. ❌ **Routing-specific tests** - Not created
5. ❌ **Real samples alignment** - Not verified

---

## 📋 Action Plan

### Immediate (Rework Correction #2):

1. **Remove "127" indicator**
   - Use real sample patterns only

2. **Add structure validation**
   - Check for "received" / "ተቀበሉ"
   - Check for amount pattern
   - Check for sender name pattern

3. **Update provider indicators**
   - Telebirr: "telebirr", "ethio telecom", "ኢትዮ ቴሌኮም", "ቴሌብር"
   - CBE: "cbe", "commercial bank", "banking with cbe"

4. **Create routing tests**
   - New file: `test/notification_listener_routing_test.dart`
   - Test all required scenarios

5. **Document limitations**
   - SMS Sender ID not accessible → defer to Sub-Task 1.4.8
   - Best-effort text-based routing

---

## 🔴 Verdict

**Correction #2:** 🔴 **INCOMPLETE**

**Completed:**
- ✅ Basic content-based routing
- ✅ Returns null for unknown

**Missing:**
- ❌ Structure validation
- ❌ Real sample alignment
- ❌ Routing-specific tests
- ❌ "127" removed

**Next:** Rework Correction #2 with proper validation and tests

---

**Status:** Requirements documented, gaps identified  
**Action:** Implement proper Correction #2

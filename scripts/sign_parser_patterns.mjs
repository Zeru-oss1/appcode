#!/usr/bin/env node
/**
 * Task 9 (PREMIUM_SPEC §4.6.1 / Rule 12): Offline ECDSA P-256 signing tool
 * for PayBirr Firebase Remote Config `parser_patterns` JSON.
 *
 * Uses ONLY Node.js built-in `crypto` and `fs` — zero npm dependencies.
 *
 * Commands:
 *   node scripts/sign_parser_patterns.mjs keygen --out-dir ../paybirr-keys
 *   node scripts/sign_parser_patterns.mjs export-defaults --out ../paybirr-keys/patterns.json
 *   node scripts/sign_parser_patterns.mjs sign --key ../paybirr-keys/parser_patterns_private.pem --in ../paybirr-keys/patterns.json [--samples custom-samples.json]
 *   node scripts/sign_parser_patterns.mjs verify --pub ../paybirr-keys/parser_patterns_public.pem --in ../paybirr-keys/patterns.json --sig "<base64>"
 */

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const MAX_PAYLOAD_BYTES = 65_536;
const MAX_BANKS = 20;
const MAX_PATTERNS_PER_BANK = 16;
const MAX_PATTERN_LENGTH = 512;
const MAX_ALTERNATIONS = 20;
const MAX_GROUP_DEPTH = 6;
const MAX_QUANTIFIER_BOUND = 100;
const MAX_UNBOUNDED_QUANTIFIERS = 30;
const BANK_SLUG_RE = /^[a-z][a-z0-9_]{1,23}$/;
const PATTERN_KEY_RE = /^[a-z][a-z0-9_]{1,31}$/;

/** Keep in sync with `SignedPatternValidator.KNOWN_BANK_REQUIRED_GROUPS`. */
const KNOWN_BANK_REQUIRED_GROUPS = {
  telebirr: {
    received: 2,
    received_alt: 1,
    txnid: 1,
    balance: 1,
    outgoing: 0,
    am_received: 2,
    am_txnid: 1,
    am_balance: 1,
  },
  cbe: {
    received: 3,
    receipt: 1,
    balance: 1,
  },
  boa: {
    credited: 2,
    receipt: 1,
    balance: 1,
  },
  awash: {
    credited: 9,
    outgoing: 0,
    balance: 1,
    receipt_link: 1,
  },
};

const BUILTIN_DEFAULT_BUNDLE = {
  schemaVersion: 1,
  patternVersion: 1,
  minAppVersionCode: 1,
  banks: {
    telebirr: {
      patterns: {
        received: '(?i)you\\s+have\\s+received\\s+ETB\\s+([\\d,]+\\.?\\d*)\\s+from\\s+([^()\\n]+?)(?=\\s*\\(|\\s+on\\s+\\d|[.\\n]|$)',
        received_alt: '(?i)received\\s+ETB\\s+([\\d,]+\\.?\\d*)',
        txnid: '(?i)transaction\\s+number\\s+is\\s+([A-Z0-9]{6,20})',
        balance: '(?i)balance\\s+is\\s+ETB\\s+([\\d,]+\\.?\\d*)',
        outgoing: '(?i)(you\\s+have\\s+transferred|transferred\\s+ETB|you\\s+transferred)',
        am_received: 'ከ\\s*([^()\\n፡]+?)\\s*(?:\\([^)\\n]*\\))?\\s*([\\d,]+(?:\\.\\d+)?)\\s*ብር[^፡\\n]*ተቀብለዋል',
        am_txnid: '(?:የሂሳብ\\s+)?እንቅስቃሴ\\s+ቁጥር\\S*\\s+([A-Z0-9]{6,20})',
        am_balance: 'ቀሪ\\s+ሂሳብ\\s+([\\d,]+(?:\\.\\d+)?)\\s*ብር',
      },
    },
    cbe: {
      patterns: {
        received: '(?i)you\\s+have\\s+received\\s+ETB\\s*([\\d,]+(?:\\.\\d{1,2})?)\\s+from\\s+account\\s+(\\d+\\*+\\d{4})\\s*\\(([^()\\n]+)\\)\\s*to\\s+your\\s+account',
        receipt: '(?i)https?://mbrec(?:ie|ei)pt\\.cbe\\.com\\.et/v\\d+-([A-Za-z0-9]{10,40})(?=\\s)',
        balance: '(?i)current\\s+balance\\s+is\\s+ETB\\s*([\\d,]+(?:\\.\\d{1,2})?)',
      },
    },
    boa: {
      patterns: {
        credited: '(?i)your\\s+account\\s+[\\d*]+\\s+was\\s+credited\\s+with\\s+ETB\\s*([\\d,]+(?:\\.\\d{1,2})?)\\s+by\\s+([^\\n]+?)\\.(?=\\s|$)',
        receipt: '(?i)https?://cs\\.bankofabyssinia\\.com/slip/\\?trx=(FT\\d{5}[A-Z0-9]{5}\\d{5})(?![A-Za-z0-9])',
        balance: '(?i)Available\\s+Balance\\s*:?\\s*ETB\\s*([\\d,]+(?:\\.\\d{1,2})?)',
      },
    },
    awash: {
      patterns: {
        credited: "(?i)ETB\\s*([\\d,]+(?:\\.\\d{1,2})?)\\s+has\\s+been\\s+credited\\s+to\\s+your\\s+account\\s+from\\s+([\\p{L}\\p{M}][\\p{L}\\p{M}.'’/\\- ]{1,79}?)\\s+(?:on\\s*:\\s*(?:(\\d{4})-(\\d{2})-(\\d{2})\\s+(\\d{2}):(\\d{2}):(\\d{2})|[0-9:/\\- ]{1,30}?)?\\s*)?with\\s+Txn\\s+ID\\s*:\\s*(\\d{10,20})(?=\\s*\\.(?:\\s|$))",
        outgoing: '(?i)you\\s+have\\s+sent\\s+ETB',
        balance: '(?i)available\\s+balance\\s+is\\s+now\\s+ETB\\s*([\\d,]+(?:\\.\\d{1,2})?)',
        receipt_link: '(?i)Receipt\\s+Link\\s*:\\s*(https://awashpay\\.awashbank\\.com:8225/[A-Za-z0-9-]{6,60})(?=\\.(?:\\s|$))',
      },
    },
  },
};

/**
 * Redacted synthetic SMS samples used to catch semantic mistakes (such as swapping amount
 * and sender capture groups) BEFORE a bundle is signed (Rules 5 & 7).
 * When a bank changes its SMS format, pass `--samples <file.json>` containing the bank's
 * new synthetic sample + expected extracted fields.
 */
const DEFAULT_SAMPLE_FIXTURES = {
  telebirr: {
    incomingEn: {
      text: 'Dear ShopOwner\nYou have received ETB 250.50 from Alpha Beta(2519****1111) on 15/11/2026 10:15:20. Your transaction number is TBREF00001. Your current E-Money Account balance is ETB 1,250.50.',
      amount: '250.50',
      sender: 'Alpha Beta',
      reference: 'TBREF00001',
      balance: '1,250.50',
    },
    incomingAm: {
      text: 'ውድ ባለቤት\nከ ተስፋ አበበ(2519****4444) 120.00 ብር በ 15/11/2026 11:05:10 ተቀብለዋል፡፡ የሂሳብ እንቅስቃሴ ቁጥርዎ TBAM000001 ነዉ፡፡ አሁን ያለዎት ቀሪ ሂሳብ  520.00 ብር ነዉ፡፡',
      amount: '120.00',
      sender: 'ተስፋ አበበ',
      reference: 'TBAM000001',
      balance: '520.00',
    },
    outgoing: {
      text: 'Dear ShopOwner\nYou have transferred ETB 500.00 to Supplier One(2519****9999) on 15/11/2026 10:10:00. Your transaction number is TBOUT00001.',
    },
  },
  cbe: {
    incoming: {
      text: 'Dear Shop Owner You have received ETB 600.00 from account 1**1111 (Payer One) to your account 1**9000. Your current balance is ETB650.00. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-CBEREF0000000001  for feedback: https://forms.gle/example1',
      amount: '600.00',
      account: '1**1111',
      sender: 'Payer One',
      reference: 'CBEREF0000000001',
      balance: '650.00',
    },
  },
  boa: {
    incoming: {
      text: 'Dear ShopOwner, your account 1*****57 was credited with ETB 10.00 by Payer Two. Available Balance: ETB 36.72.\nReceipt: https://cs.bankofabyssinia.com/slip/?trx=FT26318HJONN05171\nFor help, call 8397.',
      amount: '10.00',
      sender: 'Payer Two',
      reference: 'FT26318HJONN05171',
      balance: '36.72',
    },
  },
  awash: {
    incoming: {
      text: 'Dear Customer, ETB 3,500 has been credited to your account from PAYER THREE on : 2026-11-20 11:47:43  with Txn ID: 261120114731937 . Your available balance is now ETB 3,551.23. Receipt  Link: https://awashpay.awashbank.com:8225/-2KK4XAE17L-6KYL1M. Contact center  8980.',
      amount: '3,500',
      sender: 'PAYER THREE',
      txnId: '261120114731937',
      balance: '3,551.23',
      receiptLink: 'https://awashpay.awashbank.com:8225/-2KK4XAE17L-6KYL1M',
    },
    outgoing: {
      text: 'Dear Customer, You have sent ETB 3,500 To (013351192603900) - SUPPLIER TWO by Transaction ID: 261120114731937 Date 2026-11-20 11:47:43 .',
    },
  },
};

function parseArgs(argv) {
  const cmd = argv[2];
  const flags = {};
  for (let i = 3; i < argv.length; i++) {
    const token = argv[i];
    if (token.startsWith('--')) {
      const key = token.slice(2);
      const next = argv[i + 1];
      if (!next || next.startsWith('--')) {
        flags[key] = true;
      } else {
        flags[key] = next;
        i++;
      }
    }
  }
  return { cmd, flags };
}

function isInsideGitRepo(dirPath) {
  let cur = path.resolve(dirPath);
  while (true) {
    if (fs.existsSync(path.join(cur, '.git'))) return true;
    const parent = path.dirname(cur);
    if (parent === cur) return false;
    cur = parent;
  }
}

function findCharClassEnd(pattern, openIdx) {
  let j = openIdx + 1;
  if (j < pattern.length && pattern[j] === '^') j++;
  const contentStart = j;
  while (j < pattern.length) {
    const ch = pattern[j];
    if (ch === '\\') {
      j += 2;
      continue;
    }
    if (ch === ']' && j > contentStart) {
      return j;
    }
    j++;
  }
  return -1;
}

function isUniversalCharClass(body) {
  return (
    body === '\\s\\S' ||
    body === '\\S\\s' ||
    body === '\\d\\D' ||
    body === '\\D\\d' ||
    body === '\\w\\W' ||
    body === '\\W\\w'
  );
}

function parseQuantifierBounds(body) {
  const match = /^(\d+)(?:,(\d*))?$/.exec(body);
  if (!match) return null;
  const minVal = Number(match[1]);
  const maxVal = match[2] === undefined ? minVal : (match[2] === '' ? null : Number(match[2]));
  return [minVal, maxVal];
}

function hasQuantifierAt(pattern, idx) {
  if (idx >= pattern.length) return false;
  const ch = pattern[idx];
  return ch === '*' || ch === '+' || ch === '?' || ch === '{';
}

function isOptionalQuantifierAt(pattern, idx) {
  if (idx >= pattern.length) return false;
  const ch = pattern[idx];
  if (ch === '*' || ch === '?') return true;
  if (ch === '{') {
    const close = pattern.indexOf('}', idx + 1);
    if (close > idx + 1) {
      const parsed = parseQuantifierBounds(pattern.slice(idx + 1, close));
      if (parsed && parsed[0] === 0) return true;
    }
  }
  return false;
}

function atomsCanOverlap(prev, curr) {
  if (!curr) return false;
  if (prev === 'DOT' || curr === 'DOT') return true;
  if (prev === curr && prev !== 'GROUP') return true;
  if ((prev === 'ESC:w' && curr === 'ESC:d') || (prev === 'ESC:d' && curr === 'ESC:w')) return true;
  if (
    (prev === 'ESC:S' && (curr === 'ESC:w' || curr === 'ESC:d')) ||
    (curr === 'ESC:S' && (prev === 'ESC:w' || prev === 'ESC:d'))
  ) {
    return true;
  }
  return false;
}

function parseGroupHeader(pattern, openIdx) {
  const len = pattern.length;
  if (openIdx + 2 >= len) return { nextIndex: openIdx + 2, closesImmediately: false, error: 'UNBALANCED' };
  const c2 = pattern[openIdx + 2];
  if (c2 === ':' || c2 === '=' || c2 === '!' || c2 === '>') {
    return { nextIndex: openIdx + 3, closesImmediately: false, error: null };
  }
  if (c2 === '<') {
    if (openIdx + 3 >= len) return { nextIndex: openIdx + 3, closesImmediately: false, error: 'UNBALANCED' };
    const c3 = pattern[openIdx + 3];
    if (c3 === '=' || c3 === '!') {
      return { nextIndex: openIdx + 4, closesImmediately: false, error: 'LOOKBEHIND' };
    }
    const closeAngle = pattern.indexOf('>', openIdx + 3);
    if (closeAngle < 0) return { nextIndex: openIdx + 3, closesImmediately: false, error: 'UNBALANCED' };
    return { nextIndex: closeAngle + 1, closesImmediately: false, error: null };
  }
  let j = openIdx + 2;
  while (j < len) {
    const ch = pattern[j];
    if (ch === 'x') return { nextIndex: j + 1, closesImmediately: false, error: 'COMMENTS_FLAG' };
    if (ch === ')') return { nextIndex: j + 1, closesImmediately: true, error: null };
    if (ch === ':') return { nextIndex: j + 1, closesImmediately: false, error: null };
    if ('idmsuU-'.includes(ch)) {
      j++;
      continue;
    }
    return { nextIndex: j + 1, closesImmediately: false, error: 'UNSUPPORTED_GROUP_FLAG' };
  }
  return { nextIndex: len, closesImmediately: false, error: 'UNBALANCED' };
}

/** Exact mirror of `SignedPatternValidator.checkStaticComplexity`. */
function checkStaticPattern(pattern) {
  if (typeof pattern !== 'string' || pattern.length === 0 || pattern.length > MAX_PATTERN_LENGTH) {
    return 'LENGTH_CAP';
  }
  if (pattern.includes(String.fromCharCode(0))) return 'NUL_CHAR';

  let alternations = 0;
  let unboundedCount = 0;
  let depth = 0;
  const groupHasRepeating = new Array(MAX_GROUP_DEPTH + 2).fill(false);
  const groupHasAlternation = new Array(MAX_GROUP_DEPTH + 2).fill(false);
  const groupHasOptional = new Array(MAX_GROUP_DEPTH + 2).fill(false);
  let lastClosedHadRepeating = false;
  let lastClosedHadAlternation = false;
  let lastClosedHadOptional = false;
  let justClosedGroup = false;
  let lastAtomKey = null;
  let lastUnboundedAtom = null;
  let overlappingRunCount = 0;

  let i = 0;
  while (i < pattern.length) {
    const c = pattern[i];
    if (c === '\\') {
      if (i + 1 >= pattern.length) return 'DANGLING_ESCAPE';
      const next = pattern[i + 1];
      if ((next >= '1' && next <= '9') || next === 'k') return 'BACKREFERENCE';
      if (next === 'Q' || next === 'E') return 'QUOTE_ESCAPE';

      let endIdx = i + 2;
      let atomKey = null;
      if ((next === 'p' || next === 'P') && pattern[i + 2] === '{') {
        const close = pattern.indexOf('}', i + 3);
        if (close < 0) return 'UNBALANCED';
        endIdx = close + 1;
        atomKey = 'PROP:' + pattern.slice(i, endIdx);
      } else if ('sSwWdD'.includes(next)) {
        atomKey = 'ESC:' + next;
      } else if ('bBAZzG'.includes(next)) {
        atomKey = null;
      } else {
        atomKey = 'LIT:\\' + next;
      }

      if (atomKey && atomKey.startsWith('LIT:') && !isOptionalQuantifierAt(pattern, endIdx)) {
        lastUnboundedAtom = null;
        overlappingRunCount = 0;
      }
      lastAtomKey = atomKey;
      justClosedGroup = false;
      i = endIdx;
      continue;
    }

    if (c === '[') {
      const close = findCharClassEnd(pattern, i);
      if (close < 0) return 'UNBALANCED';
      const body = pattern.slice(i + 1, close);
      const atomKey = isUniversalCharClass(body) ? 'DOT' : 'CLASS:' + body;
      if (!hasQuantifierAt(pattern, close + 1)) {
        lastUnboundedAtom = null;
        overlappingRunCount = 0;
      }
      lastAtomKey = atomKey;
      justClosedGroup = false;
      i = close + 1;
      continue;
    }

    if (c === '(') {
      depth++;
      if (depth > MAX_GROUP_DEPTH) return 'GROUP_DEPTH';
      groupHasRepeating[depth] = false;
      groupHasAlternation[depth] = false;
      groupHasOptional[depth] = false;
      justClosedGroup = false;
      lastAtomKey = null;
      if (pattern[i + 1] === '?') {
        const hdr = parseGroupHeader(pattern, i);
        if (hdr.error) return hdr.error;
        if (hdr.closesImmediately) depth--;
        i = hdr.nextIndex;
        continue;
      }
      i++;
      continue;
    }

    if (c === ')') {
      if (depth <= 0) return 'UNBALANCED_PAREN';
      lastClosedHadRepeating = groupHasRepeating[depth];
      lastClosedHadAlternation = groupHasAlternation[depth];
      lastClosedHadOptional = groupHasOptional[depth];
      if (depth > 1) {
        if (lastClosedHadRepeating) groupHasRepeating[depth - 1] = true;
        if (lastClosedHadOptional) groupHasOptional[depth - 1] = true;
      }
      depth--;
      justClosedGroup = true;
      lastAtomKey = 'GROUP';
      i++;
      continue;
    }

    if (c === '|') {
      alternations++;
      if (alternations > MAX_ALTERNATIONS) return 'ALTERNATION_CAP';
      if (depth > 0) groupHasAlternation[depth] = true;
      justClosedGroup = false;
      lastAtomKey = null;
      lastUnboundedAtom = null;
      overlappingRunCount = 0;
      i++;
      continue;
    }

    if (c === '*' || c === '+' || c === '?') {
      const repeating = c === '*' || c === '+';
      if (c === '?' && depth > 0) groupHasOptional[depth] = true;
      if (repeating) {
        if (
          justClosedGroup &&
          (lastClosedHadRepeating || lastClosedHadAlternation || lastClosedHadOptional)
        ) {
          return 'NESTED_QUANTIFIER';
        }
        if (depth > 0) groupHasRepeating[depth] = true;
        unboundedCount++;
        if (unboundedCount > MAX_UNBOUNDED_QUANTIFIERS) return 'UNBOUNDED_CAP';
        const currKey = lastAtomKey || 'GROUP';
        if (lastUnboundedAtom && atomsCanOverlap(lastUnboundedAtom, currKey)) {
          overlappingRunCount++;
          const maxRun = (lastUnboundedAtom === 'DOT' || currKey === 'DOT') ? 2 : 3;
          if (overlappingRunCount >= maxRun) {
            return 'ADJACENT_OVERLAPPING_QUANTIFIERS';
          }
        } else {
          overlappingRunCount = 1;
        }
        lastUnboundedAtom = currKey;
      }
      if (pattern[i + 1] === '?' || pattern[i + 1] === '+') i++;
      justClosedGroup = false;
      lastAtomKey = null;
      i++;
      continue;
    }

    if (c === '{') {
      const close = pattern.indexOf('}', i + 1);
      if (close > i + 1) {
        const parsed = parseQuantifierBounds(pattern.slice(i + 1, close));
        if (parsed) {
          const [minVal, maxVal] = parsed;
          if (minVal > MAX_QUANTIFIER_BOUND || (maxVal !== null && maxVal > MAX_QUANTIFIER_BOUND)) {
            return 'QUANTIFIER_BOUND';
          }
          if (maxVal !== null && maxVal < minVal) return 'QUANTIFIER_RANGE';
          if (minVal === 0 && (maxVal === null || maxVal >= 1) && depth > 0) {
            groupHasOptional[depth] = true;
          }
          const repeating = maxVal === null || maxVal > 1;
          if (repeating) {
            if (
              justClosedGroup &&
              (lastClosedHadRepeating || lastClosedHadAlternation || lastClosedHadOptional)
            ) {
              return 'NESTED_QUANTIFIER';
            }
            if (depth > 0) groupHasRepeating[depth] = true;
          }
          if (maxVal === null) {
            unboundedCount++;
            if (unboundedCount > MAX_UNBOUNDED_QUANTIFIERS) return 'UNBOUNDED_CAP';
            const currKey = lastAtomKey || 'GROUP';
            if (lastUnboundedAtom && atomsCanOverlap(lastUnboundedAtom, currKey)) {
              overlappingRunCount++;
              const maxRun = (lastUnboundedAtom === 'DOT' || currKey === 'DOT') ? 2 : 3;
              if (overlappingRunCount >= maxRun) {
                return 'ADJACENT_OVERLAPPING_QUANTIFIERS';
              }
            } else {
              overlappingRunCount = 1;
            }
            lastUnboundedAtom = currKey;
          } else if (minVal > 0 && lastAtomKey && lastAtomKey.startsWith('LIT:')) {
            lastUnboundedAtom = null;
            overlappingRunCount = 0;
          }
          i = close + 1;
          if (pattern[i] === '?' || pattern[i] === '+') i++;
          justClosedGroup = false;
          lastAtomKey = null;
          continue;
        }
      }
    }

    if (c === '.') {
      if (!hasQuantifierAt(pattern, i + 1)) {
        lastUnboundedAtom = null;
        overlappingRunCount = 0;
      }
      lastAtomKey = 'DOT';
      justClosedGroup = false;
      i++;
      continue;
    }

    if (c === '^' || c === '$') {
      lastAtomKey = null;
      justClosedGroup = false;
      i++;
      continue;
    }

    if (!isOptionalQuantifierAt(pattern, i + 1)) {
      lastUnboundedAtom = null;
      overlappingRunCount = 0;
    }
    lastAtomKey = 'LIT:' + c;
    justClosedGroup = false;
    i++;
  }

  if (depth !== 0) return 'UNBALANCED';
  return null;
}

/** Counts Java capturing groups, including named capturing groups `(?<name>...)`. */
function countCapturingGroups(pattern) {
  let count = 0;
  let i = 0;
  while (i < pattern.length) {
    const c = pattern[i];
    if (c === '\\') {
      i += 2;
      continue;
    }
    if (c === '[') {
      const close = findCharClassEnd(pattern, i);
      if (close < 0) break;
      i = close + 1;
      continue;
    }
    if (c === '(') {
      if (pattern[i + 1] !== '?') {
        count++;
      } else if (
        pattern[i + 2] === '<' &&
        pattern[i + 3] !== '=' &&
        pattern[i + 3] !== '!'
      ) {
        // Java named capturing group (?<name>...) counts as a capturing group.
        count++;
      }
    }
    i++;
  }
  return count;
}

/** Converts a Java-style pattern (with optional leading `(?i)` / `(?im)` / `(?is)`) to JS RegExp. */
function compileJavaPatternForCheck(pattern) {
  let body = pattern;
  let flags = 'iu';
  const leadingFlag = /^\(\?([idmsuU]+)\)/.exec(body);
  if (leadingFlag) {
    if (leadingFlag[1].includes('m')) flags += 'm';
    if (leadingFlag[1].includes('s')) flags += 's';
    body = body.slice(leadingFlag[0].length);
  }
  return new RegExp(body, flags);
}

function assertExtracted(label, actual, expected) {
  const cleanActual = (actual || '').trim();
  const cleanExpected = (expected || '').trim();
  if (cleanActual !== cleanExpected) {
    throw new Error(
      `Sample verification failed for ${label}: expected "${cleanExpected}", got "${cleanActual}"`
    );
  }
}

/** Verifies semantic group positions against redacted sample SMS fixtures (catches swapped groups). */
function verifySampleExtractions(bundle, customSamples) {
  const fixtures = { ...DEFAULT_SAMPLE_FIXTURES, ...(customSamples || {}) };
  const banks = bundle.banks;

  if (banks.telebirr?.patterns && fixtures.telebirr) {
    const p = banks.telebirr.patterns;
    const f = fixtures.telebirr;
    if (p.received && f.incomingEn) {
      const m = compileJavaPatternForCheck(p.received).exec(f.incomingEn.text);
      if (!m) throw new Error('Sample check failed: telebirr.received did not match EN sample');
      assertExtracted('telebirr.received[1] (amount)', m[1], f.incomingEn.amount);
      assertExtracted('telebirr.received[2] (sender)', m[2], f.incomingEn.sender);
    }
    if (p.txnid && f.incomingEn) {
      const m = compileJavaPatternForCheck(p.txnid).exec(f.incomingEn.text);
      if (!m) throw new Error('Sample check failed: telebirr.txnid did not match EN sample');
      assertExtracted('telebirr.txnid[1] (reference)', m[1], f.incomingEn.reference);
    }
    if (p.balance && f.incomingEn) {
      const m = compileJavaPatternForCheck(p.balance).exec(f.incomingEn.text);
      if (!m) throw new Error('Sample check failed: telebirr.balance did not match EN sample');
      assertExtracted('telebirr.balance[1]', m[1], f.incomingEn.balance);
    }
    if (p.am_received && f.incomingAm) {
      const m = compileJavaPatternForCheck(p.am_received).exec(f.incomingAm.text);
      if (!m) throw new Error('Sample check failed: telebirr.am_received did not match AM sample');
      assertExtracted('telebirr.am_received[1] (sender)', m[1], f.incomingAm.sender);
      assertExtracted('telebirr.am_received[2] (amount)', m[2], f.incomingAm.amount);
    }
    if (p.am_txnid && f.incomingAm) {
      const m = compileJavaPatternForCheck(p.am_txnid).exec(f.incomingAm.text);
      if (!m) throw new Error('Sample check failed: telebirr.am_txnid did not match AM sample');
      assertExtracted('telebirr.am_txnid[1] (reference)', m[1], f.incomingAm.reference);
    }
    if (p.outgoing && f.outgoing) {
      if (!compileJavaPatternForCheck(p.outgoing).test(f.outgoing.text)) {
        throw new Error('Sample check failed: telebirr.outgoing did not catch outgoing sample');
      }
      if (p.received && compileJavaPatternForCheck(p.received).test(f.outgoing.text)) {
        throw new Error('Sample check failed: telebirr.received falsely matched outgoing SMS');
      }
    }
  }

  if (banks.cbe?.patterns && fixtures.cbe?.incoming) {
    const p = banks.cbe.patterns;
    const f = fixtures.cbe.incoming;
    if (p.received) {
      const m = compileJavaPatternForCheck(p.received).exec(f.text);
      if (!m) throw new Error('Sample check failed: cbe.received did not match sample');
      assertExtracted('cbe.received[1] (amount)', m[1], f.amount);
      assertExtracted('cbe.received[2] (account)', m[2], f.account);
      assertExtracted('cbe.received[3] (sender)', m[3], f.sender);
    }
    if (p.receipt) {
      const m = compileJavaPatternForCheck(p.receipt).exec(f.text);
      if (!m) throw new Error('Sample check failed: cbe.receipt did not match sample');
      assertExtracted('cbe.receipt[1] (reference)', m[1], f.reference);
    }
    if (p.balance) {
      const m = compileJavaPatternForCheck(p.balance).exec(f.text);
      if (!m) throw new Error('Sample check failed: cbe.balance did not match sample');
      assertExtracted('cbe.balance[1]', m[1], f.balance);
    }
  }

  if (banks.boa?.patterns && fixtures.boa?.incoming) {
    const p = banks.boa.patterns;
    const f = fixtures.boa.incoming;
    if (p.credited) {
      const m = compileJavaPatternForCheck(p.credited).exec(f.text);
      if (!m) throw new Error('Sample check failed: boa.credited did not match sample');
      assertExtracted('boa.credited[1] (amount)', m[1], f.amount);
      assertExtracted('boa.credited[2] (sender)', m[2], f.sender);
    }
    if (p.receipt) {
      const m = compileJavaPatternForCheck(p.receipt).exec(f.text);
      if (!m) throw new Error('Sample check failed: boa.receipt did not match sample');
      assertExtracted('boa.receipt[1] (reference)', m[1], f.reference);
    }
    if (p.balance) {
      const m = compileJavaPatternForCheck(p.balance).exec(f.text);
      if (!m) throw new Error('Sample check failed: boa.balance did not match sample');
      assertExtracted('boa.balance[1]', m[1], f.balance);
    }
  }

  if (banks.awash?.patterns && fixtures.awash) {
    const p = banks.awash.patterns;
    const f = fixtures.awash;
    if (p.credited && f.incoming) {
      const m = compileJavaPatternForCheck(p.credited).exec(f.incoming.text);
      if (!m) throw new Error('Sample check failed: awash.credited did not match sample');
      assertExtracted('awash.credited[1] (amount)', m[1], f.incoming.amount);
      assertExtracted('awash.credited[2] (sender)', m[2], f.incoming.sender);
      assertExtracted('awash.credited[9] (txnId)', m[9], f.incoming.txnId);
    }
    if (p.balance && f.incoming) {
      const m = compileJavaPatternForCheck(p.balance).exec(f.incoming.text);
      if (!m) throw new Error('Sample check failed: awash.balance did not match sample');
      assertExtracted('awash.balance[1]', m[1], f.incoming.balance);
    }
    if (p.receipt_link && f.incoming) {
      const m = compileJavaPatternForCheck(p.receipt_link).exec(f.incoming.text);
      if (!m) throw new Error('Sample check failed: awash.receipt_link did not match sample');
      assertExtracted('awash.receipt_link[1]', m[1], f.incoming.receiptLink);
    }
    if (p.outgoing && f.outgoing) {
      if (!compileJavaPatternForCheck(p.outgoing).test(f.outgoing.text)) {
        throw new Error('Sample check failed: awash.outgoing did not catch outgoing sample');
      }
      if (p.credited && compileJavaPatternForCheck(p.credited).test(f.outgoing.text)) {
        throw new Error('Sample check failed: awash.credited falsely matched outgoing SMS');
      }
    }
  }
}

function validateBundleObject(obj, { customSamples = null, skipSamples = false } = {}) {
  if (!obj || typeof obj !== 'object' || Array.isArray(obj)) {
    throw new Error('Root must be a JSON object');
  }
  if (obj.schemaVersion !== 1) {
    throw new Error('schemaVersion must be integer 1');
  }
  if (!Number.isInteger(obj.patternVersion) || obj.patternVersion < 1) {
    throw new Error('patternVersion must be an integer >= 1');
  }
  if (
    obj.minAppVersionCode !== undefined &&
    (!Number.isInteger(obj.minAppVersionCode) || obj.minAppVersionCode < 1)
  ) {
    throw new Error('minAppVersionCode must be an integer >= 1');
  }
  if (!obj.banks || typeof obj.banks !== 'object' || Array.isArray(obj.banks)) {
    throw new Error('banks must be an object');
  }
  const bankEntries = Object.entries(obj.banks);
  if (bankEntries.length === 0 || bankEntries.length > MAX_BANKS) {
    throw new Error(`banks must have 1..${MAX_BANKS} entries`);
  }
  for (const [slug, bankVal] of bankEntries) {
    if (!BANK_SLUG_RE.test(slug)) {
      throw new Error(`Invalid bank slug: "${slug}"`);
    }
    if (!bankVal || typeof bankVal !== 'object' || !bankVal.patterns || typeof bankVal.patterns !== 'object') {
      throw new Error(`Bank "${slug}" must contain a "patterns" object`);
    }
    const patternEntries = Object.entries(bankVal.patterns);
    if (patternEntries.length === 0 || patternEntries.length > MAX_PATTERNS_PER_BANK) {
      throw new Error(`Bank "${slug}" must have 1..${MAX_PATTERNS_PER_BANK} patterns`);
    }
    const reqGroups = KNOWN_BANK_REQUIRED_GROUPS[slug] || {};
    for (const [key, pat] of patternEntries) {
      if (!PATTERN_KEY_RE.test(key)) {
        throw new Error(`Invalid pattern key "${slug}.${key}"`);
      }
      const err = checkStaticPattern(pat);
      if (err) {
        throw new Error(`Pattern "${slug}.${key}" rejected by safety check: ${err}`);
      }
      const minGroups = reqGroups[key] ?? 0;
      const actualGroups = countCapturingGroups(pat);
      if (actualGroups < minGroups) {
        throw new Error(`Pattern "${slug}.${key}" has ${actualGroups} capturing groups, needs >= ${minGroups}`);
      }
    }
  }
  if (!skipSamples) {
    verifySampleExtractions(obj, customSamples);
  }
}

function spkiBase64FromPublicKey(publicKeyObj) {
  const der = publicKeyObj.export({ type: 'spki', format: 'der' });
  return Buffer.from(der).toString('base64');
}

function cmdKeygen(flags) {
  const outDir = path.resolve(flags['out-dir'] || '../paybirr-keys');
  if (isInsideGitRepo(outDir) && !flags.force) {
    console.error('ERROR: Refusing to write private key inside a git repository.');
    console.error('Pass an outside folder, e.g. --out-dir ../paybirr-keys');
    process.exit(1);
  }
  fs.mkdirSync(outDir, { recursive: true });
  const privPath = path.join(outDir, 'parser_patterns_private.pem');
  const pubPath = path.join(outDir, 'parser_patterns_public.pem');
  if ((fs.existsSync(privPath) || fs.existsSync(pubPath)) && !flags.force) {
    console.error(`ERROR: Key files already exist in ${outDir}. Pass --force only if you intend to overwrite them.`);
    process.exit(1);
  }

  const { privateKey, publicKey } = crypto.generateKeyPairSync('ec', {
    namedCurve: 'prime256v1',
  });
  fs.writeFileSync(privPath, privateKey.export({ type: 'pkcs8', format: 'pem' }), { mode: 0o600 });
  fs.writeFileSync(pubPath, publicKey.export({ type: 'spki', format: 'pem' }), { mode: 0o644 });

  const spkiB64 = spkiBase64FromPublicKey(publicKey);
  console.log('ECDSA P-256 key pair created.');
  console.log(`Private key (KEEP OFFLINE & SECRET): ${privPath}`);
  console.log(`Public key PEM:                      ${pubPath}`);
  console.log('');
  console.log('Paste this constant into android/app/src/main/kotlin/com/example/paybirr/PatternPublicKey.kt:');
  console.log(`const val SPKI_BASE64: String = "${spkiB64}"`);
}

function cmdExportDefaults(flags) {
  const outPath = path.resolve(flags.out || '../paybirr-keys/patterns.json');
  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  fs.writeFileSync(outPath, JSON.stringify(BUILTIN_DEFAULT_BUNDLE, null, 2) + '\n', 'utf8');
  console.log(`Default pattern template written to: ${outPath}`);
}

function loadCustomSamples(flags) {
  if (!flags.samples) return null;
  return JSON.parse(fs.readFileSync(path.resolve(flags.samples), 'utf8'));
}

function cmdSign(flags) {
  if (!flags.key || !flags.in) {
    console.error('Usage: node scripts/sign_parser_patterns.mjs sign --key <private.pem> --in <patterns.json> [--samples <samples.json>]');
    process.exit(1);
  }
  const raw = fs.readFileSync(path.resolve(flags.in), 'utf8');
  const parsed = JSON.parse(raw);
  const customSamples = loadCustomSamples(flags);
  if (flags['skip-samples']) {
    console.warn('WARNING: --skip-samples passed; semantic sample extraction verification skipped.');
  }
  validateBundleObject(parsed, { customSamples, skipSamples: Boolean(flags['skip-samples']) });

  const minified = JSON.stringify(parsed);
  if (Buffer.byteLength(minified, 'utf8') > MAX_PAYLOAD_BYTES) {
    throw new Error(`Payload exceeds ${MAX_PAYLOAD_BYTES} bytes`);
  }

  const privPem = fs.readFileSync(path.resolve(flags.key), 'utf8');
  const privateKey = crypto.createPrivateKey(privPem);
  const publicKey = crypto.createPublicKey(privateKey);

  const signer = crypto.createSign('SHA256');
  signer.update(Buffer.from(minified, 'utf8'));
  signer.end();
  const sigB64 = signer.sign(privateKey).toString('base64');

  const verifier = crypto.createVerify('SHA256');
  verifier.update(Buffer.from(minified, 'utf8'));
  verifier.end();
  if (!verifier.verify(publicKey, Buffer.from(sigB64, 'base64'))) {
    throw new Error('Self-verification failed');
  }

  console.log('=== VALIDATED & SIGNED (ECDSA P-256 / SHA256withECDSA) ===');
  console.log(`patternVersion: ${parsed.patternVersion}`);
  console.log(`banks:          ${Object.keys(parsed.banks).join(', ')}`);
  console.log('');
  console.log('1) Firebase Remote Config key: parser_patterns');
  console.log(minified);
  console.log('');
  console.log('2) Firebase Remote Config key: parser_patterns_sig');
  console.log(sigB64);
}

function cmdVerify(flags) {
  if (!flags.pub || !flags.in || !flags.sig) {
    console.error('Usage: node scripts/sign_parser_patterns.mjs verify --pub <public.pem-or-base64> --in <patterns.json> --sig <base64>');
    process.exit(1);
  }
  const raw = fs.readFileSync(path.resolve(flags.in), 'utf8').trim();
  const parsed = JSON.parse(raw);
  const customSamples = loadCustomSamples(flags);
  validateBundleObject(parsed, { customSamples, skipSamples: Boolean(flags['skip-samples']) });

  const pubInput = flags.pub;
  const publicKey = fs.existsSync(pubInput)
    ? crypto.createPublicKey(fs.readFileSync(path.resolve(pubInput), 'utf8'))
    : crypto.createPublicKey({ key: Buffer.from(pubInput.trim(), 'base64'), format: 'der', type: 'spki' });

  const sigBytes = Buffer.from(flags.sig.trim(), 'base64');
  const verifyPayload = (text) => {
    const v = crypto.createVerify('SHA256');
    v.update(Buffer.from(text, 'utf8'));
    v.end();
    return v.verify(publicKey, sigBytes);
  };

  const minified = JSON.stringify(parsed);
  let matchedMode = null;
  if (verifyPayload(raw)) {
    matchedMode = raw === minified ? 'exact-minified' : 'exact-raw';
  } else if (raw !== minified && verifyPayload(minified)) {
    matchedMode = 'minified-from-pretty';
  }

  if (!matchedMode) {
    console.error('INVALID SIGNATURE');
    process.exit(1);
  }
  console.log(
    `SIGNATURE VALID (${matchedMode}, patternVersion=${parsed.patternVersion}, banks=${Object.keys(parsed.banks).join(', ')})`
  );
  if (matchedMode === 'minified-from-pretty') {
    console.log('Note: The signature matches the minified JSON produced by `sign` (paste that minified line into Firebase Remote Config `parser_patterns`).');
  }
}

function main() {
  const { cmd, flags } = parseArgs(process.argv);
  try {
    switch (cmd) {
      case 'keygen':
        cmdKeygen(flags);
        break;
      case 'export-defaults':
        cmdExportDefaults(flags);
        break;
      case 'sign':
        cmdSign(flags);
        break;
      case 'verify':
        cmdVerify(flags);
        break;
      default:
        console.log('PayBirr Task 9 — Offline Pattern Signing CLI');
        console.log('Commands: keygen | export-defaults | sign | verify');
        process.exit(cmd ? 1 : 0);
    }
  } catch (err) {
    console.error(`ERROR: ${err.message}`);
    process.exit(1);
  }
}

main();

// Task 6 part B1: offers + offerSecrets + dailyCounters + offerIndex (owner phone publishes).
// Writes mirror OfferPublisher.kt: offer + secret + counter + index in one commit.
// Task 6 part B2-1: employee entries (entryCounters), claims, ONE_TAP reject, late-SMS auto-match.
const { readFileSync } = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert');
const { initializeTestEnvironment, assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const { doc, setDoc, getDoc, updateDoc, deleteDoc, writeBatch, serverTimestamp, Timestamp,
  deleteField, collection, query, where, limit, getDocs } = require('firebase/firestore');

let env;
const phone = '+251911111111';
const phone2 = '+251922222222';
before(async () => {
  env = await initializeTestEnvironment({ projectId: 'demo-paybirr-offers', firestore: {
    host: '127.0.0.1', port: 8080,
    rules: readFileSync(path.join(__dirname, '../../firestore.rules'), 'utf8'),
  } });
});
after(async () => { if (env) await env.cleanup(); });
const admin = action => env.withSecurityRulesDisabled(ctx => action(ctx.firestore()));
const owner = () => env.authenticatedContext('owner', {}).firestore();
const employee = () => env.authenticatedContext('employee', { phone_number: phone }).firestore();
const employee2 = () => env.authenticatedContext('employee2', { phone_number: phone2 }).firestore();
const today = () => Math.floor(Date.now() / 86400000);
const oid = ref => crypto.createHash('sha256').update(`shop|${ref}`).digest('hex');

async function seedBusiness(extra = {}) {
  await admin(async db => {
    await setDoc(doc(db, 'businesses/shop'), { businessId: 'shop', ownerId: 'owner', businessName: 'Shop', ...extra });
    await setDoc(doc(db, 'businesses/other'), { businessId: 'other', ownerId: 'otherOwner', businessName: 'Other' });
    await setDoc(doc(db, 'connections/invitation'), { status: 'accepted', employeeUid: 'employee',
      employeePhoneNumber: phone, ownerUid: 'owner', ownerBusinessId: 'shop' });
    await setDoc(doc(db, 'connections/invitation2'), { status: 'accepted', employeeUid: 'employee2',
      employeePhoneNumber: phone2, ownerUid: 'owner', ownerBusinessId: 'shop' });
  });
}
beforeEach(async () => { await env.clearFirestore(); await seedBusiness(); });

test('employee settings: the shop owner can update display details, work hours, banks, and pause', async () => {
  const ref = doc(owner(), 'connections/invitation');
  await assertSucceeds(updateDoc(ref, {
    employeeDisplayName: 'Cashier A', role: 'Cashier',
    allowedBanks: ['ቴሌብር', 'CBE'],
    workStartHour: 8, workStartMinute: 30, workEndHour: 17, workEndMinute: 0,
  }));
  await assertSucceeds(updateDoc(ref, { isPaused: true })); // pause is its own update
  const saved = (await assertSucceeds(getDoc(ref))).data();
  assert.equal(saved.workStartMinute, 30);
  assert.equal(saved.workEndHour, 17);
  assert.deepEqual(saved.allowedBanks, ['ቴሌብር', 'CBE']);
  assert.equal(saved.isPaused, true);
  assert.equal(saved.employeePhoneNumber, phone);
  assert.equal(saved.employeeUid, 'employee');
});

test('employee settings: allowedBanks respects Free vs Premium (O133) and rejects malformed values', async () => {
  const ref = doc(owner(), 'connections/invitation');
  // Free shop: cannot enable Premium banks, empty list, duplicates, unknown banks, or non-bool isPaused
  await assertFails(updateDoc(ref, { allowedBanks: ['ቴሌብር', 'Awash Bank'] }));
  await assertFails(updateDoc(ref, { allowedBanks: [] }));
  await assertFails(updateDoc(ref, { allowedBanks: ['CBE', 'CBE'] }));
  await assertFails(updateDoc(ref, { allowedBanks: ['Dashen'] }));
  await assertFails(updateDoc(ref, { isPaused: 'yes' }));
  // O133: subscriptionTier 'premium' WITHOUT premiumExpiresAt field is still Free
  await admin(db => updateDoc(doc(db, 'businesses/shop'), { subscriptionTier: 'premium' }));
  await assertFails(updateDoc(ref, { allowedBanks: ['ቴሌብር', 'Awash Bank'] }));
  // Expired Premium -> still Free
  await admin(db => updateDoc(doc(db, 'businesses/shop'), {
    subscriptionTier: 'premium', premiumExpiresAt: Timestamp.fromMillis(Date.now() - 1000),
  }));
  await assertFails(updateDoc(ref, { allowedBanks: ['ቴሌብር', 'Awash Bank'] }));
  // Premium with explicit null expiry -> all 4 banks allowed
  await admin(db => updateDoc(doc(db, 'businesses/shop'), {
    subscriptionTier: 'premium', premiumExpiresAt: null,
  }));
  await assertSucceeds(updateDoc(ref, {
    allowedBanks: ['ቴሌብር', 'CBE', 'Awash Bank', 'Abyssinia Bank'], isPaused: false,
  }));
  const saved = (await assertSucceeds(getDoc(ref))).data();
  assert.deepEqual(saved.allowedBanks, ['ቴሌብር', 'CBE', 'Awash Bank', 'Abyssinia Bank']);
  assert.equal(saved.isPaused, false);
});

test('employee settings: no edit by another party or after removal', async () => {
  const update = db => updateDoc(doc(db, 'connections/invitation'), {
    workStartHour: 8, workStartMinute: 30,
  });
  await assertFails(update(employee()));
  await assertFails(update(env.authenticatedContext('otherOwner', {}).firestore()));
  await admin(db => updateDoc(doc(db, 'connections/invitation'), { status: 'removed' }));
  await assertFails(update(owner()));
});

test('employee settings: invalid times and identity changes are denied', async () => {
  const ref = doc(owner(), 'connections/invitation');
  await assertFails(updateDoc(ref, { workStartHour: 8 }));
  await assertFails(updateDoc(ref, { workEndHour: 24, workEndMinute: 0 }));
  await assertFails(updateDoc(ref, { workEndHour: 23, workEndMinute: 60 }));
  await assertFails(updateDoc(ref, { workStartHour: 8, workStartMinute: 0, employeeUid: 'another' }));
  await assertFails(updateDoc(ref, { workStartHour: 8, workStartMinute: 0, employeePhoneNumber: phone2 }));
});

const seedCounter = (day, count) => admin(db => setDoc(doc(db, 'businesses/shop/dailyCounters/offers'),
  { day, count, lastOfferId: 'x', updatedAt: Timestamp.now() }));

function offerData(id, o = {}) {
  const d = {
    offerId: id, businessId: 'shop', amountMinor: 10000, bank: 'telebirr',
    paidAt: Timestamp.fromMillis(Date.now() - 60 * 1000), mode: 'one_tap', codeKind: 'phone',
    candidateRequestIds: ['r1'], candidateEmployeeIds: ['employee'], status: 'open',
    createdAt: serverTimestamp(), payerName: 'ZERIHUN WALELGN', ...o,
  };
  for (const k of Object.keys(d)) if (d[k] === undefined) delete d[k];
  return d;
}

// Full publish batch; each part can be changed or left out.
function publish(db, { ref = 'REF1', offer = {}, secret = { kind: 'phone', code: '1641' }, count = 1, day = today(),
  counterOfferId, withOffer = true, withSecret = true, withCounter = true, withIndex = true, business = 'shop' } = {}) {
  const id = oid(ref);
  const b = writeBatch(db);
  if (withOffer) b.set(doc(db, `businesses/${business}/offers/${id}`), offerData(id, { businessId: business, ...offer }));
  if (withSecret) b.set(doc(db, `businesses/${business}/offerSecrets/${id}`), secret);
  if (withCounter) b.set(doc(db, `businesses/${business}/dailyCounters/offers`),
    { day, count, lastOfferId: counterOfferId ?? id, updatedAt: serverTimestamp() });
  if (withIndex) b.set(doc(db, `businesses/${business}/offerIndex/10000_telebirr`),
    { entries: [{ id, at: Timestamp.now() }], updatedAt: serverTimestamp() });
  return { commit: b.commit(), id };
}

// ── publish ──────────────────────────────────────────────────────────────
test('owner publishes offer + secret + counter + index in one commit', async () => {
  await assertSucceeds(publish(owner()).commit);
});
// §19 (owner choice ሀ): no offer from a shop that is not active.
test('§19: a shop in setup (or left) cannot publish an offer', async () => {
  await admin(db => updateDoc(doc(db, 'businesses/shop'), { setupState: 'setup' }));
  await assertFails(publish(owner()).commit);
  await admin(db => updateDoc(doc(db, 'businesses/shop'), { setupState: 'abandoned' }));
  await assertFails(publish(owner()).commit);
  await admin(db => updateDoc(doc(db, 'businesses/shop'), { setupState: 'active' }));
  await assertSucceeds(publish(owner()).commit);
});
test('each part alone is denied (offer, secret, counter must travel together)', async () => {
  await assertFails(publish(owner(), { withSecret: false }).commit);
  await assertFails(publish(owner(), { withCounter: false }).commit);
  await assertFails(publish(owner(), { withOffer: false }).commit);
  await assertFails(publish(owner(), { withOffer: false, withSecret: false }).commit);
  await assertSucceeds(publish(owner(), { withIndex: false }).commit); // index is owner bookkeeping
});
test('two offers cannot share one counter increment', async () => {
  const db = owner();
  const a = oid('A'); const b2 = oid('B');
  const b = writeBatch(db);
  b.set(doc(db, `businesses/shop/offers/${a}`), offerData(a));
  b.set(doc(db, `businesses/shop/offerSecrets/${a}`), { kind: 'phone', code: '1111' });
  b.set(doc(db, `businesses/shop/offers/${b2}`), offerData(b2));
  b.set(doc(db, `businesses/shop/offerSecrets/${b2}`), { kind: 'phone', code: '2222' });
  b.set(doc(db, 'businesses/shop/dailyCounters/offers'), { day: today(), count: 1, lastOfferId: a, updatedAt: serverTimestamp() });
  await assertFails(b.commit());
});
test('counter goes up by exactly one; restarts at 1 on a new day', async () => {
  await seedCounter(today(), 3);
  await assertFails(publish(owner(), { count: 5 }).commit);
  await assertFails(publish(owner(), { count: 3 }).commit);
  await assertSucceeds(publish(owner(), { count: 4 }).commit);
  await env.clearFirestore(); await seedBusiness();
  await seedCounter(today() - 1, 19);
  await assertFails(publish(owner(), { count: 20 }).commit);
  await assertSucceeds(publish(owner(), { count: 1 }).commit);
});
test('counter cannot be written without a new offer, nor point at an old one, nor be deleted', async () => {
  await seedCounter(today(), 3);
  await assertFails(setDoc(doc(owner(), 'businesses/shop/dailyCounters/offers'),
    { day: today(), count: 0, lastOfferId: 'x', updatedAt: serverTimestamp() }));
  await assertSucceeds(publish(owner(), { ref: 'OLD', count: 4 }).commit);
  await assertFails(setDoc(doc(owner(), 'businesses/shop/dailyCounters/offers'),
    { day: today(), count: 5, lastOfferId: oid('OLD'), updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(doc(owner(), 'businesses/shop/dailyCounters/offers')));
  await assertFails(publish(owner(), { day: today() + 1, count: 5 }).commit); // right count, wrong day
});
test('daily limit: free 20, premium 50, expired premium is free', async () => {
  await seedCounter(today(), 20);
  await assertFails(publish(owner(), { count: 21 }).commit);
  // O133: tier premium WITHOUT the premiumExpiresAt field = free (like the app).
  await seedBusiness({ subscriptionTier: 'premium' });
  await assertFails(publish(owner(), { count: 21 }).commit);
  // An explicit null = Premium without end.
  await seedBusiness({ subscriptionTier: 'premium', premiumExpiresAt: null });
  await assertSucceeds(publish(owner(), { count: 21 }).commit);
  await seedCounter(today(), 50);
  await assertFails(publish(owner(), { ref: 'P2', count: 51 }).commit);
  await seedCounter(today(), 20);
  await seedBusiness({ subscriptionTier: 'premium', premiumExpiresAt: Timestamp.fromMillis(Date.now() - 1000) });
  await assertFails(publish(owner(), { ref: 'P3', count: 21 }).commit);
  await seedBusiness({ subscriptionTier: 'premium', premiumExpiresAt: Timestamp.fromMillis(Date.now() + 86400000) });
  await assertSucceeds(publish(owner(), { ref: 'P3', count: 21 }).commit);
});
// O133 (owner 2026-11-21): the server counts a shop as Premium exactly when the app does.
test('O133: tier premium with a missing or malformed end date shares only the free 20', async () => {
  await seedBusiness({ subscriptionTier: 'premium' }); // no premiumExpiresAt field
  await seedCounter(today(), 19);
  await assertSucceeds(publish(owner(), { ref: 'F20', count: 20 }).commit); // the free 20 still go
  await assertFails(publish(owner(), { ref: 'F21', count: 21 }).commit);
  await seedBusiness({ subscriptionTier: 'premium', premiumExpiresAt: 'next year' });
  await seedCounter(today(), 20);
  await assertFails(publish(owner(), { ref: 'F21', count: 21 }).commit);
});
// ── O95 (owner 2026-11-20): a Premium bank's payment is shared only by a Premium shop ──
// (a changed owner app in a free shop cannot publish a BOA / Awash offer).
test('O95: a free shop cannot share a BOA / Awash payment; CBE still goes', async () => {
  await assertFails(publish(owner(), { ref: 'B1', offer: { bank: 'boa' } }).commit);
  await assertFails(publish(owner(), { ref: 'B2', offer: { bank: 'awash' } }).commit);
  await assertSucceeds(publish(owner(), { ref: 'B3', offer: { bank: 'cbe' } }).commit);
});
test('O95: a Premium shop shares BOA / Awash; an expired Premium does not; Dashen never', async () => {
  await seedBusiness({ subscriptionTier: 'premium', premiumExpiresAt: Timestamp.fromMillis(Date.now() + 86400000) });
  await assertSucceeds(publish(owner(), { ref: 'B4', offer: { bank: 'boa' } }).commit);
  await assertSucceeds(publish(owner(), { ref: 'B5', offer: { bank: 'awash' }, count: 2 }).commit);
  await assertFails(publish(owner(), { ref: 'B6', offer: { bank: 'dashen' }, count: 3 }).commit);
  await seedBusiness({ subscriptionTier: 'premium', premiumExpiresAt: Timestamp.fromMillis(Date.now() - 1000) });
  await assertFails(publish(owner(), { ref: 'B7', offer: { bank: 'boa' }, count: 3 }).commit);
  await assertSucceeds(publish(owner(), { ref: 'B8', offer: { bank: 'telebirr' }, count: 3 }).commit);
});
test('O95: missing or malformed Premium end date = free for BOA offers; explicit null = no end', async () => {
  await seedBusiness({ subscriptionTier: 'premium' }); // no premiumExpiresAt field
  await assertFails(publish(owner(), { ref: 'B9', offer: { bank: 'boa' } }).commit);
  await seedBusiness({ subscriptionTier: 'premium', premiumExpiresAt: 'next year' });
  await assertFails(publish(owner(), { ref: 'B10', offer: { bank: 'boa' } }).commit);
  await seedBusiness({ subscriptionTier: 'free', premiumExpiresAt: Timestamp.fromMillis(Date.now() + 86400000) });
  await assertFails(publish(owner(), { ref: 'B11', offer: { bank: 'boa' } }).commit);
  await seedBusiness({ subscriptionTier: 'premium', premiumExpiresAt: null });
  await assertSucceeds(publish(owner(), { ref: 'B12', offer: { bank: 'boa' } }).commit);
});
test('offer fields are validated', async () => {
  const bad = [
    { mode: 'last_four' },                                      // payer name on LAST_FOUR
    { status: 'owner_review' },                                 // no reason
    { status: 'owner_review', reviewReason: 'equal_code' },     // name on review / one_tap review
    { amountMinor: 999 }, { amountMinor: 10000.5 }, { bank: 'mpesa' }, { codeKind: 'name' },
    { status: 'claimed' }, { candidateRequestIds: [] }, { candidateEmployeeIds: [] },
    { candidateRequestIds: Array.from({ length: 11 }, (_, i) => `r${i}`) },
    { paidAt: Timestamp.fromMillis(Date.now() + 10 * 60 * 1000) },
    { payerName: 'x'.repeat(61) }, { createdAt: Timestamp.now() }, { extra: 1 },
    { referenceId: 'DJD3R1UW8P' }, { reviewReason: 'equal_code' },
  ];
  for (const [i, offer] of bad.entries()) {
    await assertFails(publish(owner(), { ref: `BAD${i}`, offer }).commit);
  }
  await assertSucceeds(publish(owner(), { ref: 'OK1', offer: { mode: 'last_four', payerName: undefined } }).commit);
  await seedCounter(today(), 0);
  await assertSucceeds(publish(owner(), { ref: 'OK2', offer: { mode: 'last_four', payerName: undefined,
    status: 'owner_review', reviewReason: 'equal_code' } }).commit);
});
test('offer id must be the 64-hex hash and match the document', async () => {
  const db = owner();
  const b = writeBatch(db);
  b.set(doc(db, 'businesses/shop/offers/DJD3R1UW8P'), offerData('DJD3R1UW8P'));
  b.set(doc(db, 'businesses/shop/offerSecrets/DJD3R1UW8P'), { kind: 'phone', code: '1641' });
  b.set(doc(db, 'businesses/shop/dailyCounters/offers'), { day: today(), count: 1, lastOfferId: 'DJD3R1UW8P', updatedAt: serverTimestamp() });
  await assertFails(b.commit());
});
test('secret format: 4 digits for phone, 2 upper-case letters/digits for reference, kind = offer kind', async () => {
  await assertFails(publish(owner(), { ref: 'S1', secret: { kind: 'phone', code: '12a4' } }).commit);
  await assertFails(publish(owner(), { ref: 'S2', secret: { kind: 'phone', code: '123' } }).commit);
  await assertFails(publish(owner(), { ref: 'S3', secret: { kind: 'reference', code: 'ab' }, offer: { codeKind: 'reference' } }).commit);
  await assertFails(publish(owner(), { ref: 'S4', secret: { kind: 'reference', code: 'AB' } }).commit); // offer says phone
  await assertFails(publish(owner(), { ref: 'S5', secret: { kind: 'phone', code: '1641', extra: 1 } }).commit);
  await assertSucceeds(publish(owner(), { ref: 'S6', secret: { kind: 'reference', code: '8P' }, offer: { codeKind: 'reference' } }).commit);
});
test('secret is never changed or deleted; a second secret for an existing offer is denied', async () => {
  const p = publish(owner()); await assertSucceeds(p.commit);
  const ref = doc(owner(), `businesses/shop/offerSecrets/${p.id}`);
  await assertFails(updateDoc(ref, { code: '0000' }));
  await assertFails(deleteDoc(ref));
  await assertFails(setDoc(ref, { kind: 'phone', code: '0000' }));
});

// ── owner updates (Q3 / equal code) ─────────────────────────────────────────
test('owner may only make an open offer safer (ONE_TAP → LAST_FOUR, → owner review)', async () => {
  const p = publish(owner()); await assertSucceeds(p.commit);
  const ref = doc(owner(), `businesses/shop/offers/${p.id}`);
  await assertFails(updateDoc(ref, { mode: 'last_four', updatedAt: serverTimestamp() }));          // name kept
  await assertFails(updateDoc(ref, { amountMinor: 20000, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { status: 'claimed', mode: 'last_four', payerName: deleteField(), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { candidateRequestIds: ['r9'], mode: 'last_four', payerName: deleteField(), updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref, { mode: 'last_four', payerName: deleteField(), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { mode: 'one_tap', updatedAt: serverTimestamp() }));           // never back
  await assertFails(updateDoc(ref, { status: 'owner_review', updatedAt: serverTimestamp() }));    // reason required
  await assertSucceeds(updateDoc(ref, { status: 'owner_review', reviewReason: 'equal_code', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { status: 'open', reviewReason: deleteField(), updatedAt: serverTimestamp() })); // terminal
  await assertFails(deleteDoc(ref));
});

// ── isolation ──────────────────────────────────────────────────────────────
// B2 changed this test: an employee listed in candidateEmployeeIds may now READ the offer.
test('other owners see nothing; employees never see secrets or index, nor write offers (counter: O125 tests)', async () => {
  const p = publish(owner()); await assertSucceeds(p.commit);
  for (const c of ['offers', 'offerSecrets']) {
    await assertFails(getDoc(doc(env.authenticatedContext('otherOwner', {}).firestore(), `businesses/shop/${c}/${p.id}`)));
  }
  await assertFails(getDoc(doc(employee(), `businesses/shop/offerSecrets/${p.id}`)));
  await assertSucceeds(getDoc(doc(employee(), `businesses/shop/offers/${p.id}`)));
  // O125: without a profile naming his invitation the counter stays closed.
  await assertFails(getDoc(doc(employee(), 'businesses/shop/dailyCounters/offers')));
  await assertFails(getDoc(doc(employee(), 'businesses/shop/offerIndex/10000_telebirr')));
  await assertFails(publish(employee(), { ref: 'E1' }).commit);
  await assertFails(publish(env.authenticatedContext('otherOwner', {}).firestore(), { ref: 'O1' }).commit);
  await assertFails(updateDoc(doc(employee(), `businesses/shop/offers/${p.id}`),
    { mode: 'last_four', payerName: deleteField(), updatedAt: serverTimestamp() }));
  await assertSucceeds(getDoc(doc(owner(), `businesses/shop/offerSecrets/${p.id}`)));
});
// O125 (owner 2026-11-17): the shop's own connected employee may GET today's
// counter (Home "N / limit" and the full-limit stop); nothing else.
async function seedEmployeeProfile(uid, connectionId, extra = {}) {
  await admin(db => setDoc(doc(db, `users/${uid}`), { role: 'employee', entitlementConnectionId: connectionId, ...extra }));
}
test('O125: connected employee reads the counter; never lists, writes or deletes it', async () => {
  await seedCounter(today(), 7);
  await seedEmployeeProfile('employee', 'invitation');
  const snap = await assertSucceeds(getDoc(doc(employee(), 'businesses/shop/dailyCounters/offers')));
  assert.strictEqual(snap.data().count, 7);
  await assertFails(getDocs(query(collection(employee(), 'businesses/shop/dailyCounters'), limit(1))));
  await assertFails(setDoc(doc(employee(), 'businesses/shop/dailyCounters/offers'),
    { day: today(), count: 0, lastOfferId: 'x', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(employee(), 'businesses/shop/dailyCounters/offers'), { count: 0 }));
  await assertFails(deleteDoc(doc(employee(), 'businesses/shop/dailyCounters/offers')));
  await assertFails(getDoc(doc(employee(), 'businesses/shop/dailyCounters/other')));
  // A missing counter (nothing shared yet) reads as "does not exist", not an error.
  await env.clearFirestore(); await seedBusiness(); await seedEmployeeProfile('employee', 'invitation');
  const empty = await assertSucceeds(getDoc(doc(employee(), 'businesses/shop/dailyCounters/offers')));
  assert.strictEqual(empty.exists(), false);
  // The owner still reads (get + list) as before.
  await seedCounter(today(), 2);
  await assertSucceeds(getDoc(doc(owner(), 'businesses/shop/dailyCounters/offers')));
  await assertSucceeds(getDocs(query(collection(owner(), 'businesses/shop/dailyCounters'), limit(1))));
});
test('O125: removed, other-shop, wrong-phone and non-employee callers cannot read the counter', async () => {
  await seedCounter(today(), 7);
  const read = db => getDoc(doc(db, 'businesses/shop/dailyCounters/offers'));
  // Invitation no longer accepted (employee removed).
  await seedEmployeeProfile('employee', 'invitation');
  await admin(db => updateDoc(doc(db, 'connections/invitation'), { status: 'cancelled' }));
  await assertFails(read(employee()));
  await admin(db => updateDoc(doc(db, 'connections/invitation'), { status: 'accepted' }));
  await assertSucceeds(read(employee()));
  // Profile points at someone else's invitation.
  await seedEmployeeProfile('employee', 'invitation2');
  await assertFails(read(employee()));
  // Invitation of another shop.
  await admin(db => setDoc(doc(db, 'connections/otherShop'), { status: 'accepted', employeeUid: 'employee',
    employeePhoneNumber: phone, ownerUid: 'otherOwner', ownerBusinessId: 'other' }));
  await seedEmployeeProfile('employee', 'otherShop');
  await assertFails(read(employee()));
  // Rule 18: same owner, his SECOND shop's invitation does not open this shop.
  await admin(async db => {
    await setDoc(doc(db, 'businesses/shop2'), { businessId: 'shop2', ownerId: 'owner', businessName: 'Shop 2' });
    await setDoc(doc(db, 'connections/shop2Invite'), { status: 'accepted', employeeUid: 'employee',
      employeePhoneNumber: phone, ownerUid: 'owner', ownerBusinessId: 'shop2' });
    await setDoc(doc(db, 'businesses/other/dailyCounters/offers'),
      { day: today(), count: 1, lastOfferId: 'x', updatedAt: Timestamp.now() });
  });
  await seedEmployeeProfile('employee', 'shop2Invite');
  await assertFails(read(employee()));
  // A valid employee of 'shop' cannot read another shop's counter.
  await seedEmployeeProfile('employee', 'invitation');
  await assertSucceeds(read(employee()));
  await assertFails(getDoc(doc(employee(), 'businesses/other/dailyCounters/offers')));
  // Same uid, different verified phone.
  await seedEmployeeProfile('employee', 'invitation');
  await assertFails(read(env.authenticatedContext('employee', { phone_number: phone2 }).firestore()));
  // Not an employee profile / empty selector / signed out / another owner.
  await seedEmployeeProfile('employee', 'invitation', { role: 'owner' });
  await assertFails(read(employee()));
  await seedEmployeeProfile('employee', '');
  await assertFails(read(employee()));
  await assertFails(read(env.unauthenticatedContext().firestore()));
  await assertFails(read(env.authenticatedContext('otherOwner', {}).firestore()));
});
test('index: owner-only, at most 10 entries, server time', async () => {
  const ref = doc(owner(), 'businesses/shop/offerIndex/10000_telebirr');
  await assertSucceeds(setDoc(ref, { entries: [], overflowUntil: Timestamp.now(), updatedAt: serverTimestamp() }));
  await assertFails(setDoc(ref, { entries: Array.from({ length: 11 }, (_, i) => ({ id: `${i}`, at: Timestamp.now() })), updatedAt: serverTimestamp() }));
  await assertFails(setDoc(ref, { entries: [], updatedAt: Timestamp.now() }));
  await assertFails(setDoc(ref, { entries: [], updatedAt: serverTimestamp(), extra: 1 }));
  await assertFails(deleteDoc(ref));
  await assertFails(setDoc(doc(employee(), 'businesses/shop/offerIndex/10000_telebirr'), { entries: [], updatedAt: serverTimestamp() }));
});

// ═════════════════════════════ PART B2-1 ═════════════════════════════════
const MIN = 60 * 1000;
const reqPath = rid => `businesses/shop/paymentRequests/${rid}`;
const counterPath = (uid = 'employee') => `businesses/shop/entryCounters/${uid}`;

async function seedRequest(rid, { uid = 'employee', minutesAgo = 1, status = 'pending', amountMinor = 10000,
  bank = 'telebirr', extra = {} } = {}) {
  await admin(db => setDoc(doc(db, reqPath(rid)), {
    requestId: rid, businessId: 'shop', employeeId: uid, ownerId: 'owner',
    connectionId: uid === 'employee' ? 'invitation' : 'invitation2', slotId: `${uid}_1`,
    amountMinor, bank, status, createdAt: Timestamp.fromMillis(Date.now() - minutesAgo * MIN), ...extra,
  }));
}
const withEntry = (code, at = Timestamp.now()) => ({ attempt1: code, attempt1At: at });

async function seedOffer(ref, { mode = 'last_four', code = '1641', kind = 'phone', requests = ['r1'],
  employees = ['employee'], status = 'open', payerName, createdMinAgo = 0 } = {}) {
  const id = oid(ref);
  await admin(async db => {
    await setDoc(doc(db, `businesses/shop/offers/${id}`), {
      offerId: id, businessId: 'shop', amountMinor: 10000, bank: 'telebirr',
      paidAt: Timestamp.fromMillis(Date.now() - MIN), mode, codeKind: kind, candidateRequestIds: requests,
      candidateEmployeeIds: employees, status, createdAt: Timestamp.fromMillis(Date.now() - createdMinAgo * MIN),
      ...(payerName ? { payerName } : {}),
    });
    await setDoc(doc(db, `businesses/shop/offerSecrets/${id}`), { kind, code });
  });
  return id;
}
const seedEntries = (data, uid = 'employee') =>
  admin(db => setDoc(doc(db, counterPath(uid)), { updatedAt: Timestamp.now(), ...data }));

// Step 1 (mirrors the employee app): entry n on the own request + counter +1, one commit.
// counter = null → leave the counter out of the commit.
function enter(db, rid, n, code, { uid = 'employee', counter = {}, extra = {} } = {}) {
  const b = writeBatch(db);
  b.update(doc(db, reqPath(rid)), { [`attempt${n}`]: code, [`attempt${n}At`]: serverTimestamp(), updatedAt: serverTimestamp(), ...extra });
  if (counter !== null) b.set(doc(db, counterPath(uid)),
    { day: today(), dayWrong: 1, streak: 1, lastRequestId: rid, lastN: n, updatedAt: serverTimestamp(), ...counter });
  return b.commit();
}

// Step 2: offer open → claimed + request pending → confirmed (+ refund for LAST_FOUR), one commit.
function claim(db, id, rid, { uid = 'employee', counter = {}, withCounter = true, withRequest = true } = {}) {
  const b = writeBatch(db);
  b.update(doc(db, `businesses/shop/offers/${id}`),
    { status: 'claimed', claimedRequestId: rid, claimedBy: uid, claimedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  if (withRequest) b.update(doc(db, reqPath(rid)),
    { status: 'confirmed', matchedOfferId: id, matchedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  if (withCounter) b.update(doc(db, counterPath(uid)), { settledOfferId: id, updatedAt: serverTimestamp(), ...counter });
  return b.commit();
}

// ── reads ──────────────────────────────────────────────────────────────────
test('B2: a listed employee reads the offer (bounded list); others and secrets stay closed', async () => {
  const id = await seedOffer('READ');
  await assertSucceeds(getDoc(doc(employee(), `businesses/shop/offers/${id}`)));
  await assertFails(getDoc(doc(employee2(), `businesses/shop/offers/${id}`)));
  await assertFails(getDoc(doc(employee(), `businesses/shop/offerSecrets/${id}`)));
  const offers = collection(employee(), 'businesses/shop/offers');
  await assertSucceeds(getDocs(query(offers, where('candidateEmployeeIds', 'array-contains', 'employee'), limit(10))));
  await assertFails(getDocs(query(offers, where('candidateEmployeeIds', 'array-contains', 'employee'), limit(11))));
  await assertFails(getDocs(query(offers, limit(10))));
});

// ── step 1: entries ────────────────────────────────────────────────────────
test('B2 step 1: an entry is written once, only on the own live request, and counted +1 in the same commit', async () => {
  await seedRequest('r1');
  await assertFails(enter(employee(), 'r1', 1, '1641', { counter: null }));                  // not counted
  await assertFails(enter(employee(), 'r1', 1, '1641', { counter: { dayWrong: 2, streak: 2 } })); // +2
  await assertFails(enter(employee(), 'r1', 2, '1641'));                                     // 2 before 1
  await assertSucceeds(enter(employee(), 'r1', 1, '1641'));
  await assertFails(enter(employee(), 'r1', 1, '0000', { counter: { lastN: 2, dayWrong: 2, streak: 2 } })); // rewrite
  await assertSucceeds(enter(employee(), 'r1', 2, '1640', { counter: { dayWrong: 2, streak: 2 } }));
  // Owner 2026-11-01 (§7l): a 3rd entry is allowed, a 4th is not.
  await assertFails(enter(employee(), 'r1', 4, '2222', { counter: { dayWrong: 3, streak: 3 } }));  // 4 before 3
  await assertSucceeds(enter(employee(), 'r1', 3, '1111', { counter: { dayWrong: 3, streak: 3 } }));
  await assertFails(enter(employee(), 'r1', 4, '2222', { counter: { dayWrong: 4, streak: 4 } }));  // max 3
  await seedRequest('r2');
  await assertFails(setDoc(doc(employee(), counterPath()), { day: today(), dayWrong: 4, streak: 4,
    lastRequestId: 'r2', lastN: 1, updatedAt: serverTimestamp() }));                         // counter alone
  // 3 wrong in a row already: a 2-character entry (stricter 5 / 3) is refused, 4 digits not.
  await assertFails(enter(employee(), 'r2', 1, '8P', { counter: { dayWrong: 4, streak: 4 } }));
  await seedEntries({ day: today(), dayWrong: 0, streak: 0, lastRequestId: 'x', lastN: 1 });
  await assertFails(enter(employee(), 'r2', 1, '12a4', { counter: { dayWrong: 1, streak: 1 } }));
  await assertFails(enter(employee(), 'r2', 1, '8p', { counter: { dayWrong: 1, streak: 1 } }));
  await assertSucceeds(enter(employee(), 'r2', 1, '8P', { counter: { dayWrong: 1, streak: 1 } }));
  // Fresh counter, so the next denials come from the request, not from the lock.
  await seedEntries({ day: today(), dayWrong: 0, streak: 0, lastRequestId: 'x', lastN: 1 });
  await seedRequest('r3', { uid: 'employee2' });
  await assertFails(enter(employee(), 'r3', 1, '1641'));                                     // not his
  await seedRequest('r4', { minutesAgo: 8 });
  await assertFails(enter(employee(), 'r4', 1, '1641'));                                     // 5 + 2 min over
  await seedRequest('r5', { status: 'cancelled' });
  await assertFails(enter(employee(), 'r5', 1, '1641'));
  await seedRequest('r6');
  await assertSucceeds(enter(employee(), 'r6', 1, '1641'));                                  // control
  await seedRequest('r7');
  await admin(db => updateDoc(doc(db, 'connections/invitation'), { status: 'removed' }));
  await assertFails(enter(employee(), 'r7', 1, '1641', { counter: { dayWrong: 2, streak: 2 } })); // removed employee
  await assertFails(deleteDoc(doc(employee(), counterPath())));
  await assertFails(getDoc(doc(employee2(), counterPath())));
  await assertSucceeds(getDoc(doc(owner(), counterPath())));
});
// Owner 2026-11-01 (§7l): widened from 5 / 3 to 10 a day / 6 in a row.
test('B2 lock: 10 wrong a UTC day or 6 in a row → no entry until the next day', async () => {
  for (const r of ['a', 'b', 'c', 'd', 'e']) await seedRequest(r);
  await seedEntries({ day: today(), dayWrong: 10, streak: 0, lastRequestId: 'x', lastN: 1 });
  await assertFails(enter(employee(), 'a', 1, '1641', { counter: { dayWrong: 11, streak: 1 } }));
  await seedEntries({ day: today(), dayWrong: 6, streak: 6, lastRequestId: 'x', lastN: 1 });
  await assertFails(enter(employee(), 'b', 1, '1641', { counter: { dayWrong: 7, streak: 7 } }));
  await seedEntries({ day: today(), dayWrong: 9, streak: 5, lastRequestId: 'x', lastN: 1 });
  await assertSucceeds(enter(employee(), 'c', 1, '1641', { counter: { dayWrong: 10, streak: 6 } })); // 10th allowed
  await seedEntries({ day: today() - 1, dayWrong: 10, streak: 6, lastRequestId: 'x', lastN: 1 });
  await assertFails(enter(employee(), 'd', 1, '1641', { counter: { dayWrong: 11, streak: 7 } }));
  await assertSucceeds(enter(employee(), 'd', 1, '1641', { counter: { dayWrong: 1, streak: 1 } })); // new day
  await seedEntries({ day: today(), dayWrong: 1, streak: 1, lastRequestId: 'x', lastN: 1, settledOfferId: 'o' });
  await assertFails(enter(employee(), 'e', 1, '1641', { counter: { dayWrong: 2, streak: 2 } })); // settled dropped
  await assertSucceeds(enter(employee(), 'e', 1, '1641', { counter: { dayWrong: 2, streak: 2, settledOfferId: 'o' } }));
});

// ── step 2: claims ────────────────────────────────────────────────────────
test('B2 step 2: the right code claims; offer, request and exactly one refund travel together', async () => {
  await seedRequest('r1', { extra: withEntry('1641') });
  await seedEntries({ day: today(), dayWrong: 1, streak: 1, lastRequestId: 'r1', lastN: 1 });
  const id = await seedOffer('C1');
  await assertFails(claim(employee(), id, 'r1', { withCounter: false }));
  await assertFails(claim(employee(), id, 'r1', { withRequest: false, counter: { dayWrong: 0, streak: 0 } }));
  await assertFails(claim(employee(), id, 'r1', { counter: { dayWrong: 1, streak: 1 } }));   // no refund
  await assertFails(claim(employee(), id, 'r1', { counter: { dayWrong: -1, streak: 0 } }));  // two refunds
  await assertSucceeds(claim(employee(), id, 'r1', { counter: { dayWrong: 0, streak: 0 } }));
  await admin(async db => {
    assert.equal((await getDoc(doc(db, `businesses/shop/offers/${id}`))).data().status, 'claimed');
    assert.equal((await getDoc(doc(db, reqPath('r1')))).data().status, 'confirmed');
  });
  await assertFails(claim(employee(), id, 'r1', { counter: { dayWrong: 0, streak: 0 } }));   // first claim won
});
test('B2: the second entry can claim too (refund is still one)', async () => {
  await seedRequest('r1', { extra: { ...withEntry('0000'), attempt2: '1641', attempt2At: Timestamp.now() } });
  await seedEntries({ day: today(), dayWrong: 2, streak: 2, lastRequestId: 'r1', lastN: 2 });
  const id = await seedOffer('C2');
  await assertFails(claim(employee(), id, 'r1', { counter: { dayWrong: 0, streak: 0 } }));
  await assertSucceeds(claim(employee(), id, 'r1', { counter: { dayWrong: 1, streak: 0 } }));
});
test('B2: wrong code, foreign / expired / other-amount request or removed employee cannot claim', async () => {
  const refund = rid => seedEntries({ day: today(), dayWrong: 1, streak: 1, lastRequestId: rid, lastN: 1 });
  const ok = { counter: { dayWrong: 0, streak: 0 } };
  await seedRequest('w', { extra: withEntry('0000') }); await refund('w');
  await assertFails(claim(employee(), await seedOffer('W', { requests: ['w'] }), 'w', ok));
  await seedRequest('n', { extra: withEntry('1641') }); await refund('n');
  await assertFails(claim(employee(), await seedOffer('N', { requests: ['r9'] }), 'n', ok));
  await seedRequest('x', { minutesAgo: 8, extra: withEntry('1641', Timestamp.fromMillis(Date.now() - 7 * MIN)) }); await refund('x');
  // §7n: request time over AND the offer's 10-minute verify window over.
  await assertFails(claim(employee(), await seedOffer('X', { requests: ['x'], createdMinAgo: 11 }), 'x', ok));
  await seedRequest('m', { amountMinor: 20000, extra: withEntry('1641') }); await refund('m');
  await assertFails(claim(employee(), await seedOffer('M', { requests: ['m'] }), 'm', ok));
  await seedRequest('e2', { uid: 'employee2', extra: withEntry('1641') }); await refund('e2');
  await assertFails(claim(employee(), await seedOffer('E2', { requests: ['e2'], employees: ['employee', 'employee2'] }), 'e2', ok));
  await seedRequest('q', { extra: withEntry('1641') }); await refund('q');
  const q = await seedOffer('Q', { requests: ['q'] });
  await admin(db => updateDoc(doc(db, 'connections/invitation'), { status: 'removed' }));
  await assertFails(claim(employee(), q, 'q', ok));
});
test('B2 R8: refund only for an entry made today; streak reset only when it is the latest entry', async () => {
  await seedRequest('r1', { extra: withEntry('1641') });
  await seedEntries({ day: today(), dayWrong: 3, streak: 2, lastRequestId: 'r9', lastN: 1 });
  const a = await seedOffer('R8A');
  await assertFails(claim(employee(), a, 'r1', { counter: { dayWrong: 2, streak: 0 } }));
  await assertSucceeds(claim(employee(), a, 'r1', { counter: { dayWrong: 2, streak: 2 } }));
  // Entry from before the UTC day change (request crossed midnight): no dayWrong refund.
  await seedRequest('r2', { extra: withEntry('1641', Timestamp.fromMillis(Date.now() - 86400000)) });
  await seedEntries({ day: today(), dayWrong: 2, streak: 1, lastRequestId: 'r2', lastN: 1 });
  const b = await seedOffer('R8B', { requests: ['r2'] });
  await assertFails(claim(employee(), b, 'r2', { counter: { dayWrong: 1, streak: 0 } }));
  await assertSucceeds(claim(employee(), b, 'r2', { counter: { dayWrong: 2, streak: 0 } }));
});
test('B2: no refund without a claim, and none on a ONE_TAP claim', async () => {
  await seedEntries({ day: today(), dayWrong: 3, streak: 2, lastRequestId: 'r1', lastN: 1 });
  await assertFails(updateDoc(doc(employee(), counterPath()),
    { dayWrong: 2, streak: 0, settledOfferId: oid('NONE'), updatedAt: serverTimestamp() }));
  await seedRequest('r1');
  const t = await seedOffer('T', { mode: 'one_tap', payerName: 'ABEBE', requests: ['r1'] });
  await assertFails(claim(employee(), t, 'r1', { counter: { dayWrong: 2, streak: 0 } }));
  await assertSucceeds(claim(employee(), t, 'r1', { withCounter: false }));
});

// ── ONE_TAP ────────────────────────────────────────────────────────────────
test('B2 ONE_TAP: ✅ confirms without a code; ❌ sends the offer to the owner and keeps the request pending', async () => {
  await seedRequest('r1');
  const id = await seedOffer('T1', { mode: 'one_tap', payerName: 'ABEBE', requests: ['r1'] });
  const ref = doc(employee(), `businesses/shop/offers/${id}`);
  await assertFails(updateDoc(ref, { status: 'owner_review', reviewReason: 'not_mine', updatedAt: serverTimestamp() })); // name kept
  await assertFails(updateDoc(doc(employee2(), `businesses/shop/offers/${id}`),
    { status: 'owner_review', reviewReason: 'not_mine', payerName: deleteField(), updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref, { status: 'owner_review', reviewReason: 'not_mine', payerName: deleteField(), updatedAt: serverTimestamp() }));
  await admin(async db => assert.equal((await getDoc(doc(db, reqPath('r1')))).data().status, 'pending'));
  await assertFails(claim(employee(), id, 'r1', { withCounter: false }));                    // review is terminal
  await seedRequest('r2');
  await assertSucceeds(claim(employee(), await seedOffer('T2', { mode: 'one_tap', payerName: 'ABEBE', requests: ['r2'] }), 'r2', { withCounter: false }));
  await seedRequest('r3'); await seedRequest('r4');
  await assertFails(claim(employee(), await seedOffer('T3', { mode: 'one_tap', requests: ['r3', 'r4'] }), 'r3', { withCounter: false }));
  await seedRequest('r5');
  const l = await seedOffer('L5', { requests: ['r5'] });
  await assertFails(updateDoc(doc(employee(), `businesses/shop/offers/${l}`),
    { status: 'owner_review', reviewReason: 'not_mine', updatedAt: serverTimestamp() }));       // LAST_FOUR: no reject
  await assertFails(claim(employee(), l, 'r5', { withCounter: false }));                       // LAST_FOUR: code needed
});

// ── late SMS auto-match (owner phone) ─────────────────────────────────────
function autoPublish(db, ref, rid, code, { withRequest = true, autoMatched = true, claimedBy = 'employee', count = 1 } = {}) {
  const id = oid(ref);
  const b = writeBatch(db);
  b.set(doc(db, `businesses/shop/offers/${id}`), offerData(id, {
    mode: 'last_four', payerName: undefined, status: 'claimed', candidateRequestIds: [rid],
    claimedRequestId: rid, claimedBy, claimedAt: serverTimestamp(), ...(autoMatched ? { autoMatched: true } : {}),
  }));
  b.set(doc(db, `businesses/shop/offerSecrets/${id}`), { kind: 'phone', code });
  b.set(doc(db, 'businesses/shop/dailyCounters/offers'), { day: today(), count, lastOfferId: id, updatedAt: serverTimestamp() });
  if (withRequest) b.update(doc(db, reqPath(rid)),
    { status: 'confirmed', matchedOfferId: id, matchedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  return b.commit();
}
test('B2 late SMS: the owner creates the offer already claimed only when an earlier entry equals the code', async () => {
  await seedRequest('w', { extra: withEntry('0000') });
  await assertFails(autoPublish(owner(), 'A0', 'w', '1641'));                       // entry differs
  await seedRequest('r1', { extra: withEntry('1641') });
  await assertFails(autoPublish(owner(), 'A1', 'r1', '1641', { withRequest: false }));
  await assertFails(autoPublish(owner(), 'A1', 'r1', '1641', { autoMatched: false }));
  await assertFails(autoPublish(owner(), 'A1', 'r1', '1641', { claimedBy: 'employee2' }));
  await assertFails(autoPublish(employee(), 'A1', 'r1', '1641'));
  await assertSucceeds(autoPublish(owner(), 'A1', 'r1', '1641'));
  await seedRequest('r2', { extra: withEntry('1641') });
  await admin(db => updateDoc(doc(db, 'connections/invitation'), { status: 'removed' }));
  await assertFails(autoPublish(owner(), 'A2', 'r2', '1641', { count: 2 }));        // employee removed after his entry
  await admin(db => updateDoc(doc(db, 'connections/invitation'), { status: 'accepted' }));
  await assertSucceeds(autoPublish(owner(), 'A2', 'r2', '1641', { count: 2 }));     // control
  await seedRequest('r3');
  await assertFails(updateDoc(doc(owner(), reqPath('r3')),                          // owner confirms alone
    { status: 'confirmed', matchedOfferId: oid('A1'), matchedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
});

// Review round 1 (2026-10-26): cross-document combinations, each must leave nothing changed.
test('B2: one counter step cannot cover two entries', async () => {
  await seedRequest('r1'); await seedRequest('r2');
  const db = employee();
  const b = writeBatch(db);
  for (const rid of ['r1', 'r2']) b.update(doc(db, reqPath(rid)), { attempt1: '1641', attempt1At: serverTimestamp(), updatedAt: serverTimestamp() });
  b.set(doc(db, counterPath()), { day: today(), dayWrong: 1, streak: 1, lastRequestId: 'r2', lastN: 1, updatedAt: serverTimestamp() });
  await assertFails(b.commit());
  await admin(async db2 => {
    assert.equal((await getDoc(doc(db2, reqPath('r1')))).data().attempt1, undefined);
    assert.equal((await getDoc(doc(db2, counterPath()))).exists(), false);
  });
});
test('B2: two offers cannot claim one request; one offer cannot confirm two requests', async () => {
  await seedRequest('r1', { extra: withEntry('1641') }); await seedRequest('r2', { extra: withEntry('1641') });
  await seedEntries({ day: today(), dayWrong: 1, streak: 1, lastRequestId: 'r1', lastN: 1 });
  const a = await seedOffer('TWO_A', { requests: ['r1', 'r2'] });
  const c = await seedOffer('TWO_B', { requests: ['r1', 'r2'], code: '1641' });
  const db = employee();
  const b1 = writeBatch(db);
  for (const id of [a, c]) b1.update(doc(db, `businesses/shop/offers/${id}`),
    { status: 'claimed', claimedRequestId: 'r1', claimedBy: 'employee', claimedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  b1.update(doc(db, reqPath('r1')), { status: 'confirmed', matchedOfferId: a, matchedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  b1.update(doc(db, counterPath()), { settledOfferId: a, dayWrong: 0, streak: 0, updatedAt: serverTimestamp() });
  await assertFails(b1.commit());
  const b2 = writeBatch(db);
  b2.update(doc(db, `businesses/shop/offers/${a}`),
    { status: 'claimed', claimedRequestId: 'r1', claimedBy: 'employee', claimedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  for (const rid of ['r1', 'r2']) b2.update(doc(db, reqPath(rid)),
    { status: 'confirmed', matchedOfferId: a, matchedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  b2.update(doc(db, counterPath()), { settledOfferId: a, dayWrong: 0, streak: 0, updatedAt: serverTimestamp() });
  await assertFails(b2.commit());
  await admin(async db2 => {
    for (const id of [a, c]) assert.equal((await getDoc(doc(db2, `businesses/shop/offers/${id}`))).data().status, 'open');
    for (const rid of ['r1', 'r2']) assert.equal((await getDoc(doc(db2, reqPath(rid)))).data().status, 'pending');
    assert.equal((await getDoc(doc(db2, counterPath()))).data().dayWrong, 1);
  });
  await assertSucceeds(claim(employee(), a, 'r1', { counter: { dayWrong: 0, streak: 0 } }));  // control
});

// Review round 2 (2026-10-26): without a counter (ONE_TAP), the request ↔ offer link alone must stop it.
test('B2: two ONE_TAP offers cannot claim one request', async () => {
  await seedRequest('r1');
  const a = await seedOffer('TAP_A', { mode: 'one_tap', payerName: 'ABEBE', requests: ['r1'] });
  const c = await seedOffer('TAP_B', { mode: 'one_tap', payerName: 'ABEBE', requests: ['r1'], code: '9999' });
  const db = employee();
  const b = writeBatch(db);
  for (const id of [a, c]) b.update(doc(db, `businesses/shop/offers/${id}`),
    { status: 'claimed', claimedRequestId: 'r1', claimedBy: 'employee', claimedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  b.update(doc(db, reqPath('r1')), { status: 'confirmed', matchedOfferId: a, matchedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  await assertFails(b.commit());
  await admin(async db2 => {
    for (const id of [a, c]) assert.equal((await getDoc(doc(db2, `businesses/shop/offers/${id}`))).data().status, 'open');
    assert.equal((await getDoc(doc(db2, reqPath('r1')))).data().status, 'pending');
  });
  await assertSucceeds(claim(employee(), a, 'r1', { withCounter: false }));                   // control
});

// ═══════════ Owner 2026-10-31 (§7k): first names only for 2+ similar payments ═══════════
const hintPath = id => `businesses/shop/offerHints/${id}`;
const hint = (firstName = 'Abebe', o = {}) => ({ firstName, createdAt: serverTimestamp(), ...o });

test('§7k hint: the owner writes a first name once, letters only, ≤ 20, for an open offer', async () => {
  const id = await seedOffer('H1');
  await assertFails(setDoc(doc(owner(), hintPath(id)), hint('Abebe2')));            // digit
  await assertFails(setDoc(doc(owner(), hintPath(id)), hint('0911223344')));
  await assertFails(setDoc(doc(owner(), hintPath(id)), hint('A'.repeat(21))));
  await assertFails(setDoc(doc(owner(), hintPath(id)), hint('')));
  await assertFails(setDoc(doc(owner(), hintPath(id)), hint('Abebe', { phone: '1641' })));
  await assertFails(setDoc(doc(owner(), hintPath(id)), { firstName: 'Abebe', createdAt: Timestamp.now() }));
  await assertFails(setDoc(doc(employee(), hintPath(id)), hint()));
  await assertFails(setDoc(doc(owner(), hintPath(oid('NOPE'))), hint()));            // no such offer
  await assertSucceeds(setDoc(doc(owner(), hintPath(id)), hint('ተስፋዬ')));
  await assertFails(setDoc(doc(owner(), hintPath(id)), hint('Other')));               // never changed
  await assertFails(deleteDoc(doc(owner(), hintPath(id))));
  const reviewed = await seedOffer('H2', { status: 'owner_review' });
  await admin(db => updateDoc(doc(db, `businesses/shop/offers/${reviewed}`), { reviewReason: 'equal_code' }));
  await assertFails(setDoc(doc(owner(), hintPath(reviewed)), hint()));                // not open
});

test('§7k hint: an employee reads it only with showNames (open) or after HE claimed it', async () => {
  await seedRequest('r1');
  const id = await seedOffer('H3', { employees: ['employee', 'employee2'] });
  await admin(db => setDoc(doc(db, hintPath(id)), { firstName: 'Abebe', createdAt: Timestamp.now() }));
  await assertSucceeds(getDoc(doc(owner(), hintPath(id))));
  await assertFails(getDoc(doc(employee(), hintPath(id))));                           // single payment: no name
  await assertFails(getDocs(query(collection(employee(), 'businesses/shop/offerHints'), limit(1))));
  // Owner switches names on (2+ similar payments) — only on, never off.
  const offerRef = doc(owner(), `businesses/shop/offers/${id}`);
  await assertFails(updateDoc(offerRef, { showNames: false, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(offerRef, { showNames: true, amountMinor: 20000, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(employee(), `businesses/shop/offers/${id}`), { showNames: true, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(offerRef, { showNames: true, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(offerRef, { showNames: deleteField(), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(offerRef, { showNames: false, updatedAt: serverTimestamp() }));
  await assertSucceeds(getDoc(doc(employee(), hintPath(id))));
  await assertFails(getDoc(doc(env.authenticatedContext('stranger', {}).firestore(), hintPath(id))));
  // Downgrade / review still work with showNames on; review hides the name again.
  await assertSucceeds(updateDoc(offerRef, { status: 'owner_review', reviewReason: 'equal_code', updatedAt: serverTimestamp() }));
  await assertFails(getDoc(doc(employee(), hintPath(id))));
  // Claimed: only the employee who claimed it.
  const c = await seedOffer('H4', { employees: ['employee', 'employee2'] });
  await admin(async db => {
    await setDoc(doc(db, hintPath(c)), { firstName: 'Kebede', createdAt: Timestamp.now() });
    await updateDoc(doc(db, `businesses/shop/offers/${c}`), { status: 'claimed', claimedBy: 'employee', claimedRequestId: 'r1' });
  });
  await assertSucceeds(getDoc(doc(employee(), hintPath(c))));
  await assertFails(getDoc(doc(employee2(), hintPath(c))));
  await assertFails(updateDoc(doc(owner(), `businesses/shop/offers/${c}`), { showNames: true, updatedAt: serverTimestamp() }));
});

test('§7k: old publishes still pass (no showNames at create); a ONE_TAP downgrade may switch names on', async () => {
  const p = publish(owner()); await assertSucceeds(p.commit);
  await assertFails(publish(owner(), { ref: 'REF2', offer: { showNames: true } }).commit); // never at create
  const ref = doc(owner(), `businesses/shop/offers/${p.id}`);
  await assertFails(updateDoc(ref, { showNames: true, updatedAt: serverTimestamp() }));     // still ONE_TAP + name
  await assertSucceeds(updateDoc(ref, { mode: 'last_four', payerName: deleteField(), showNames: true, updatedAt: serverTimestamp() }));
});

// Owner 2026-10-31 (§7k): the typed number — not an older saved one — must be the code.
function claimWith(db, id, rid, entry, counter) {
  const b = writeBatch(db);
  b.update(doc(db, `businesses/shop/offers/${id}`), { status: 'claimed', claimedRequestId: rid, claimedBy: 'employee',
    claimedAt: serverTimestamp(), updatedAt: serverTimestamp(), ...(entry === undefined ? {} : { claimedEntry: entry }) });
  b.update(doc(db, reqPath(rid)), { status: 'confirmed', matchedOfferId: id, matchedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  b.update(doc(db, counterPath()), { settledOfferId: id, updatedAt: serverTimestamp(), ...counter });
  return b.commit();
}
const twoEntries = { attempt1: '1641', attempt1At: Timestamp.now(), attempt2: '2222', attempt2At: Timestamp.now() };

test('§7k claimedEntry: typing 2222 can no longer claim with an older right entry 1641', async () => {
  await seedRequest('r1', { extra: twoEntries });
  // Latest entry was on another request: refund values for slot 1 and 2 are the same.
  await seedEntries({ day: today(), dayWrong: 2, streak: 2, lastRequestId: 'r9', lastN: 1 });
  const id = await seedOffer('E1');
  await assertFails(claimWith(employee(), id, 'r1', 2, { dayWrong: 1, streak: 2 }));
  await assertFails(claimWith(employee(), id, 'r1', 3, { dayWrong: 1, streak: 2 }));
  await assertSucceeds(claimWith(employee(), id, 'r1', 1, { dayWrong: 1, streak: 2 }));
});

test('§7k claimedEntry: an older app (no claimedEntry) keeps the earlier rule; ONE_TAP never carries it', async () => {
  await seedRequest('r1', { extra: twoEntries });
  await seedEntries({ day: today(), dayWrong: 2, streak: 2, lastRequestId: 'r9', lastN: 1 });
  const id = await seedOffer('E2');
  await assertSucceeds(claimWith(employee(), id, 'r1', undefined, { dayWrong: 1, streak: 2 }));
  await seedRequest('r2');
  const t = await seedOffer('E3', { mode: 'one_tap', requests: ['r2'], payerName: 'ZERIHUN' });
  const emp = employee();
  const b = writeBatch(emp);
  b.update(doc(emp, `businesses/shop/offers/${t}`), { status: 'claimed', claimedRequestId: 'r2', claimedBy: 'employee',
    claimedAt: serverTimestamp(), updatedAt: serverTimestamp(), claimedEntry: 1 });
  b.update(doc(emp, reqPath('r2')), { status: 'confirmed', matchedOfferId: t, matchedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  await assertFails(b.commit());
});

// ═══════════ Owner 2026-11-01 (§7l): 3 entries, ONE_TAP < 300, sameCode, receipts ═══════════
const threeEntries = { attempt1: '0000', attempt1At: Timestamp.now(), attempt2: '1111', attempt2At: Timestamp.now(),
  attempt3: '1641', attempt3At: Timestamp.now() };

test('§7l: the 3rd entry can claim (claimedEntry 3); one refund; the old entries cannot', async () => {
  await seedRequest('r1', { extra: threeEntries });
  await seedEntries({ day: today(), dayWrong: 3, streak: 3, lastRequestId: 'r1', lastN: 3 });
  const id = await seedOffer('A3');
  await assertFails(claimWith(employee(), id, 'r1', 1, { dayWrong: 2, streak: 3 }));
  await assertFails(claimWith(employee(), id, 'r1', 2, { dayWrong: 2, streak: 3 }));
  await assertFails(claimWith(employee(), id, 'r1', 3, { dayWrong: 3, streak: 3 }));  // no refund
  await assertSucceeds(claimWith(employee(), id, 'r1', 3, { dayWrong: 2, streak: 0 })); // latest entry → streak 0
});

test('§7l: an older app without claimedEntry settles attempt3 when it equals the code', async () => {
  await seedRequest('r1', { extra: threeEntries });
  await seedEntries({ day: today(), dayWrong: 3, streak: 3, lastRequestId: 'r1', lastN: 3 });
  const id = await seedOffer('A4');
  await assertSucceeds(claimWith(employee(), id, 'r1', undefined, { dayWrong: 2, streak: 0 }));
});

test('§7l: ONE_TAP only below 300 birr (299.99 yes, 300 and 300.01 no); LAST_FOUR at any amount', async () => {
  await assertSucceeds(publish(owner(), { ref: 'T1', offer: { amountMinor: 29999 } }).commit);
  await seedCounter(today(), 1);
  await assertFails(publish(owner(), { ref: 'T2', offer: { amountMinor: 30000 }, count: 2 }).commit);
  await assertFails(publish(owner(), { ref: 'T3', offer: { amountMinor: 30001 }, count: 2 }).commit);
  await assertSucceeds(publish(owner(), { ref: 'T4', count: 2,
    offer: { amountMinor: 30000, mode: 'last_four', payerName: undefined } }).commit);
});

test('§7l sameCode: owner sets it only with names, only true, never removed; employee never', async () => {
  const id = await seedOffer('S1');
  const ref = doc(owner(), `businesses/shop/offers/${id}`);
  await assertFails(updateDoc(ref, { sameCode: true, updatedAt: serverTimestamp() }));                // names first
  await assertFails(updateDoc(doc(employee(), `businesses/shop/offers/${id}`),
    { showNames: true, sameCode: true, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref, { showNames: true, sameCode: true, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { sameCode: false, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { sameCode: deleteField(), updatedAt: serverTimestamp() }));
});

const receiptPath = id => `businesses/shop/offerReceipts/${id}`;
test('§7l receipt: owner writes 4 characters once; only the claimer reads it, after the claim, while employed', async () => {
  await seedRequest('r1');
  const id = await seedOffer('R1', { employees: ['employee', 'employee2'] });
  const w = o => setDoc(doc(owner(), receiptPath(id)), { refTail: 'UW8P', createdAt: serverTimestamp(), ...o });
  await assertFails(w({ refTail: 'uw8p' }));
  await assertFails(w({ refTail: 'UW8' }));
  await assertFails(w({ extra: 1 }));
  await assertFails(setDoc(doc(employee(), receiptPath(id)), { refTail: 'UW8P', createdAt: serverTimestamp() }));
  await assertSucceeds(w({}));
  await assertFails(w({ refTail: 'AAAA' }));                                                  // never changed
  await assertFails(deleteDoc(doc(owner(), receiptPath(id))));
  await assertFails(getDoc(doc(employee(), receiptPath(id))));                                 // open: never
  await assertSucceeds(getDoc(doc(owner(), receiptPath(id))));
  await admin(db => updateDoc(doc(db, `businesses/shop/offers/${id}`),
    { status: 'claimed', claimedBy: 'employee', claimedRequestId: 'r1' }));
  await assertSucceeds(getDoc(doc(employee(), receiptPath(id))));
  await assertFails(getDoc(doc(employee2(), receiptPath(id))));                                // not the claimer
  await assertFails(getDocs(query(collection(employee(), 'businesses/shop/offerReceipts'), limit(1))));
  await admin(db => updateDoc(doc(db, 'connections/invitation'), { status: 'removed' }));
  await assertFails(getDoc(doc(employee(), receiptPath(id))));                                 // removed employee
  await assertFails(getDoc(doc(employee(), hintPath(id))));
});

test('§7l: a 2-character reference entry keeps the stricter 5 a day / 3 in a row', async () => {
  for (const r of ['a', 'b', 'c']) await seedRequest(r);
  await seedEntries({ day: today(), dayWrong: 5, streak: 0, lastRequestId: 'x', lastN: 1 });
  await assertFails(enter(employee(), 'a', 1, '8P', { counter: { dayWrong: 6, streak: 1 } }));
  await assertSucceeds(enter(employee(), 'a', 1, '1641', { counter: { dayWrong: 6, streak: 1 } })); // 4 digits: 10
  await seedEntries({ day: today(), dayWrong: 3, streak: 3, lastRequestId: 'x', lastN: 1 });
  await assertFails(enter(employee(), 'b', 1, '8P', { counter: { dayWrong: 4, streak: 4 } }));
  await seedEntries({ day: today(), dayWrong: 4, streak: 2, lastRequestId: 'x', lastN: 1 });
  await assertSucceeds(enter(employee(), 'c', 1, '8P', { counter: { dayWrong: 5, streak: 3 } }));
});

// ═══════════ §7n (owner 2026-11-01): 10-minute verify window from the payment's arrival ═══════════
test('§7n entry: after the request time, allowed only for an open LAST_FOUR offer of this request inside 10 min', async () => {
  for (const r of ['a', 'b', 'c', 'd', 'e', 'f']) await seedRequest(r, { minutesAgo: 9 });   // 5 + 2 min over
  const fresh = await seedOffer('V1', { requests: ['a'], createdMinAgo: 3 });
  const old = await seedOffer('V2', { requests: ['b'], createdMinAgo: 11 });
  const other = await seedOffer('V3', { requests: ['zz'], createdMinAgo: 1 });
  const tap = await seedOffer('V4', { requests: ['d'], mode: 'one_tap', payerName: 'ABEBE', createdMinAgo: 1 });
  const taken = await seedOffer('V5', { requests: ['e'], status: 'claimed', createdMinAgo: 1 });
  await assertFails(enter(employee(), 'a', 1, '1641'));                                         // no offer named
  await assertFails(enter(employee(), 'a', 1, '1641', { extra: { entryOfferId: 'not-an-id' } }));
  await assertSucceeds(enter(employee(), 'a', 1, '1641', { extra: { entryOfferId: fresh } }));
  await seedEntries({ day: today(), dayWrong: 0, streak: 0, lastRequestId: 'x', lastN: 1 });
  await assertFails(enter(employee(), 'b', 1, '1641', { counter: { dayWrong: 1, streak: 1 }, extra: { entryOfferId: old } }));
  await assertFails(enter(employee(), 'c', 1, '1641', { counter: { dayWrong: 1, streak: 1 }, extra: { entryOfferId: other } }));
  await assertFails(enter(employee(), 'd', 1, '1641', { counter: { dayWrong: 1, streak: 1 }, extra: { entryOfferId: tap } }));
  await assertFails(enter(employee(), 'e', 1, '1641', { counter: { dayWrong: 1, streak: 1 }, extra: { entryOfferId: taken } }));
  // A live request needs no offer (older apps keep working).
  await seedRequest('g');
  await assertSucceeds(enter(employee(), 'g', 1, '1641', { counter: { dayWrong: 1, streak: 1 } }));
});

test('§7n claim: after the request time, inside the offer window yes, after it no; ONE_TAP too', async () => {
  const refund = rid => seedEntries({ day: today(), dayWrong: 1, streak: 1, lastRequestId: rid, lastN: 1 });
  const ok = { counter: { dayWrong: 0, streak: 0 } };
  await seedRequest('a', { minutesAgo: 9, extra: withEntry('1641') }); await refund('a');
  await assertSucceeds(claim(employee(), await seedOffer('W1', { requests: ['a'], createdMinAgo: 4 }), 'a', ok));
  await seedRequest('b', { minutesAgo: 9, extra: withEntry('1641') }); await refund('b');
  await assertFails(claim(employee(), await seedOffer('W2', { requests: ['b'], createdMinAgo: 11 }), 'b', ok));
  // ONE_TAP: no code, no counter; same window.
  await seedRequest('c', { minutesAgo: 9 });
  const t = await seedOffer('W3', { requests: ['c'], mode: 'one_tap', payerName: 'ABEBE', createdMinAgo: 2 });
  const emp = employee();
  const b = writeBatch(emp);
  b.update(doc(emp, `businesses/shop/offers/${t}`), { status: 'claimed', claimedRequestId: 'c', claimedBy: 'employee',
    claimedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  b.update(doc(emp, reqPath('c')), { status: 'confirmed', matchedOfferId: t, matchedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  await assertSucceeds(b.commit());
});

test('§7n sameCodeKey: owner only, with sameCode, an offer id, never removed (may be re-pointed)', async () => {
  const id = await seedOffer('K1');
  const ref = doc(owner(), `businesses/shop/offers/${id}`);
  const key = oid('K0');
  await assertFails(updateDoc(ref, { showNames: true, sameCodeKey: key, updatedAt: serverTimestamp() }));         // no sameCode
  await assertFails(updateDoc(ref, { showNames: true, sameCode: true, sameCodeKey: 'x', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(employee(), `businesses/shop/offers/${id}`),
    { showNames: true, sameCode: true, sameCodeKey: key, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref, { showNames: true, sameCode: true, sameCodeKey: key, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref, { sameCodeKey: oid('K2'), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { sameCodeKey: deleteField(), updatedAt: serverTimestamp() }));
});

// ═══════════════ PART 2 (owner 2026-11-03): O91 add one request · O85 receipt ═══════════════
const offerPath = id => `businesses/shop/offers/${id}`;
const addReq = (db, id, o) => updateDoc(doc(db, offerPath(id)), { updatedAt: serverTimestamp(), ...o });

test('O91: the owner adds ONE fitting request to an open offer; employees never can', async () => {
  await seedRequest('r1', { status: 'confirmed' });
  await seedRequest('r2'); // made 1 min ago; the payment was 1 min ago too → fits
  const id = await seedOffer('L1');
  const ok = { candidateRequestIds: ['r1', 'r2'], candidateEmployeeIds: ['employee'] };
  await assertFails(addReq(employee(), id, ok));
  await assertFails(addReq(owner(), id, { ...ok, candidateRequestIds: ['r2', 'r1'] }));        // order kept
  await assertFails(addReq(owner(), id, { ...ok, candidateRequestIds: ['r2'] }));              // never drops one
  await assertFails(addReq(owner(), id, { ...ok, candidateRequestIds: ['r1', 'r2', 'r3'] }));  // one at a time
  await assertFails(addReq(owner(), id, { ...ok, candidateEmployeeIds: ['employee', 'employee2'] }));
  await assertFails(addReq(owner(), id, { ...ok, status: 'owner_review' }));
  await assertFails(addReq(owner(), id, { ...ok, amountMinor: 20000 }));
  await assertSucceeds(addReq(owner(), id, ok));
  await assertFails(addReq(owner(), id, { candidateRequestIds: ['r1', 'r2', 'r2'], candidateEmployeeIds: ['employee'] }));
});

test('O91: ONE_TAP must become LAST_FOUR without the name; showNames only on', async () => {
  await seedRequest('r1');
  await seedRequest('r2');
  const id = await seedOffer('T1', { mode: 'one_tap', payerName: 'ZERIHUN WALELGN' });
  const ok = { candidateRequestIds: ['r1', 'r2'], candidateEmployeeIds: ['employee'] };
  await assertFails(addReq(owner(), id, ok));                                                  // still one_tap
  await assertFails(addReq(owner(), id, { ...ok, mode: 'last_four' }));                         // name kept
  await assertSucceeds(addReq(owner(), id, { ...ok, mode: 'last_four', payerName: deleteField(), showNames: true }));
});

test('O91: never outside the window, after an entry, for a removed employee, or a closed offer', async () => {
  await seedRequest('late', { minutesAgo: 0 });          // made now; payment 5 min ago (below) → no
  await seedRequest('typed', { extra: withEntry('1641') });
  await seedRequest('gone', { uid: 'employee2' });
  await seedRequest('other', { amountMinor: 20000 });
  await seedRequest('done', { status: 'cancelled' });
  await seedRequest('old', { minutesAgo: 8 });           // over (5 + 2 grace)
  const id = await seedOffer('W1');
  const add = (rid, emps = ['employee']) => addReq(owner(), id, { candidateRequestIds: ['r1', rid], candidateEmployeeIds: emps });
  await admin(db => updateDoc(doc(db, offerPath(id)), { paidAt: Timestamp.fromMillis(Date.now() - 5 * MIN) }));
  await assertFails(add('late'));
  await admin(db => updateDoc(doc(db, offerPath(id)), { paidAt: Timestamp.fromMillis(Date.now() - MIN) }));
  await assertFails(add('typed'));
  await assertFails(add('other'));
  await assertFails(add('done'));
  await assertFails(add('old'));
  await admin(db => updateDoc(doc(db, 'connections/invitation2'), { status: 'removed' }));
  await assertFails(add('gone', ['employee', 'employee2']));
  await admin(db => updateDoc(doc(db, 'connections/invitation2'), { status: 'accepted' }));
  await assertSucceeds(add('gone', ['employee', 'employee2']));
  const claimed = await seedOffer('W2', { status: 'claimed' });
  await assertFails(addReq(owner(), claimed, { candidateRequestIds: ['r1', 'late'], candidateEmployeeIds: ['employee'] }));
  const full = await seedOffer('W3', { requests: ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j'] });
  await seedRequest('k');
  await assertFails(addReq(owner(), full, {
    candidateRequestIds: ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k'], candidateEmployeeIds: ['employee'] }));
});

test('O85: the receipt may carry the full reference, full name and a masked account — claimer only', async () => {
  await seedRequest('r1');
  const id = await seedOffer('RC1');
  const w = o => setDoc(doc(owner(), receiptPath(id)), {
    refTail: 'UW8P', reference: 'DJD3R1UW8P', payerName: 'ZERIHUN WALELGN', payerAccount: '2519****7951',
    createdAt: serverTimestamp(), ...o });
  await assertFails(w({ payerAccount: '251911227951' }));      // unmasked
  await assertFails(w({ payerAccount: '25191****7951' }));     // more than 4 first digits
  await assertFails(w({ reference: 'DJD-3R1' }));
  await assertFails(w({ payerName: '' }));
  await assertFails(w({ payerName: 'A'.repeat(61) }));
  await assertSucceeds(w({}));
  await assertFails(getDoc(doc(employee(), receiptPath(id))));                                 // open: never
  await admin(db => updateDoc(doc(db, offerPath(id)), { status: 'claimed', claimedBy: 'employee', claimedRequestId: 'r1' }));
  await assertSucceeds(getDoc(doc(employee(), receiptPath(id))));
  await assertFails(getDoc(doc(employee2(), receiptPath(id))));
});

// ── PR 1: Single Active Owner Device (_system/internal/owners/{ownerUid}) ───
const ownerAt = authTime =>
  env.authenticatedContext('owner', { auth_time: authTime }).firestore();

test('PR1: existing shop without activeOwnerAuthTime keeps publishing offers (migration-safe)', async () => {
  await admin(db => setDoc(doc(db, '_system/internal/owners/owner'), {
    businessId: 'shop', createdAt: Timestamp.now(),
  }));
  await assertSucceeds(publish(ownerAt(1700000100), { ref: 'MIG1', count: 1 }).commit);
  // Employees never read _system/internal/owners/{ownerUid}, and still read businesses/shop.
  await assertFails(getDoc(doc(employee(), '_system/internal/owners/owner')));
  await assertSucceeds(getDoc(doc(employee(), 'businesses/shop')));
});

test('PR1: activeOwnerAuthTime must match token.auth_time, strictly increase, and never null/decrease', async () => {
  const pointerPath = '_system/internal/owners/owner';
  await admin(db => setDoc(doc(db, pointerPath), {
    businessId: 'shop', createdAt: Timestamp.now(),
  }));
  const devA = 'dev_samsung_a145f_0001';
  const devB = 'dev_tecno_spark10_0002';

  // Wrong auth_time (mismatch with JWT auth_time) is denied.
  await assertFails(updateDoc(doc(ownerAt(1700000100), pointerPath), {
    activeOwnerAuthTime: 1700000999,
    activeOwnerDeviceId: devA,
    activeOwnerDeviceLabel: 'Samsung SM-A145F',
    activeOwnerActivatedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));

  // Initial backfill succeeds when activeOwnerAuthTime == token.auth_time.
  await assertSucceeds(updateDoc(doc(ownerAt(1700000100), pointerPath), {
    activeOwnerAuthTime: 1700000100,
    activeOwnerDeviceId: devA,
    activeOwnerDeviceLabel: 'Samsung SM-A145F',
    activeOwnerActivatedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));

  // Equal, lower, null, or deleted activeOwnerAuthTime is denied.
  await assertFails(updateDoc(doc(ownerAt(1700000100), pointerPath), {
    activeOwnerAuthTime: 1700000100,
    activeOwnerDeviceId: devB,
    activeOwnerDeviceLabel: 'Tecno Spark 10',
    activeOwnerActivatedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(doc(ownerAt(1700000050), pointerPath), {
    activeOwnerAuthTime: 1700000050,
    activeOwnerDeviceId: devB,
    activeOwnerDeviceLabel: 'Tecno Spark 10',
    activeOwnerActivatedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(doc(ownerAt(1700000200), pointerPath), {
    activeOwnerAuthTime: null,
    activeOwnerDeviceId: devB,
    activeOwnerDeviceLabel: 'Tecno Spark 10',
    activeOwnerActivatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(doc(ownerAt(1700000200), pointerPath), {
    activeOwnerAuthTime: deleteField(),
    updatedAt: serverTimestamp(),
  }));

  // Strictly newer OTP session (T2 > T1) succeeds and displaces T1.
  await assertSucceeds(updateDoc(doc(ownerAt(1700000200), pointerPath), {
    activeOwnerAuthTime: 1700000200,
    activeOwnerDeviceId: devB,
    activeOwnerDeviceLabel: 'Tecno Spark 10',
    activeOwnerActivatedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));
});

test('PR1: only exact activeOwnerAuthTime session (auth_time == activeOwnerAuthTime) can write offers; both older and unclaimed newer OTP sessions are denied', async () => {
  await admin(db => setDoc(doc(db, '_system/internal/owners/owner'), {
    businessId: 'shop',
    createdAt: Timestamp.now(),
    activeOwnerAuthTime: 1700000200,
    activeOwnerDeviceId: 'dev_tecno_spark10_0002',
    activeOwnerDeviceLabel: 'Tecno Spark 10',
    activeOwnerActivatedAt: Timestamp.now(),
  }));
  await seedRequest('r1');

  const oldPhone = ownerAt(1700000100);
  const activePhone = ownerAt(1700000200);
  const unclaimedNewerOtpPhone = ownerAt(1700000300);

  // Displaced old phone AND an unclaimed newer OTP session (before PIN + takeover claim) cannot publish offers.
  await assertFails(publish(oldPhone, { ref: 'OLD1', count: 1 }).commit);
  await assertFails(publish(unclaimedNewerOtpPhone, { ref: 'UNCLAIMED1', count: 1 }).commit);
  // Active new phone publishes offers, hints, and receipts.
  const pub = publish(activePhone, { ref: 'NEW1', count: 1 });
  await assertSucceeds(pub.commit);
  await assertFails(setDoc(doc(oldPhone, `businesses/shop/offerHints/${pub.id}`), {
    firstName: 'ZERIHUN', createdAt: serverTimestamp(),
  }));
  await assertFails(setDoc(doc(oldPhone, receiptPath(pub.id)), {
    refTail: 'UW8P', createdAt: serverTimestamp(),
  }));
  await assertSucceeds(setDoc(doc(activePhone, `businesses/shop/offerHints/${pub.id}`), {
    firstName: 'ZERIHUN', createdAt: serverTimestamp(),
  }));
  await assertSucceeds(setDoc(doc(activePhone, receiptPath(pub.id)), {
    refTail: 'UW8P', createdAt: serverTimestamp(),
  }));

  // Displaced old phone cannot downgrade/update an open offer; employee can still claim/reject.
  await assertFails(updateDoc(doc(oldPhone, offerPath(pub.id)), {
    mode: 'last_four', payerName: deleteField(), updatedAt: serverTimestamp(),
  }));
  await assertSucceeds(updateDoc(doc(employee(), offerPath(pub.id)), {
    status: 'owner_review', reviewReason: 'not_mine', updatedAt: serverTimestamp(),
  }));

  // Active-device fields are forbidden on businesses/{businessId} (create/update).
  await assertFails(updateDoc(doc(activePhone, 'businesses/shop'), {
    activeOwnerAuthTime: 1700000200,
  }));

  // Owner auto-claim (offer + secret + counter + offerIndex + request confirm in 1 batch)
  // stays well within the 10-get() limit with activeOwnerAuthTime enabled, and fails for oldPhone.
  await seedRequest('r_auto', { extra: withEntry('9988') });
  const autoId = oid('AUTO_PR1');
  const makeAutoBatch = (db, countVal) => {
    const b = writeBatch(db);
    b.set(doc(db, offerPath(autoId)), offerData(autoId, {
      mode: 'last_four', payerName: undefined, candidateRequestIds: ['r_auto'],
      status: 'claimed', claimedRequestId: 'r_auto', claimedBy: 'employee',
      claimedAt: serverTimestamp(), autoMatched: true,
    }));
    b.set(doc(db, `businesses/shop/offerSecrets/${autoId}`), { kind: 'phone', code: '9988' });
    b.set(doc(db, 'businesses/shop/dailyCounters/offers'), {
      day: today(), count: countVal, lastOfferId: autoId, updatedAt: serverTimestamp(),
    });
    b.set(doc(db, 'businesses/shop/offerIndex/10000_telebirr'), {
      entries: [{ id: autoId, at: Timestamp.now() }], updatedAt: serverTimestamp(),
    });
    b.update(doc(db, 'businesses/shop/paymentRequests/r_auto'), {
      status: 'confirmed', matchedOfferId: autoId, updatedAt: serverTimestamp(),
    });
    return b;
  };
  await assertFails(makeAutoBatch(oldPhone, 2).commit());
  await assertFails(makeAutoBatch(unclaimedNewerOtpPhone, 2).commit());
  await assertSucceeds(makeAutoBatch(activePhone, 2).commit());
});

test('PR1: abandoned-shop pointer update preserves exact active-owner fields at equal auth_time or advances with strictly newer auth_time', async () => {
  const activatedAt = Timestamp.fromMillis(Date.now() - 60000);
  // No businesses/gone_shop document exists → pointer update branch is evaluated.
  await admin(db => setDoc(doc(db, '_system/internal/owners/owner'), {
    businessId: 'gone_shop',
    createdAt: activatedAt,
    activeOwnerAuthTime: 1700000200,
    activeOwnerDeviceId: 'dev_samsung_a145f_0001',
    activeOwnerDeviceLabel: 'Samsung SM-A145F',
    activeOwnerActivatedAt: activatedAt,
  }));

  // Preserving exact activeOwner* fields with matching token.auth_time succeeds.
  await assertSucceeds(setDoc(doc(ownerAt(1700000200), '_system/internal/owners/owner'), {
    businessId: 'rebuilt_shop',
    createdAt: activatedAt,
    updatedAt: serverTimestamp(),
    activeOwnerAuthTime: 1700000200,
    activeOwnerDeviceId: 'dev_samsung_a145f_0001',
    activeOwnerDeviceLabel: 'Samsung SM-A145F',
    activeOwnerActivatedAt: activatedAt,
  }));

  // Changing deviceId/label at equal auth_time is denied.
  await assertFails(setDoc(doc(ownerAt(1700000200), '_system/internal/owners/owner'), {
    businessId: 'rebuilt_shop_2',
    createdAt: activatedAt,
    updatedAt: serverTimestamp(),
    activeOwnerAuthTime: 1700000200,
    activeOwnerDeviceId: 'dev_spoofed_device_9999',
    activeOwnerDeviceLabel: 'Spoofed',
    activeOwnerActivatedAt: activatedAt,
  }));
});

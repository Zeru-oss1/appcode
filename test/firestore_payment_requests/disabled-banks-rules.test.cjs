// Step 7 / O163: shop-level bank on/off (`businesses/{bid}.disabledBanks`).
// Active owner session writes valid disabledBanks; employees read the shop with it;
// paymentRequests and offers fail closed when a bank is disabled or malformed.
const { readFileSync } = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert');
const { initializeTestEnvironment, assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const { doc, setDoc, getDoc, updateDoc, deleteField, writeBatch, serverTimestamp, Timestamp } = require('firebase/firestore');

let env;
const phone = '+251911111111';
const phone2 = '+251922222222';
const MIN = 60 * 1000;
const OWNER_PTR = '_system/internal/owners/owner';
const CANONICAL_BANKS = ['telebirr', 'cbe', 'awash', 'boa'];

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-paybirr-disabled-banks',
    firestore: {
      host: '127.0.0.1',
      port: 8080,
      rules: readFileSync(path.join(__dirname, '../../firestore.rules'), 'utf8'),
    },
  });
});
after(async () => { if (env) await env.cleanup(); });

const admin = action => env.withSecurityRulesDisabled(ctx => action(ctx.firestore()));
const as = (uid, verified) => env.authenticatedContext(uid, verified ? { phone_number: verified } : {}).firestore();
const owner = () => as('owner');
const ownerAt = authTime => env.authenticatedContext('owner', { auth_time: authTime }).firestore();
const employee = () => as('employee', phone);
const today = () => Math.floor(Date.now() / 86400000);
const inOneDay = () => Timestamp.fromMillis(Date.now() + 24 * 60 * 60 * 1000);
const oid = ref => crypto.createHash('sha256').update(`shop|${ref}`).digest('hex');
const shopRef = (db, bid = 'shop') => doc(db, `businesses/${bid}`);

const seedPointer = data => admin(db => setDoc(doc(db, OWNER_PTR), {
  businessId: 'shop',
  createdAt: Timestamp.now(),
  ...data,
}));
const setPlan = fields => admin(db => updateDoc(shopRef(db), fields));
const setDisabled = (db, value, extra = {}) => updateDoc(shopRef(db), { disabledBanks: value, ...extra });
const disabledOf = async (bid = 'shop') => {
  let v;
  await admin(async db => { v = (await getDoc(shopRef(db, bid))).data().disabledBanks; });
  return v;
};

beforeEach(async () => {
  await env.clearFirestore();
  await admin(async db => {
    const values = {
      'users/owner': { role: 'owner', phoneNumber: '+251900000000', fullName: 'Owner', createdAt: Timestamp.fromMillis(1) },
      'users/employee': {
        role: 'employee',
        phoneNumber: phone,
        fullName: 'Employee',
        connectedOwnerUid: 'owner',
        entitlementConnectionId: 'invitation',
        createdAt: Timestamp.fromMillis(1),
      },
      'users/otherOwner': { role: 'owner', phoneNumber: '+251933333333', fullName: 'Other', createdAt: Timestamp.fromMillis(1) },
      'businesses/shop': { businessId: 'shop', ownerId: 'owner', businessName: 'Shop', isPremium: false },
      'businesses/other': { businessId: 'other', ownerId: 'otherOwner', businessName: 'Other', isPremium: false },
      'connections/invitation': {
        status: 'accepted',
        employeeUid: 'employee',
        employeePhoneNumber: phone,
        ownerUid: 'owner',
        ownerBusinessId: 'shop',
      },
    };
    for (const [p, v] of Object.entries(values)) await setDoc(doc(db, p), v);
  });
});

function createRequest(db, { uid = 'employee', slot = 1, bank = 'telebirr', connectionId = 'invitation', rid } = {}) {
  const requestId = rid ?? `req_${uid}_${slot}_${Math.random().toString(36).slice(2, 8)}`;
  const sid = `${uid}_${slot}`;
  const b = writeBatch(db);
  b.set(doc(db, `businesses/shop/requestSlots/${sid}`), {
    employeeId: uid,
    slot,
    requestId,
    createdAt: serverTimestamp(),
  });
  b.set(doc(db, `businesses/shop/paymentRequests/${requestId}`), {
    requestId,
    businessId: 'shop',
    employeeId: uid,
    ownerId: 'owner',
    connectionId,
    slotId: sid,
    amountMinor: 1500,
    bank,
    status: 'pending',
    createdAt: serverTimestamp(),
  });
  return b.commit();
}

function publishOffer(db, { ref = 'REF1', bank = 'telebirr', count = 1 } = {}) {
  const id = oid(ref);
  const b = writeBatch(db);
  b.set(doc(db, `businesses/shop/offers/${id}`), {
    offerId: id,
    businessId: 'shop',
    amountMinor: 10000,
    bank,
    paidAt: Timestamp.fromMillis(Date.now() - MIN),
    mode: 'one_tap',
    codeKind: 'phone',
    candidateRequestIds: ['r1'],
    candidateEmployeeIds: ['employee'],
    status: 'open',
    createdAt: serverTimestamp(),
    payerName: 'ABEBE',
  });
  b.set(doc(db, `businesses/shop/offerSecrets/${id}`), { kind: 'phone', code: '1641' });
  b.set(doc(db, 'businesses/shop/dailyCounters/offers'), {
    day: today(),
    count,
    lastOfferId: id,
    updatedAt: serverTimestamp(),
  });
  return b.commit();
}

function autoPublishOffer(db, ref, rid, { bank = 'telebirr', code = '1641', count = 1 } = {}) {
  const id = oid(ref);
  const b = writeBatch(db);
  b.set(doc(db, `businesses/shop/offers/${id}`), {
    offerId: id,
    businessId: 'shop',
    amountMinor: 10000,
    bank,
    paidAt: Timestamp.fromMillis(Date.now() - MIN),
    mode: 'last_four',
    codeKind: 'phone',
    candidateRequestIds: [rid],
    candidateEmployeeIds: ['employee'],
    status: 'claimed',
    createdAt: serverTimestamp(),
    claimedRequestId: rid,
    claimedBy: 'employee',
    claimedAt: serverTimestamp(),
    autoMatched: true,
  });
  b.set(doc(db, `businesses/shop/offerSecrets/${id}`), { kind: 'phone', code });
  b.set(doc(db, 'businesses/shop/dailyCounters/offers'), {
    day: today(),
    count,
    lastOfferId: id,
    updatedAt: serverTimestamp(),
  });
  b.update(doc(db, `businesses/shop/paymentRequests/${rid}`), {
    status: 'confirmed',
    matchedOfferId: id,
    matchedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  return b.commit();
}

async function createBusinessWithOwner(uid, bid, extra = {}) {
  await admin(db => setDoc(doc(db, `users/${uid}`), {
    role: 'owner',
    phoneNumber: '+251955555555',
    fullName: 'New Owner',
    createdAt: Timestamp.fromMillis(1),
  }));
  const db = as(uid);
  const b = writeBatch(db);
  b.set(doc(db, `_system/internal/owners/${uid}`), { businessId: bid, createdAt: serverTimestamp() });
  b.set(doc(db, `businesses/${bid}`), {
    ownerId: uid,
    businessId: bid,
    businessName: 'New Shop',
    isPremium: false,
    setupState: 'active',
    createdAt: serverTimestamp(),
    ...extra,
  });
  return b.commit();
}

// ── 1. Active owner can set valid disabledBanks ──────────────────────────────
test('O163: active owner session can set valid disabledBanks ([], ["telebirr"], all 4)', async () => {
  await seedPointer({ activeOwnerAuthTime: 1700000200 });
  const active = ownerAt(1700000200);

  await assertSucceeds(setDisabled(active, []));
  assert.deepEqual(await disabledOf(), []);

  await assertSucceeds(setDisabled(active, ['telebirr'], { updatedAt: serverTimestamp() }));
  assert.deepEqual(await disabledOf(), ['telebirr']);

  await assertSucceeds(setDisabled(active, CANONICAL_BANKS));
  assert.deepEqual(await disabledOf(), CANONICAL_BANKS);

  await assertSucceeds(setDisabled(active, []));
  assert.deepEqual(await disabledOf(), []);
});

test('O163: migration-safe owner pointer (missing doc or missing activeOwnerAuthTime) allows owner to set disabledBanks', async () => {
  await assertSucceeds(setDisabled(owner(), ['cbe']));
  assert.deepEqual(await disabledOf(), ['cbe']);

  await seedPointer({});
  await assertSucceeds(setDisabled(ownerAt(1700000100), ['telebirr', 'boa']));
  assert.deepEqual(await disabledOf(), ['telebirr', 'boa']);
});

// ── 2. Non-active owner session, employee, and outsider CANNOT write ─────────
test('O163: displaced owner, unclaimed session, employee, and outsider cannot write disabledBanks', async () => {
  await seedPointer({ activeOwnerAuthTime: 1700000200 });

  for (const caller of [
    ownerAt(1700000100), // displaced older session
    ownerAt(1700000300), // newer session that has not claimed pointer
    owner(),             // missing auth_time claim
    employee(),          // connected employee
    as('otherOwner'),    // owner of another shop
    as('stranger', phone2),
  ]) {
    await assertFails(setDisabled(caller, ['telebirr']));
    await assertFails(setDisabled(caller, []));
  }
  assert.equal(await disabledOf(), undefined);

  // Malformed activeOwnerAuthTime in pointer fails closed
  await seedPointer({ activeOwnerAuthTime: '1700000200' });
  await assertFails(setDisabled(ownerAt(1700000200), ['telebirr']));
});

// ── 3. Invalid disabledBanks values and field deletion are rejected ──────────
test('O163: update rejects unknown banks, duplicates, >4 items, non-lists, and deleting disabledBanks', async () => {
  await seedPointer({ activeOwnerAuthTime: 1700000200 });
  const active = ownerAt(1700000200);

  const invalidValues = [
    ['dashen'],                                        // unknown bank
    ['CBE'],                                           // wrong case / display label
    ['ቴሌብር'],                                          // display label instead of canonical ID
    ['telebirr', 'mpesa'],                             // unknown mixed with valid
    [''],                                              // empty string
    ['cbe', 'cbe'],                                    // duplicates
    ['telebirr', 'cbe', 'telebirr'],                   // non-adjacent duplicates
    ['telebirr', 'cbe', 'awash', 'boa', 'dashen'],     // >4 items
    ['telebirr', 'cbe', 'awash', 'boa', 'telebirr'],   // >4 items with duplicate
    'cbe',                                             // string (non-list)
    null,                                              // null (non-list)
    123,                                               // number (non-list)
    true,                                              // boolean (non-list)
    { telebirr: true },                                // map (non-list)
    [123],                                             // non-string element
    [null],                                            // null element
  ];
  for (const bad of invalidValues) {
    await assertFails(setDisabled(active, bad));
  }

  // Deleting an existing disabledBanks field is rejected
  await assertSucceeds(setDisabled(active, ['telebirr']));
  await assertFails(updateDoc(shopRef(active), { disabledBanks: deleteField() }));
  assert.deepEqual(await disabledOf(), ['telebirr']);

  await assertSucceeds(setDisabled(active, []));
  await assertFails(updateDoc(shopRef(active), { disabledBanks: deleteField() }));
  assert.deepEqual(await disabledOf(), []);
});

test('O163: business create validates disabledBanks when present and allows omitting it', async () => {
  for (const bad of [
    ['dashen'],
    ['cbe', 'cbe'],
    ['telebirr', 'cbe', 'awash', 'boa', 'dashen'],
    'cbe',
    null,
    123,
  ]) {
    await assertFails(createBusinessWithOwner('newOwner1', 'newShop1', { disabledBanks: bad }));
  }
  await assertSucceeds(createBusinessWithOwner('newOwner1', 'newShop1', { disabledBanks: ['telebirr', 'boa'] }));
  assert.deepEqual(await disabledOf('newShop1'), ['telebirr', 'boa']);

  await assertSucceeds(createBusinessWithOwner('newOwner2', 'newShop2'));
  assert.equal(await disabledOf('newShop2'), undefined);
});

// ── 4. Connected employee CAN get businesses/{bid} when disabledBanks exists ─
test('O163: connected employee can get businesses/{bid} when disabledBanks is present; outsiders still denied', async () => {
  await seedPointer({ activeOwnerAuthTime: 1700000200 });
  const active = ownerAt(1700000200);

  for (const list of [[], ['telebirr'], CANONICAL_BANKS]) {
    await assertSucceeds(setDisabled(active, list));
    const snap = await assertSucceeds(getDoc(shopRef(employee())));
    assert.deepEqual(snap.data().disabledBanks, list);
  }

  await assertFails(getDoc(shopRef(as('otherOwner'))));
  await assertFails(getDoc(shopRef(as('stranger', phone2))));
});

test('O163: invited employee can read abandoned shop document when disabledBanks is present', async () => {
  await admin(async db => {
    await setDoc(doc(db, 'businesses/leftShop'), {
      businessId: 'leftShop',
      ownerId: 'owner',
      businessName: 'Left Shop',
      isPremium: false,
      subscriptionTier: 'free',
      premiumExpiresAt: null,
      disabledBanks: ['telebirr'],
      setupState: 'abandoned',
    });
    await setDoc(doc(db, 'connections/pendingInv'), {
      status: 'pending',
      employeePhoneNumber: phone2,
      ownerUid: 'owner',
      ownerBusinessId: 'leftShop',
    });
    await setDoc(doc(db, `invitationLocks/${phone2}/owners/owner`), {
      connectionId: 'pendingInv',
    });
  });

  const snap = await assertSucceeds(getDoc(doc(as('invitedEmp', phone2), 'businesses/leftShop')));
  assert.deepEqual(snap.data().disabledBanks, ['telebirr']);
});

// ── 5. paymentRequests create enforces plan + disabledBanks (fail closed) ────
test('O163: paymentRequests create allows enabled bank, denies disabled bank (even Free telebirr), and denies Premium bank on Free shop', async () => {
  await seedPointer({ activeOwnerAuthTime: 1700000200 });
  const active = ownerAt(1700000200);

  // Free shop with telebirr disabled: telebirr denied, cbe succeeds, awash/boa denied
  await assertSucceeds(setDisabled(active, ['telebirr']));
  await assertFails(createRequest(employee(), { slot: 1, bank: 'telebirr' }));
  await assertSucceeds(createRequest(employee(), { slot: 1, bank: 'cbe' }));
  await assertFails(createRequest(employee(), { slot: 2, bank: 'awash' }));
  await assertFails(createRequest(employee(), { slot: 2, bank: 'boa' }));

  // Re-enabling telebirr allows it again
  await assertSucceeds(setDisabled(active, []));
  await assertSucceeds(createRequest(employee(), { slot: 2, bank: 'telebirr' }));

  // Unexpired Premium shop: enabled Premium bank succeeds, disabled Premium bank denied
  await setPlan({ subscriptionTier: 'premium', premiumExpiresAt: inOneDay() });
  await assertSucceeds(setDisabled(active, ['awash']));
  await assertFails(createRequest(employee(), { slot: 3, bank: 'awash' }));
  await assertSucceeds(createRequest(employee(), { slot: 3, bank: 'boa' }));
});

test('O163: paymentRequests create fails closed if disabledBanks is corrupted (null or non-list) or Premium is expired', async () => {
  await setPlan({ subscriptionTier: 'premium', premiumExpiresAt: Timestamp.fromMillis(Date.now() - 1000), disabledBanks: [] });
  await assertFails(createRequest(employee(), { slot: 1, bank: 'boa' }));

  for (const corrupted of [null, 'cbe', 123]) {
    await setPlan({ disabledBanks: corrupted });
    await assertFails(createRequest(employee(), { slot: 1, bank: 'telebirr' }));
    await assertFails(createRequest(employee(), { slot: 1, bank: 'cbe' }));
  }
});

// ── 6. offers create enforces plan + disabledBanks (fail closed) ─────────────
test('O163: offers create denies disabled bank on Free and Premium shops, allows enabled bank', async () => {
  await seedPointer({ activeOwnerAuthTime: 1700000200 });
  const active = ownerAt(1700000200);

  // Free shop with telebirr disabled
  await assertSucceeds(setDisabled(active, ['telebirr']));
  await assertFails(publishOffer(active, { ref: 'O1', bank: 'telebirr', count: 1 }));
  await assertFails(publishOffer(active, { ref: 'O2', bank: 'awash', count: 1 }));
  await assertSucceeds(publishOffer(active, { ref: 'O3', bank: 'cbe', count: 1 }));

  // Re-enabling telebirr allows publishing it
  await assertSucceeds(setDisabled(active, []));
  await assertSucceeds(publishOffer(active, { ref: 'O4', bank: 'telebirr', count: 2 }));

  // Premium shop with boa disabled: boa denied, awash allowed
  await setPlan({ subscriptionTier: 'premium', premiumExpiresAt: null });
  await assertSucceeds(setDisabled(active, ['boa']));
  await assertFails(publishOffer(active, { ref: 'O5', bank: 'boa', count: 3 }));
  await assertSucceeds(publishOffer(active, { ref: 'O6', bank: 'awash', count: 3 }));
});

test('O163: offers create denies late-SMS auto-claim when bank is disabled and fails closed on corrupted disabledBanks', async () => {
  await seedPointer({ activeOwnerAuthTime: 1700000200 });
  const active = ownerAt(1700000200);

  await admin(db => setDoc(doc(db, 'businesses/shop/paymentRequests/r1'), {
    requestId: 'r1',
    businessId: 'shop',
    employeeId: 'employee',
    ownerId: 'owner',
    connectionId: 'invitation',
    slotId: 'employee_1',
    amountMinor: 10000,
    bank: 'telebirr',
    status: 'pending',
    createdAt: Timestamp.fromMillis(Date.now() - MIN),
    attempt1: '1641',
    attempt1At: Timestamp.now(),
  }));

  await assertSucceeds(setDisabled(active, ['telebirr']));
  await assertFails(autoPublishOffer(active, 'AC1', 'r1', { bank: 'telebirr', count: 1 }));

  for (const corrupted of [null, 'cbe', 123]) {
    await setPlan({ disabledBanks: corrupted });
    await assertFails(publishOffer(active, { ref: 'CORR1', bank: 'cbe', count: 1 }));
  }

  await setPlan({ disabledBanks: [] });
  await assertSucceeds(autoPublishOffer(active, 'AC1', 'r1', { bank: 'telebirr', count: 1 }));
});

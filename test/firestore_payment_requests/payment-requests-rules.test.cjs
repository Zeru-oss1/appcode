// O52 part 2 + Separate clocks (server part): paymentRequests + requestSlots.
// Writes mirror PaymentRequestService.create: slot + request in one commit.
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert');
const { initializeTestEnvironment, assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const { doc, setDoc, getDoc, updateDoc, deleteDoc, deleteField, collection, getDocs, query, where, orderBy, limit,
  writeBatch, serverTimestamp, Timestamp, increment } = require('firebase/firestore');

let env;
const phone = '+251911111111';
const phone2 = '+251922222222';
before(async () => {
  env = await initializeTestEnvironment({ projectId: 'demo-paybirr-payment-requests', firestore: {
    host: '127.0.0.1', port: 8080,
    rules: readFileSync(path.join(__dirname, '../../firestore.rules'), 'utf8'),
  } });
});
after(async () => { if (env) await env.cleanup(); });
const admin = action => env.withSecurityRulesDisabled(ctx => action(ctx.firestore()));
const as = (uid = 'employee', verified = phone) =>
  env.authenticatedContext(uid, verified ? { phone_number: verified } : {}).firestore();

beforeEach(async () => {
  await env.clearFirestore();
  await admin(async db => {
    const values = {
      'businesses/shop': { businessId: 'shop', ownerId: 'owner', businessName: 'Shop' },
      'businesses/other': { businessId: 'other', ownerId: 'otherOwner', businessName: 'Other' },
      'connections/invitation': { status: 'accepted', employeeUid: 'employee', employeePhoneNumber: phone, ownerUid: 'owner', ownerBusinessId: 'shop' },
      'connections/invitation2': { status: 'accepted', employeeUid: 'employee2', employeePhoneNumber: phone2, ownerUid: 'owner', ownerBusinessId: 'shop' },
    };
    for (const [p, v] of Object.entries(values)) await setDoc(doc(db, p), v);
  });
});

function create(db, { uid = 'employee', slot = 1, requestId, business = 'shop', connectionId = 'invitation',
  ownerId = 'owner', amountMinor = 1500, slotId, writeSlot = true, writeRequest = true, slotRequestId,
  bank = 'telebirr', omitBank = false } = {}) {
  const sid = slotId ?? `${uid}_${slot}`;
  const rid = requestId ?? `req_${uid}_${slot}_${Math.random().toString(36).slice(2, 8)}`;
  const batch = writeBatch(db);
  if (writeSlot) batch.set(doc(db, `businesses/${business}/requestSlots/${sid}`), {
    employeeId: uid, slot, requestId: slotRequestId ?? rid, createdAt: serverTimestamp(),
  });
  if (writeRequest) batch.set(doc(db, `businesses/${business}/paymentRequests/${rid}`), {
    requestId: rid, businessId: business, employeeId: uid, ownerId, connectionId, slotId: sid,
    amountMinor, ...(omitBank ? {} : { bank }), status: 'pending', createdAt: serverTimestamp(),
  });
  return { commit: batch.commit(), rid };
}
const cancel = (db, rid, business = 'shop') => updateDoc(doc(db, `businesses/${business}/paymentRequests/${rid}`),
  { status: 'cancelled', updatedAt: serverTimestamp() });

// Admin-seeds a held slot whose request was created `minutesAgo` minutes ago.
async function seedHeld(slot, minutesAgo, status = 'pending', uid = 'employee', extensions = null) {
  const at = Timestamp.fromMillis(Date.now() - minutesAgo * 60 * 1000);
  const rid = `old_${slot}`;
  await admin(async db => {
    await setDoc(doc(db, `businesses/shop/requestSlots/${uid}_${slot}`), { employeeId: uid, slot, requestId: rid, createdAt: at });
    await setDoc(doc(db, `businesses/shop/paymentRequests/${rid}`), { requestId: rid, businessId: 'shop', employeeId: uid,
      ownerId: 'owner', connectionId: 'invitation', slotId: `${uid}_${slot}`, amountMinor: 1500, status, createdAt: at, ...(extensions === null ? {} : { extensions }) });
  });
  return rid;
}

// ── 3-request cap ──────────────────────────────────────────────────
test('3 active requests are allowed (slots 1..3)', async () => {
  for (const slot of [1, 2, 3]) await assertSucceeds(create(as(), { slot }).commit);
});
test('4th active request is denied: every slot is held', async () => {
  for (const slot of [1, 2, 3]) await assertSucceeds(create(as(), { slot }).commit);
  for (const slot of [1, 2, 3]) await assertFails(create(as(), { slot }).commit);
});
test('a 4th slot id does not exist', async () => {
  await assertFails(create(as(), { slot: 4 }).commit);
  await assertFails(create(as(), { slot: 0 }).commit);
});
test('4th is allowed after one request is cancelled', async () => {
  const held = [];
  for (const slot of [1, 2, 3]) { const c = create(as(), { slot }); await assertSucceeds(c.commit); held.push(c.rid); }
  await assertSucceeds(cancel(as(), held[1]));
  await assertSucceeds(create(as(), { slot: 2 }).commit);
  await assertFails(create(as(), { slot: 1 }).commit);
});
// Task 6 §3m: life = 5 min × (1 + extensions); slot frees 2 min after expiry (server time).
test('slot is free again 2 min after the 5-min life (SERVER time)', async () => {
  await seedHeld(1, 7.5);
  await assertSucceeds(create(as(), { slot: 1 }).commit);
});
test('slot is still held at 6.5 min (expiry grace; phone clock cannot free it)', async () => {
  await seedHeld(1, 6.5);
  await assertFails(create(as(), { slot: 1 }).commit);
});
for (const [ext, held, free] of [[1, 11.5, 12.5], [2, 16.5, 17.5]]) test(`with ${ext} extension(s) the slot is held at ${held} min, free at ${free} min`, async () => {
  await seedHeld(1, held, 'pending', 'employee', ext);
  await assertFails(create(as(), { slot: 1 }).commit);
  await env.clearFirestore();
  await admin(db => setDoc(doc(db, 'connections/invitation'), { status: 'accepted', employeeUid: 'employee', employeePhoneNumber: phone, ownerUid: 'owner', ownerBusinessId: 'shop' }));
  await admin(db => setDoc(doc(db, 'businesses/shop'), { businessId: 'shop', ownerId: 'owner', businessName: 'Shop' }));
  await seedHeld(1, free, 'pending', 'employee', ext);
  await assertSucceeds(create(as(), { slot: 1 }).commit);
});
for (const status of ['matched', 'confirmed', 'rejected']) test(`${status} request frees its slot at once (request doc stays)`, async () => {
  const rid = await seedHeld(1, 5, status);
  await assertSucceeds(create(as(), { slot: 1 }).commit);
  let old;
  await admin(async db => { old = await getDoc(doc(db, `businesses/shop/paymentRequests/${rid}`)); });
  assert.strictEqual(old.data().status, status);
});
test('pending request inside its 5 min still holds its slot', async () => {
  await seedHeld(1, 4, 'pending');
  await assertFails(create(as(), { slot: 1 }).commit);
});
test('two phones of the same employee racing for one slot: only one passes', async () => {
  const a = create(as(), { slot: 1 });
  const b = create(as(), { slot: 1 });
  const results = await Promise.allSettled([a.commit, b.commit]);
  assert.strictEqual(results.filter(r => r.status === 'fulfilled').length, 1);
  let slot;
  await admin(async db => { slot = await getDoc(doc(db, 'businesses/shop/requestSlots/employee_1')); });
  const winner = results[0].status === 'fulfilled' ? a.rid : b.rid;
  assert.strictEqual(slot.data().requestId, winner);
});

// ── slot and request must be written together ─────────────────────
test('request without its slot is denied', async () => {
  await assertFails(create(as(), { writeSlot: false }).commit);
});
test('slot without its request is denied', async () => {
  await assertFails(create(as(), { writeRequest: false }).commit);
});
test('slot pointing at another (existing) request is denied', async () => {
  const old = await seedHeld(2, 40, 'pending');
  await assertFails(create(as(), { slot: 1, writeRequest: false, slotRequestId: old }).commit);
});
test('request pointing at a slot that names another request is denied', async () => {
  await assertFails(create(as(), { slot: 1, slotRequestId: 'someOtherRequest' }).commit);
});
test('slot number must match the slot id', async () => {
  await assertFails(create(as(), { slot: 2, slotId: 'employee_1' }).commit);
});
test('slot createdAt must be server time', async () => {
  const db = as(); const batch = writeBatch(db);
  batch.set(doc(db, 'businesses/shop/requestSlots/employee_1'), { employeeId: 'employee', slot: 1, requestId: 'r1', createdAt: Timestamp.fromMillis(Date.now() - 3600e3) });
  batch.set(doc(db, 'businesses/shop/paymentRequests/r1'), { requestId: 'r1', businessId: 'shop', employeeId: 'employee', ownerId: 'owner',
    connectionId: 'invitation', slotId: 'employee_1', amountMinor: 1500, status: 'pending', createdAt: serverTimestamp() });
  await assertFails(batch.commit());
});

// ── isolation (Rule 18) ────────────────────────────────────────────
test('another employee cannot take or overwrite my slot', async () => {
  await assertFails(create(as('employee2', phone2), { slotId: 'employee_1', connectionId: 'invitation2' }).commit);
  await assertSucceeds(create(as('employee2', phone2), { uid: 'employee2', connectionId: 'invitation2' }).commit);
});
test('cross-business request + slot is denied', async () => {
  await assertFails(create(as(), { business: 'other', ownerId: 'otherOwner' }).commit);
  await assertFails(create(as(), { business: 'other', ownerId: 'owner' }).commit);
});
test('slots: own get allowed (even empty), others denied, list denied, delete denied', async () => {
  await assertSucceeds(getDoc(doc(as(), 'businesses/shop/requestSlots/employee_1')));
  await assertFails(getDoc(doc(as(), 'businesses/shop/requestSlots/employee2_1')));
  await assertFails(getDocs(query(collection(as(), 'businesses/shop/requestSlots'), limit(3))));
  await assertSucceeds(create(as(), { slot: 1 }).commit);
  const { deleteDoc } = require('firebase/firestore');
  await assertFails(deleteDoc(doc(as(), 'businesses/shop/requestSlots/employee_1')));
});

// ── unchanged O52 part 1 / R7 behaviour ────────────────────────────
test('unverified / wrong phone, pending or other-owner invitation are denied', async () => {
  await assertFails(create(as('employee', null)).commit);
  await assertFails(create(as('employee', phone2)).commit);
  await admin(db => updateDoc(doc(db, 'connections/invitation'), { status: 'pending' }));
  await assertFails(create(as()).commit);
});
test('amount bounds 1,000..5,000,000 minor units', async () => {
  await assertFails(create(as(), { slot: 1, amountMinor: 999 }).commit);
  await assertFails(create(as(), { slot: 1, amountMinor: 5000001 }).commit);
  await assertSucceeds(create(as(), { slot: 1, amountMinor: 1000 }).commit);
  await assertSucceeds(create(as(), { slot: 2, amountMinor: 5000000 }).commit);
});
test('only the employee may cancel his own pending request; no delete; no other edits', async () => {
  const c = create(as(), { slot: 1 }); await assertSucceeds(c.commit);
  await assertFails(cancel(as('employee2', phone2), c.rid));
  await assertFails(updateDoc(doc(as(), `businesses/shop/paymentRequests/${c.rid}`), { amountMinor: 2000 }));
  await assertSucceeds(cancel(as(), c.rid));
  await assertFails(cancel(as(), c.rid));
});
test('restore query: own requests, limit <= 10; owner may read', async () => {
  await assertSucceeds(create(as(), { slot: 1 }).commit);
  const q = n => query(collection(as(), 'businesses/shop/paymentRequests'), where('employeeId', '==', 'employee'),
    where('status', '==', 'pending'), orderBy('createdAt', 'desc'), limit(n));
  await assertSucceeds(getDocs(q(10)));
  await assertFails(getDocs(q(11)));
  await assertSucceeds(getDocs(query(collection(as('owner', null), 'businesses/shop/paymentRequests'), limit(10))));
  await assertFails(getDocs(query(collection(as('employee2', phone2), 'businesses/shop/paymentRequests'), where('employeeId', '==', 'employee'), limit(10))));
});

// ── O56: re-invite after cancel creates a NEW invitation ───────────
test('O56: cancelled invitation cannot be revived; a fresh invitation can be created', async () => {
  await admin(async db => {
    await setDoc(doc(db, 'users/owner'), { role: 'owner' });
    await setDoc(doc(db, 'connections/cancelledInv'), { status: 'cancelled', employeeUid: null,
      employeePhoneNumber: '+251933333333', ownerUid: 'owner', ownerBusinessId: 'shop' });
  });
  const owner = as('owner', null);
  await assertFails(updateDoc(doc(owner, 'connections/cancelledInv'), { status: 'pending', requestedAt: serverTimestamp() }));
  await assertSucceeds(invite(owner, 'owner', 'shop', 'freshInv', 1, '+251933333333'));
});

test('Rule 18: another shop of the SAME owner is denied (invitation names one shop)', async () => {
  await admin(db => setDoc(doc(db, 'businesses/shop2'), { businessId: 'shop2', ownerId: 'owner', businessName: 'Shop 2' }));
  await assertFails(create(as(), { business: 'shop2' }).commit);
  await assertSucceeds(create(as(), { business: 'shop' }).commit);
});

// ── O60: owner removes an employee; employee role goes back to pending ──
test('O60: owner may set accepted → removed; others may not; removed is terminal', async () => {
  await assertFails(updateDoc(doc(as('otherOwner', null), 'connections/invitation'), { status: 'removed', removedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(as(), 'connections/invitation'), { status: 'removed', removedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(as('owner', null), 'connections/invitation'), { status: 'removed', removedAt: serverTimestamp(), ownerBusinessId: 'other' }));
  await assertSucceeds(updateDoc(doc(as('owner', null), 'connections/invitation'), { status: 'removed', removedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(as('owner', null), 'connections/invitation'), { status: 'accepted' }));
  await assertFails(updateDoc(doc(as(), 'connections/invitation'), { status: 'accepted', employeeUid: 'employee' }));
});
test('O60: removed employee can no longer create requests', async () => {
  await assertSucceeds(updateDoc(doc(as('owner', null), 'connections/invitation'), { status: 'removed', removedAt: serverTimestamp() }));
  await assertFails(create(as(), { slot: 1 }).commit);
});
test('O60: employee → pending only when shop pointers are dropped after removal; never → owner', async () => {
  const { deleteField } = require('firebase/firestore');
  await admin(db => setDoc(doc(db, 'users/employee'), { role: 'employee', phoneNumber: phone, fullName: 'Abebe',
    createdAt: Timestamp.fromMillis(1), connectedOwnerUid: 'owner', entitlementConnectionId: 'invitation' }));
  const me = doc(as(), 'users/employee');
  await assertFails(updateDoc(me, { role: 'owner', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField() }));
  await assertFails(updateDoc(me, { role: 'pending' }));
  await assertFails(updateDoc(me, { role: 'pending', connectedOwnerUid: deleteField() }));
  // O106: cannot drop pointers while the invitation is still accepted
  await assertFails(updateDoc(me, { role: 'pending', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField(), updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(as('owner', null), 'connections/invitation'), { status: 'removed', removedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(me, { role: 'pending', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField(), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(as('employee2', phone2), 'users/employee'), { role: 'employee' }));
});

test('Task 6: bank is required and must be a known bank', async () => {
  await assertFails(create(as(), { slot: 1, omitBank: true }).commit);
  await assertFails(create(as(), { slot: 1, bank: 'unknown' }).commit);
  await assertFails(create(as(), { slot: 1, bank: '' }).commit);
  // The seeded shop is on the free plan: its two banks go (O95: BOA / Awash below).
  for (const [i, bank] of ['telebirr', 'cbe'].entries()) {
    await assertSucceeds(create(as(), { slot: i + 1, bank }).commit);
  }
});

// ── O95 (owner 2026-11-20): Premium banks (Awash, BOA) only in a Premium shop ──
// The plan is checked on the server, so a changed (modded) employee app that
// sends bank 'boa' from a free shop is refused.
const setPlan = fields => admin(db => updateDoc(doc(db, 'businesses/shop'), fields));
const inOneDay = () => Timestamp.fromMillis(Date.now() + 24 * 60 * 60 * 1000);
test('O95: a free shop is refused a BOA / Awash request; its own banks still go', async () => {
  for (const bank of ['boa', 'awash']) await assertFails(create(as(), { slot: 1, bank }).commit);
  await assertSucceeds(create(as(), { slot: 1, bank: 'telebirr' }).commit);
  await assertSucceeds(create(as(), { slot: 2, bank: 'cbe' }).commit);
});
test('O95: a Premium shop (unexpired, or with an explicit "no end" null) may ask for BOA / Awash', async () => {
  await setPlan({ subscriptionTier: 'premium', premiumExpiresAt: inOneDay() });
  await assertSucceeds(create(as(), { slot: 1, bank: 'boa' }).commit);
  await assertSucceeds(create(as(), { slot: 2, bank: 'awash' }).commit);
  await setPlan({ premiumExpiresAt: null });
  await assertSucceeds(create(as(), { slot: 3, bank: 'boa' }).commit);
});
// The app shows a shop with no premiumExpiresAt field as free (EntitlementsService),
// so the server refuses BOA there too — the two never disagree.
test('O95: tier premium but NO premiumExpiresAt field is not Premium for BOA', async () => {
  await setPlan({ subscriptionTier: 'premium' });
  await assertFails(create(as(), { slot: 1, bank: 'boa' }).commit);
  await assertFails(create(as(), { slot: 1, bank: 'awash' }).commit);
  await assertSucceeds(create(as(), { slot: 1, bank: 'cbe' }).commit);
});
test('O95: the bank of a request can never be changed to a Premium bank afterwards', async () => {
  const { commit, rid } = create(as(), { slot: 1, bank: 'telebirr' });
  await assertSucceeds(commit);
  const ref = db => doc(db, `businesses/shop/paymentRequests/${rid}`);
  await assertFails(updateDoc(ref(as()), { bank: 'boa' }));
  await assertFails(updateDoc(ref(as()), { bank: 'boa', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref(as('owner', null)), { bank: 'boa', updatedAt: serverTimestamp() }));
  await setPlan({ subscriptionTier: 'premium', premiumExpiresAt: inOneDay() });
  await assertFails(updateDoc(ref(as()), { bank: 'boa', updatedAt: serverTimestamp() }));
});
test('O95: expired or malformed Premium is free → BOA refused, Telebirr still goes', async () => {
  await setPlan({ subscriptionTier: 'premium', premiumExpiresAt: Timestamp.fromMillis(Date.now() - 1000) });
  await assertFails(create(as(), { slot: 1, bank: 'boa' }).commit);
  await setPlan({ subscriptionTier: 'premium', premiumExpiresAt: 'next year' });
  await assertFails(create(as(), { slot: 1, bank: 'boa' }).commit);
  await setPlan({ subscriptionTier: 'free', premiumExpiresAt: inOneDay() });
  await assertFails(create(as(), { slot: 1, bank: 'boa' }).commit);
  // The old flag alone is not a plan.
  await setPlan({ subscriptionTier: deleteField(), premiumExpiresAt: deleteField(), isPremium: true });
  await assertFails(create(as(), { slot: 1, bank: 'boa' }).commit);
  await assertSucceeds(create(as(), { slot: 1, bank: 'telebirr' }).commit);
});
test('O95: Dashen is no longer a bank, also for a Premium shop', async () => {
  await assertFails(create(as(), { slot: 1, bank: 'dashen' }).commit);
  await setPlan({ subscriptionTier: 'premium', premiumExpiresAt: inOneDay() });
  await assertFails(create(as(), { slot: 1, bank: 'dashen' }).commit);
});

test('Task 6: owner phone matching query (createdAt range, limit 10) is allowed; employee cannot list the shop', async () => {
  const q = db => query(collection(db, 'businesses/shop/paymentRequests'),
    where('status', '==', 'pending'),
    where('createdAt', '>=', Timestamp.fromMillis(Date.now() - 32 * 60 * 1000)),
    where('createdAt', '<=', Timestamp.fromMillis(Date.now() + 2 * 60 * 1000)),
    orderBy('createdAt'), limit(10));
  await assertSucceeds(getDocs(q(as('owner', null))));
  await assertFails(getDocs(q(as('employee2', phone2))));
});

// ── Task 6 §3m: [+5 ደቂቃ ጨምር] — extensions 0→1→2, server-counted ─────────────
const extend = (db, rid, extensions) => updateDoc(doc(db, `businesses/shop/paymentRequests/${rid}`),
  { extensions, updatedAt: serverTimestamp() });

test('Task 6: employee may extend his live request twice, one step at a time', async () => {
  const c = create(as(), { slot: 1 }); await assertSucceeds(c.commit);
  await assertFails(extend(as(), c.rid, 2)); // no skipping
  await assertSucceeds(extend(as(), c.rid, 1));
  await assertFails(extend(as(), c.rid, 1)); // no repeat of the same step
  await assertSucceeds(extend(as(), c.rid, 2));
  await assertFails(extend(as(), c.rid, 3)); // cap 15 min
});
test('Task 6: extension is allowed within 2 min after expiry, not later', async () => {
  const rid1 = await seedHeld(1, 6.5);
  await assertSucceeds(extend(as(), rid1, 1));
  const rid2 = await seedHeld(2, 7.5);
  await assertFails(extend(as(), rid2, 1));
  const rid3 = await seedHeld(3, 11.5, 'pending', 'employee', 1);
  await assertSucceeds(extend(as(), rid3, 2));
});
test('Task 6: extension denied for others, cancelled requests, extra fields, client time', async () => {
  const c = create(as(), { slot: 1 }); await assertSucceeds(c.commit);
  await assertFails(extend(as('employee2', phone2), c.rid, 1));
  await assertFails(extend(as('owner', null), c.rid, 1));
  await assertFails(updateDoc(doc(as(), `businesses/shop/paymentRequests/${c.rid}`), { extensions: 1, updatedAt: serverTimestamp(), amountMinor: 1 }));
  await assertFails(updateDoc(doc(as(), `businesses/shop/paymentRequests/${c.rid}`), { extensions: 1, updatedAt: Timestamp.now() }));
  await assertFails(updateDoc(doc(as(), `businesses/shop/paymentRequests/${c.rid}`), { extensions: 1, updatedAt: serverTimestamp(), status: 'cancelled' }));
  await assertSucceeds(cancel(as(), c.rid));
  await assertFails(extend(as(), c.rid, 1));
});
test('Task 6: a new request cannot start with extensions', async () => {
  const db = as();
  const batch = writeBatch(db);
  batch.set(doc(db, 'businesses/shop/requestSlots/employee_1'), { employeeId: 'employee', slot: 1, requestId: 'rx', createdAt: serverTimestamp() });
  batch.set(doc(db, 'businesses/shop/paymentRequests/rx'), { requestId: 'rx', businessId: 'shop', employeeId: 'employee', ownerId: 'owner',
    connectionId: 'invitation', slotId: 'employee_1', amountMinor: 1500, bank: 'telebirr', status: 'pending', createdAt: serverTimestamp(), extensions: 2 });
  await assertFails(batch.commit());
});
test('Task 6: owner phone can count accepted employees of this shop (limit 2)', async () => {
  const snap = await assertSucceeds(getDocs(query(collection(as('owner', null), 'connections'), where('ownerUid', '==', 'owner'),
    where('ownerBusinessId', '==', 'shop'), where('status', '==', 'accepted'), limit(2))));
  assert.strictEqual(snap.size, 2);
});

// ── R4: connections are readable only by the two sides; one shop per employee ──
const phone3 = '+251933333333';
const phone4 = '+251977777777';
// employee3 is free unless employee3Owner is given; otherShop belongs to employee4.
async function seedR4({ employee3Owner = null, profile = true } = {}) {
  const requestedAt = Timestamp.fromMillis(Date.now() - 60 * 1000);
  await admin(async db => {
    await setDoc(doc(db, 'connections/otherShop'), { status: 'accepted', ownerUid: 'otherOwner', employeeUid: 'employee4',
      employeePhoneNumber: phone4, ownerBusinessId: 'other', ownerPhoneNumber: '+251944444444', requestedAt });
    await setDoc(doc(db, 'connections/invite3'), { status: 'pending', ownerUid: 'owner', employeeUid: null,
      employeePhoneNumber: phone3, ownerBusinessId: 'shop', ownerPhoneNumber: '+251955555555', requestedAt });
    if (profile) await setDoc(doc(db, 'users/employee3'), { role: 'employee', phoneNumber: phone3, createdAt: Timestamp.fromMillis(1),
      ...(employee3Owner === null ? {} : { connectedOwnerUid: employee3Owner }) });
  });
}
// Mirrors FirebaseService.acceptConnection: invitation + own profile + phone entry in one batch.
// Owner 2026-11-07: an accept also claims an employee slot of the shop.
function acceptBatch(db, invitation, ownerUid, { profile = true, profileOwner = ownerUid, status = 'accepted',
  connId = invitation, role = 'employee', entry = true, slot = 1, respondedAt = serverTimestamp(),
  business = ownerUid === 'otherOwner' ? 'other' : 'shop' } = {}) {
  const batch = writeBatch(db);
  const claim = status === 'accepted' && slot > 0;
  batch.update(doc(db, `connections/${invitation}`), { employeeUid: 'employee3', employeeName: 'Abebe', status,
    ...(claim ? { employeeSlot: slot } : {}), ...(respondedAt === null ? {} : { respondedAt }) });
  if (claim) batch.set(doc(db, `businesses/${business}/employeeSlots/${slot}`), { connectionId: invitation, createdAt: serverTimestamp() });
  if (profile) batch.update(doc(db, 'users/employee3'), { connectedOwnerUid: profileOwner,
    entitlementConnectionId: connId, role, updatedAt: serverTimestamp() });
  if (entry) batch.set(doc(db, `employeePhones/${phone3}`), { ownerUid, connectionId: invitation, updatedAt: serverTimestamp() });
  return batch.commit();
}
const acceptInvite3 = (db, opts = {}) => acceptBatch(db, 'invite3', 'owner', opts);
const connectionsOf = db => collection(db, 'connections');

test('R4: owner A cannot read owner B connections (get, list by owner, list by phone)', async () => {
  await seedR4();
  await assertFails(getDoc(doc(as('owner', null), 'connections/otherShop')));
  await assertFails(getDocs(query(connectionsOf(as('owner', null)), where('ownerUid', '==', 'otherOwner'), limit(5))));
  // The old cross-shop check in createConnectionRequest:
  await assertFails(getDocs(query(connectionsOf(as('owner', null)), where('employeePhoneNumber', '==', phone4),
    where('status', '==', 'accepted'), limit(1))));
});
test('R4: a signed-in stranger cannot get or list invitations', async () => {
  await seedR4();
  await assertFails(getDoc(doc(as('stranger', '+251966666666'), 'connections/invite3')));
  await assertFails(getDocs(query(connectionsOf(as('stranger', '+251966666666')), where('status', '==', 'pending'), limit(5))));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'connections/invite3')));
});
test('R4: employee B cannot read an invitation sent to employee A phone', async () => {
  await seedR4();
  await assertFails(getDoc(doc(as('employee2', phone2), 'connections/invite3')));
  await assertFails(getDocs(query(connectionsOf(as('employee2', phone2)), where('employeePhoneNumber', '==', phone3),
    where('status', '==', 'pending'), orderBy('requestedAt', 'desc'), limit(10))));
});
test('R4: owner reads his own invitations; invited phone reads its pending invitation', async () => {
  await seedR4();
  await assertSucceeds(getDoc(doc(as('owner', null), 'connections/invite3')));
  // owner_main_screen + createConnectionRequest queries
  await assertSucceeds(getDocs(query(connectionsOf(as('owner', null)), where('ownerUid', '==', 'owner'),
    where('status', 'in', ['pending', 'accepted']), limit(4))));
  // Bounded lists only
  await assertFails(getDocs(query(connectionsOf(as('owner', null)), where('ownerUid', '==', 'owner'), limit(25))));
  await assertFails(getDocs(query(connectionsOf(as('owner', null)), where('ownerUid', '==', 'owner'))));
  await assertSucceeds(getDocs(query(connectionsOf(as('owner', null)), where('ownerUid', '==', 'owner'),
    where('employeePhoneNumber', '==', phone3), where('status', '==', 'pending'), limit(5))));
  // listenToConnectionRequests + acceptConnection's first read
  const snap = await assertSucceeds(getDocs(query(connectionsOf(as('employee3', phone3)), where('employeePhoneNumber', '==', phone3),
    where('status', '==', 'pending'), orderBy('requestedAt', 'desc'), limit(10))));
  assert.strictEqual(snap.size, 1);
  await assertSucceeds(getDoc(doc(as('employee3', phone3), 'connections/invite3')));
  // checkEmployeeConnection / getAcceptedOwnerContact: by own UID
  await assertSucceeds(getDocs(query(connectionsOf(as('employee3', phone3)), where('employeeUid', '==', 'employee3'),
    where('status', '==', 'accepted'), limit(1))));
});
test('R4: the phone path ends when the invitation is no longer pending', async () => {
  await seedR4();
  await admin(db => updateDoc(doc(db, 'connections/invite3'), { status: 'cancelled' }));
  await assertFails(getDoc(doc(as('employee3', phone3), 'connections/invite3')));
});
test('R4: employee already connected to owner B cannot accept owner A invitation', async () => {
  await seedR4({ employee3Owner: 'otherOwner' });
  await assertFails(acceptInvite3(as('employee3', phone3)));
});
test('R4: a free employee accepts; another phone or a profile not pointed here is denied', async () => {
  await seedR4();
  await assertFails(acceptInvite3(as('employee3', phone2))); // R7: another phone
  await assertFails(acceptInvite3(as('employee3', phone3), { profile: false }));
  await assertFails(acceptInvite3(as('employee3', phone3), { profileOwner: 'otherOwner' }));
  await assertFails(acceptInvite3(as('employee3', phone3), { connId: 'otherShop' }));
  await assertFails(acceptInvite3(as('employee3', phone3), { role: 'pending' }));
  await assertFails(acceptInvite3(as('employee3', phone3), { entry: false })); // phone entry is required
  await assertSucceeds(acceptInvite3(as('employee3', phone3)));
});
test('R4: accept without an employee profile is denied (fail closed)', async () => {
  await seedR4({ profile: false });
  await assertFails(acceptInvite3(as('employee3', phone3)));
});
test('R4: rejecting needs no free profile', async () => {
  await seedR4({ employee3Owner: 'otherOwner' });
  await assertSucceeds(updateDoc(doc(as('employee3', phone3), 'connections/invite3'),
    { status: 'rejected', employeeUid: 'employee3', respondedAt: serverTimestamp() }));
});

// ── O145: the employee's answer time is the server's (O54 first-connected order) ──
test('O145: accept with a backdated or missing respondedAt is denied; server time goes', async () => {
  await seedR4();
  const me = as('employee3', phone3);
  await assertFails(acceptInvite3(me, { respondedAt: Timestamp.fromMillis(1) }));
  await assertFails(acceptInvite3(me, { respondedAt: Timestamp.fromMillis(Date.now() - 60 * 60 * 1000) }));
  await assertFails(acceptInvite3(me, { respondedAt: null }));
  await assertSucceeds(acceptInvite3(me));
});
test('O145: reject with a backdated or missing respondedAt is denied; server time goes', async () => {
  await seedR4();
  const ref = doc(as('employee3', phone3), 'connections/invite3');
  await assertFails(updateDoc(ref, { status: 'rejected', employeeUid: 'employee3', respondedAt: Timestamp.fromMillis(1) }));
  await assertFails(updateDoc(ref, { status: 'rejected', employeeUid: 'employee3' }));
  await assertSucceeds(updateDoc(ref, { status: 'rejected', employeeUid: 'employee3', respondedAt: serverTimestamp() }));
});

// ── Task 9.5: legacy paths without a rule are denied by the catch-all ──
test('Task 9.5: legacy payments/{id} and pin_attempts/{uid} are denied to everyone', async () => {
  const payment = { cashierId: 'employee', cashierName: 'E', ownerId: 'owner', amount: 10, status: 'pending',
    createdAt: serverTimestamp(), queueNumber: 1 };
  await admin(async db => {
    await setDoc(doc(db, 'users/employee'), { role: 'employee', phoneNumber: phone, fullName: 'Abebe', createdAt: Timestamp.fromMillis(1) });
    await setDoc(doc(db, 'payments/old'), { ...payment, createdAt: Timestamp.fromMillis(1) });
    await setDoc(doc(db, 'pin_attempts/employee'), { count: 1 });
  });
  await assertFails(setDoc(doc(as(), 'payments/new'), payment));
  await assertFails(getDoc(doc(as(), 'payments/old')));
  await assertFails(getDoc(doc(as('owner', null), 'payments/old')));
  await assertFails(getDoc(doc(as(), 'pin_attempts/employee')));
  await assertFails(setDoc(doc(as(), 'pin_attempts/employee'), { count: 0 }));
});

// ── O106: shop pointers follow a live accepted invitation only ──
// employee3 works for otherOwner through connections/shopB (accepted) unless shopBStatus says otherwise.
async function seedO106({ shopBStatus = 'accepted', withConnId = true } = {}) {
  await seedR4();
  await admin(async db => {
    await setDoc(doc(db, 'connections/shopB'), { status: shopBStatus, ownerUid: 'otherOwner', employeeUid: 'employee3',
      employeePhoneNumber: phone3, ownerBusinessId: 'other' });
    await setDoc(doc(db, 'users/employee3'), { role: 'employee', phoneNumber: phone3, createdAt: Timestamp.fromMillis(1),
      connectedOwnerUid: 'otherOwner', ...(withConnId ? { entitlementConnectionId: 'shopB' } : {}) });
  });
}
const leave = db => updateDoc(doc(db, 'users/employee3'), { role: 'pending', connectedOwnerUid: deleteField(),
  entitlementConnectionId: deleteField(), updatedAt: serverTimestamp() });

test('O106: a modified app cannot clear or move its shop pointer while the shop is live', async () => {
  await seedO106();
  const db = as('employee3', phone3);
  await assertFails(leave(db));
  await assertFails(updateDoc(doc(db, 'users/employee3'), { connectedOwnerUid: deleteField() }));
  await assertFails(updateDoc(doc(db, 'users/employee3'), { entitlementConnectionId: deleteField() }));
  await assertFails(updateDoc(doc(db, 'users/employee3'), { connectedOwnerUid: 'owner', entitlementConnectionId: 'invite3' }));
  await assertFails(acceptInvite3(db)); // second shop
});
test('O106: after the owner removed him, the employee leaves; then a new shop can be accepted', async () => {
  await seedO106({ shopBStatus: 'removed' });
  const db = as('employee3', phone3);
  await assertSucceeds(leave(db));
  await assertSucceeds(acceptInvite3(db));
});
test('O106: a stale pointer (removed shop) does not block accepting in one batch', async () => {
  await seedO106({ shopBStatus: 'removed' });
  await assertSucceeds(acceptInvite3(as('employee3', phone3)));
});
test('O106: a deleted old invitation counts as stale', async () => {
  await seedO106();
  await admin(db => deleteDoc(doc(db, 'connections/shopB')));
  await assertSucceeds(leave(as('employee3', phone3)));
});
test('O106: legacy pointer without invitation id blocks another owner, not the same owner', async () => {
  await seedO106({ shopBStatus: 'removed', withConnId: false });
  await assertFails(acceptInvite3(as('employee3', phone3)));
  await admin(db => updateDoc(doc(db, 'users/employee3'), { connectedOwnerUid: 'owner' }));
  await assertSucceeds(acceptInvite3(as('employee3', phone3)));
});
test('O106: legacy live employee (no invitation id) cannot clear the pointer to reach another shop', async () => {
  await seedO106({ withConnId: false });
  const db = as('employee3', phone3);
  await assertFails(leave(db));
  await assertFails(acceptInvite3(db));
});
test('O106: same owner cannot get a second live invitation accepted', async () => {
  await seedO106();
  await admin(async db => {
    await setDoc(doc(db, 'connections/shopB2'), { status: 'pending', ownerUid: 'otherOwner', employeeUid: null,
      employeePhoneNumber: phone3, ownerBusinessId: 'other' });
  });
  await assertFails(acceptBatch(as('employee3', phone3), 'shopB2', 'otherOwner'));
});
test('O106: same owner re-invites after removal - accepted in one batch', async () => {
  await seedO106({ shopBStatus: 'removed' });
  await admin(db => setDoc(doc(db, 'connections/shopB2'), { status: 'pending', ownerUid: 'otherOwner', employeeUid: null,
    employeePhoneNumber: phone3, ownerBusinessId: 'other' }));
  await assertSucceeds(acceptBatch(as('employee3', phone3), 'shopB2', 'otherOwner'));
});
test('O106: the old employee APK accept batch (no invitation id / role / phone entry) is refused', async () => {
  await seedR4();
  const db = as('employee3', phone3);
  const batch = writeBatch(db);
  batch.update(doc(db, 'connections/invite3'), { employeeUid: 'employee3', employeeName: 'Abebe', status: 'accepted',
    respondedAt: serverTimestamp() });
  batch.update(doc(db, 'users/employee3'), { connectedOwnerUid: 'owner', updatedAt: serverTimestamp() });
  await assertFails(batch.commit());
});
test('O106: scope bind may re-point the selector only to its own accepted invitation', async () => {
  await seedO106();
  const db = as('employee3', phone3);
  await admin(db2 => updateDoc(doc(db2, 'users/employee3'), { entitlementConnectionId: deleteField() }));
  await assertFails(updateDoc(doc(db, 'users/employee3'), { entitlementConnectionId: 'invite3' })); // not accepted
  await assertFails(updateDoc(doc(db, 'users/employee3'), { entitlementConnectionId: 'otherShop' })); // not his
  await assertSucceeds(updateDoc(doc(db, 'users/employee3'), { entitlementConnectionId: 'shopB' }));
});
test('O106: a new profile cannot be born with shop pointers', async () => {
  const db = as('newbie', '+251988888888');
  await assertFails(setDoc(doc(db, 'users/newbie'), { role: 'employee', phoneNumber: '+251988888888', fullName: 'Abebe',
    createdAt: serverTimestamp(), connectedOwnerUid: 'owner' }));
  await assertFails(setDoc(doc(db, 'users/newbie'), { role: 'employee', phoneNumber: '+251988888888', fullName: 'Abebe',
    createdAt: serverTimestamp(), entitlementConnectionId: 'invite3' }));
  await assertSucceeds(setDoc(doc(db, 'users/newbie'), { role: 'employee', phoneNumber: '+251988888888', fullName: 'Abebe',
    createdAt: serverTimestamp() }));
});

// ── R4 (owner 2026-11-06): "employed elsewhere?" lookup, lookup limit, 3 open invitations per phone ──
async function seedOwners() {
  await admin(async db => {
    for (const uid of ['owner', 'otherOwner', 'owner3', 'owner4']) {
      await setDoc(doc(db, `users/${uid}`), { role: 'owner', phoneNumber: '+251900000000', createdAt: Timestamp.fromMillis(1) });
    }
    await setDoc(doc(db, 'businesses/shop3'), { businessId: 'shop3', ownerId: 'owner3', businessName: 'Shop3' });
    await setDoc(doc(db, 'businesses/shop4'), { businessId: 'shop4', ownerId: 'owner4', businessName: 'Shop4' });
  });
}
// Mirrors FirebaseService.createConnectionRequest: count the number, then
// invitation + its slot + the owner's marker in one batch.
async function invite(db, ownerUid, business, id, slot, phone = phone4, { count = true, mark = true } = {}) {
  if (count) assert.strictEqual(await countLookup(db, ownerUid, phone), true);
  const batch = writeBatch(db);
  batch.set(doc(db, `connections/${id}`), { ownerUid, ownerName: 'Owner', ownerBusinessName: 'Shop',
    ownerPhoneNumber: '+251900000000', employeePhoneNumber: phone, ownerBusinessId: business,
    ...(slot ? { inviteSlot: slot } : {}), employeeUid: null, employeeName: null, status: 'pending',
    requestedAt: serverTimestamp(), respondedAt: null, note: null });
  if (slot) batch.set(doc(db, `_system/internal/inviteSlots/${phone}_${slot}`), { connectionId: id, createdAt: serverTimestamp() });
  if (mark) batch.set(doc(db, `_system/internal/inviteOwners/${phone}_${ownerUid}`), { connectionId: id, createdAt: serverTimestamp() });
  return batch.commit();
}
// Mirrors FirebaseService._countLookup: increment, else start a new window.
async function countLookup(db, uid, phone) {
  try { await updateDoc(doc(db, `_system/internal/lookupCounters/${uid}`), { count: increment(1), phone }); return true; } catch (e) { /* new window */ }
  try { await setDoc(doc(db, `_system/internal/lookupCounters/${uid}`), { count: 1, phone, windowStart: serverTimestamp() }); return true; } catch (e) { return false; }
}
const entryOf = (db, phone) => getDoc(doc(db, `employeePhones/${phone}`));

test('R4 lookup: an owner reads a phone entry only after counting that number', async () => {
  await seedR4(); await seedOwners();
  await assertSucceeds(acceptInvite3(as('employee3', phone3)));
  const other = as('otherOwner', null);
  await assertFails(entryOf(other, phone3)); // not counted
  assert.strictEqual(await countLookup(other, 'otherOwner', phone3), true);
  const snap = await assertSucceeds(entryOf(other, phone3));
  assert.strictEqual(snap.data().ownerUid, 'owner'); // "connected to another owner"
  await assertFails(entryOf(other, phone4)); // a different number needs its own count
  await assertFails(getDocs(query(collection(other, 'employeePhones'), limit(1)))); // no listing
});
test('R4 lookup: unknown number reads as free; removed employee reads as free (stale)', async () => {
  await seedR4(); await seedOwners();
  const other = as('otherOwner', null);
  assert.strictEqual(await countLookup(other, 'otherOwner', phone4), true);
  const snap = await assertSucceeds(entryOf(other, phone4));
  assert.strictEqual(snap.exists(), false);
  await assertSucceeds(acceptInvite3(as('employee3', phone3)));
  await admin(db => updateDoc(doc(db, 'connections/invite3'), { status: 'removed' }));
  assert.strictEqual(await countLookup(other, 'otherOwner', phone3), true);
  await assertFails(entryOf(other, phone3)); // stale entry: refused = free
});
test('R4 lookup: at most 5 numbers per 60 minutes; a new window starts after that', async () => {
  await seedOwners();
  const db = as('owner', null);
  for (let i = 1; i <= 5; i++) assert.strictEqual(await countLookup(db, 'owner', `+25191000000${i}`), true);
  assert.strictEqual(await countLookup(db, 'owner', '+251910000006'), false);
  await admin(d => updateDoc(doc(d, '_system/internal/lookupCounters/owner'), { windowStart: Timestamp.fromMillis(Date.now() - 61 * 60 * 1000) }));
  assert.strictEqual(await countLookup(db, 'owner', '+251910000006'), true);
});
test('R4 lookup: counter cannot be faked, reset early, read by another, or used by a non-owner', async () => {
  await seedOwners();
  const db = as('owner', null);
  assert.strictEqual(await countLookup(db, 'owner', '+251910000001'), true);
  await assertFails(updateDoc(doc(db, '_system/internal/lookupCounters/owner'), { count: 0, phone: '+251910000002' }));
  await assertFails(setDoc(doc(db, '_system/internal/lookupCounters/owner'), { count: 1, phone: '+251910000002', windowStart: serverTimestamp() }));
  await assertFails(getDoc(doc(as('otherOwner', null), '_system/internal/lookupCounters/owner')));
  await assertFails(setDoc(doc(as('otherOwner', null), '_system/internal/lookupCounters/owner'), { count: 1, phone: '+251910000002', windowStart: serverTimestamp() }));
  await assertFails(setDoc(doc(as('employee', phone), '_system/internal/lookupCounters/employee'), { count: 1, phone: '+251910000002', windowStart: serverTimestamp() }));
});
test('R4 lookup: a phone entry is written only by that phone for its own accepted invitation', async () => {
  await seedR4(); await seedOwners();
  const e3 = as('employee3', phone3);
  // no accepted invitation yet
  await assertFails(setDoc(doc(e3, `employeePhones/${phone3}`), { ownerUid: 'owner', connectionId: 'invite3', updatedAt: serverTimestamp() }));
  // someone else's accepted invitation
  await assertFails(setDoc(doc(e3, `employeePhones/${phone3}`), { ownerUid: 'otherOwner', connectionId: 'otherShop', updatedAt: serverTimestamp() }));
  // another phone's entry
  await assertFails(setDoc(doc(e3, `employeePhones/${phone4}`), { ownerUid: 'otherOwner', connectionId: 'otherShop', updatedAt: serverTimestamp() }));
  await assertSucceeds(acceptInvite3(e3));
  await assertSucceeds(entryOf(e3, phone3)); // own entry (backfill read)
  await assertFails(deleteDoc(doc(e3, `employeePhones/${phone3}`)));
});
test('R4 invite: up to 3 open invitations per phone from different owners; the 4th is refused', async () => {
  await seedOwners();
  await assertSucceeds(invite(as('owner', null), 'owner', 'shop', 'i1', 1));
  await assertSucceeds(invite(as('otherOwner', null), 'otherOwner', 'other', 'i2', 2));
  await assertSucceeds(invite(as('owner3', null), 'owner3', 'shop3', 'i3', 3));
  for (const slot of [1, 2, 3]) await assertFails(invite(as('owner4', null), 'owner4', 'shop4', 'i4', slot));
});
test('R4 invite: a declined or cancelled invitation frees its slot', async () => {
  await seedOwners();
  await assertSucceeds(invite(as('owner', null), 'owner', 'shop', 'i1', 1));
  await assertFails(invite(as('owner4', null), 'owner4', 'shop4', 'i4', 1));
  await assertSucceeds(updateDoc(doc(as('owner', null), 'connections/i1'), { status: 'cancelled', respondedAt: serverTimestamp() }));
  await assertSucceeds(invite(as('owner4', null), 'owner4', 'shop4', 'i4', 1));
});
test('R4 invite: no slot, a slot of another phone, or a 4th slot id is refused', async () => {
  await seedOwners();
  const db = as('owner', null);
  await assertFails(invite(db, 'owner', 'shop', 'i1', 0)); // old APK shape
  await assertFails(invite(db, 'owner', 'shop', 'i1', 4));
  await assertFails(invite(db, 'owner', 'shop', 'i1', 1, phone4, { mark: false }));
  const batch = writeBatch(db);
  batch.set(doc(db, 'connections/i1'), { ownerUid: 'owner', employeePhoneNumber: phone4, ownerBusinessId: 'shop',
    inviteSlot: 1, employeeUid: null, status: 'pending', requestedAt: serverTimestamp() });
  batch.set(doc(db, `_system/internal/inviteSlots/${phone3}_1`), { connectionId: 'i1', createdAt: serverTimestamp() });
  await assertFails(batch.commit());
  await assertFails(getDoc(doc(db, `_system/internal/inviteSlots/${phone4}_1`)));
});
test('R4 invite: an employee lists at most 3 open invitations', async () => {
  await seedOwners();
  await assertSucceeds(invite(as('owner', null), 'owner', 'shop', 'i1', 1));
  const e4 = as('employee4', phone4);
  await assertSucceeds(getDocs(query(collection(e4, 'connections'), where('employeePhoneNumber', '==', phone4),
    where('status', '==', 'pending'), orderBy('requestedAt', 'desc'), limit(3))));
});
test('R4 invite: one open invitation per owner and phone; again after cancel', async () => {
  await seedOwners();
  const db = as('owner', null);
  await assertSucceeds(invite(db, 'owner', 'shop', 'i1', 1));
  await assertFails(invite(db, 'owner', 'shop', 'i2', 2)); // same owner, same phone
  await assertSucceeds(updateDoc(doc(db, 'connections/i1'), { status: 'cancelled', respondedAt: serverTimestamp() }));
  await assertSucceeds(invite(db, 'owner', 'shop', 'i2', 2));
});
test('R4 invite: only a counted number can be invited (lookup limit also limits invitations)', async () => {
  await seedOwners();
  const db = as('owner', null);
  await assertFails(invite(db, 'owner', 'shop', 'i1', 1, phone4, { count: false }));
  assert.strictEqual(await countLookup(db, 'owner', phone3), true); // another number counted last
  await assertFails(invite(db, 'owner', 'shop', 'i1', 1, phone4, { count: false }));
});
test('R4 lookup: a stale entry may be deleted by a counting owner; a live one may not', async () => {
  await seedR4(); await seedOwners();
  await assertSucceeds(acceptInvite3(as('employee3', phone3)));
  const other = as('otherOwner', null);
  await assertFails(deleteDoc(doc(other, `employeePhones/${phone3}`))); // not counted
  assert.strictEqual(await countLookup(other, 'otherOwner', phone3), true);
  await assertFails(deleteDoc(doc(other, `employeePhones/${phone3}`))); // live
  await admin(db => updateDoc(doc(db, 'connections/invite3'), { status: 'removed' }));
  await assertSucceeds(deleteDoc(doc(other, `employeePhones/${phone3}`))); // stale
  const snap = await assertSucceeds(entryOf(other, phone3));
  assert.strictEqual(snap.exists(), false);
});

// ── R4 phone test 2026-11-06: refusal causes + owner numbers ──
test('R4 lookup: an owner reads only his own counter (limit vs other refusal)', async () => {
  await seedOwners();
  const db = as('owner', null);
  for (let i = 1; i <= 5; i++) assert.strictEqual(await countLookup(db, 'owner', `+25191000000${i}`), true);
  assert.strictEqual(await countLookup(db, 'owner', '+251910000006'), false);
  const snap = await assertSucceeds(getDoc(doc(db, '_system/internal/lookupCounters/owner')));
  assert.strictEqual(snap.data().count, 5);
  await assertFails(getDoc(doc(as('otherOwner', null), '_system/internal/lookupCounters/owner')));
  await assertFails(getDocs(query(collection(db, '_system/internal/lookupCounters'), limit(1))));
});
test('R4 lookup: a profile left at pending is refused; after pending -> owner the count works', async () => {
  await seedOwners();
  await admin(db => updateDoc(doc(db, 'users/owner'), { role: 'pending' }));
  const db = as('owner', null);
  assert.strictEqual(await countLookup(db, 'owner', '+251910000001'), false);
  const snap = await assertSucceeds(getDoc(doc(db, '_system/internal/lookupCounters/owner')));
  assert.strictEqual(snap.exists(), false); // not a full window: a different cause
  await assertSucceeds(updateDoc(doc(db, 'users/owner'), { role: 'owner', updatedAt: serverTimestamp() }));
  assert.strictEqual(await countLookup(db, 'owner', '+251910000001'), true);
});
test('R4 owner numbers: written only by that owner phone; read by another owner only after counting', async () => {
  await seedOwners();
  const ownerPhone = '+251933333333';
  const mine = as('owner3', ownerPhone);
  await assertFails(setDoc(doc(as('owner4', '+251944444444'), `ownerPhones/${ownerPhone}`), { updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(as('employee', phone), `ownerPhones/${phone}`), { updatedAt: serverTimestamp() }));
  // No uid (or any other field) is shared through the marker.
  await assertFails(setDoc(doc(mine, `ownerPhones/${ownerPhone}`), { ownerUid: 'owner3', updatedAt: serverTimestamp() }));
  await assertSucceeds(setDoc(doc(mine, `ownerPhones/${ownerPhone}`), { updatedAt: serverTimestamp() }));
  const other = as('owner', null);
  await assertFails(getDoc(doc(other, `ownerPhones/${ownerPhone}`))); // not counted
  assert.strictEqual(await countLookup(other, 'owner', ownerPhone), true);
  const snap = await assertSucceeds(getDoc(doc(other, `ownerPhones/${ownerPhone}`)));
  assert.strictEqual(snap.exists(), true);
  assert.deepStrictEqual(Object.keys(snap.data()), ['updatedAt']);
  await assertFails(getDocs(query(collection(other, 'ownerPhones'), limit(1))));
  await assertFails(deleteDoc(doc(mine, `ownerPhones/${ownerPhone}`)));
  await assertFails(getDoc(doc(as('employee', phone), `ownerPhones/${ownerPhone}`)));
});

// ── R4 phone test 2026-11-07: one number = one role; owner numbers are never invited ──
test('R4 owner numbers: the role page marks a new owner in the same batch; not before', async () => {
  const p = '+251966666666';
  await admin(d => setDoc(doc(d, 'users/newOwner'), { role: 'pending', phoneNumber: p, fullName: 'Abebe', createdAt: Timestamp.fromMillis(1) }));
  const db = as('newOwner', p);
  await assertFails(setDoc(doc(db, `ownerPhones/${p}`), { updatedAt: serverTimestamp() })); // still pending
  const batch = writeBatch(db);
  batch.update(doc(db, 'users/newOwner'), { role: 'owner', updatedAt: serverTimestamp() });
  batch.set(doc(db, `ownerPhones/${p}`), { updatedAt: serverTimestamp() });
  await assertSucceeds(batch.commit());
  // An employee profile cannot mark its number, alone or by switching role.
  await admin(d => setDoc(doc(d, 'users/emp9'), { role: 'employee', phoneNumber: '+251988888881', fullName: 'Kebede', createdAt: Timestamp.fromMillis(1) }));
  const emp = as('emp9', '+251988888881');
  await assertFails(setDoc(doc(emp, 'ownerPhones/+251988888881'), { updatedAt: serverTimestamp() }));
  const b2 = writeBatch(emp);
  b2.update(doc(emp, 'users/emp9'), { role: 'owner', updatedAt: serverTimestamp() });
  b2.set(doc(emp, 'ownerPhones/+251988888881'), { updatedAt: serverTimestamp() });
  await assertFails(b2.commit());
});
test('R4 invite: an owner number is refused by the server even when counted', async () => {
  await seedOwners();
  await admin(d => setDoc(doc(d, `ownerPhones/${phone4}`), { updatedAt: Timestamp.fromMillis(1) }));
  const db = as('owner', null);
  await assertFails(invite(db, 'owner', 'shop', 'i1', 1));
  await admin(d => deleteDoc(doc(d, `ownerPhones/${phone4}`)));
  await assertSucceeds(invite(db, 'owner', 'shop', 'i1', 1, phone4, { count: false }));
});
// ── R4 owner 2026-11-07: role final only after its step · employee limit at accept ──
async function seedLimit({ premium = false } = {}) {
  await admin(async db => {
    await setDoc(doc(db, 'businesses/shop5'), { businessId: 'shop5', ownerId: 'owner5', businessName: 'Shop5',
      // O133: a Premium shop carries the premiumExpiresAt field (null = no end).
      ...(premium === true ? { subscriptionTier: 'premium', premiumExpiresAt: null }
        : premium ? { subscriptionTier: 'premium', ...premium } : {}) });
    for (const [n, p] of [[1, '+251961000001'], [2, '+251961000002'], [3, '+251961000003']]) {
      await setDoc(doc(db, `users/emp${n}`), { role: 'pending', phoneNumber: p, fullName: 'E', createdAt: Timestamp.fromMillis(1) });
      await setDoc(doc(db, `connections/inv${n}`), { status: 'pending', ownerUid: 'owner5', employeeUid: null,
        employeePhoneNumber: p, ownerBusinessId: 'shop5', ownerPhoneNumber: '+251900000005' });
    }
  });
}
function acceptInto(n, slot, { activate = false } = {}) {
  const p = `+25196100000${n}`;
  const db = as(`emp${n}`, p);
  const batch = writeBatch(db);
  // §19: the app's accept also makes a setup shop active (same batch).
  if (activate) batch.update(doc(db, 'businesses/shop5'), { setupState: 'active' });
  batch.update(doc(db, `connections/inv${n}`), { employeeUid: `emp${n}`, employeeName: 'E', status: 'accepted',
    employeeSlot: slot, respondedAt: serverTimestamp() });
  batch.update(doc(db, `users/emp${n}`), { connectedOwnerUid: 'owner5', entitlementConnectionId: `inv${n}`,
    role: 'employee', updatedAt: serverTimestamp() });
  batch.set(doc(db, `employeePhones/${p}`), { ownerUid: 'owner5', connectionId: `inv${n}`, updatedAt: serverTimestamp() });
  batch.set(doc(db, `businesses/shop5/employeeSlots/${slot}`), { connectionId: `inv${n}`, createdAt: serverTimestamp() });
  return batch.commit();
}
test('limit: a free shop accepts one employee; a second accept is refused on every slot', async () => {
  await seedLimit();
  await assertSucceeds(acceptInto(1, 1));
  await assertFails(acceptInto(2, 1)); // slot held by a live employee
  await assertFails(acceptInto(2, 2)); // beyond the free limit
});
test('limit: a premium shop accepts two; the third is refused', async () => {
  await seedLimit({ premium: true });
  await assertSucceeds(acceptInto(1, 1));
  await assertSucceeds(acceptInto(2, 2));
  await assertFails(acceptInto(3, 1));
  await assertFails(acceptInto(3, 2));
  await assertFails(acceptInto(3, 3));
});
// O133 (owner 2026-11-21): maxEmployeesOf = the app's plan. Tier premium but
// NO premiumExpiresAt field, a malformed or an expired date = free (1 employee).
for (const [name, plan] of [
  ['no premiumExpiresAt field', {}],
  ['a malformed end date', { premiumExpiresAt: 'next year' }],
  ['an expired end date', { premiumExpiresAt: Timestamp.fromMillis(Date.now() - 1000) }],
]) test(`O133 limit: tier premium with ${name} accepts only one employee`, async () => {
  await seedLimit({ premium: plan });
  await assertSucceeds(acceptInto(1, 1));
  await assertFails(acceptInto(2, 2)); // beyond the free limit
});
test('O133 limit: tier premium with a future end date accepts two', async () => {
  await seedLimit({ premium: { premiumExpiresAt: Timestamp.fromMillis(Date.now() + 86400000) } });
  await assertSucceeds(acceptInto(1, 1));
  await assertSucceeds(acceptInto(2, 2));
});
test('O133 limit: the owner cannot give a legacy employee slot 2 when the end date is missing', async () => {
  await seedLimit({ premium: {} });
  await admin(d => updateDoc(doc(d, 'connections/inv1'), { status: 'accepted', employeeUid: 'emp1' })); // legacy, no slot
  const claim = slot => setDoc(doc(as('owner5', null), `businesses/shop5/employeeSlots/${slot}`),
    { connectionId: 'inv1', createdAt: serverTimestamp() });
  await assertFails(claim(2));
  await admin(d => updateDoc(doc(d, 'businesses/shop5'), { premiumExpiresAt: null }));
  await assertSucceeds(claim(2));
});
test('limit: two employees accepting at the same time cannot both pass', async () => {
  await seedLimit();
  const results = await Promise.allSettled([acceptInto(1, 1), acceptInto(2, 1)]);
  assert.strictEqual(results.filter(r => r.status === 'fulfilled').length, 1);
});
test('limit: an accept without a slot is refused; a removed employee frees the slot', async () => {
  await seedLimit();
  const p = '+251961000001';
  const db = as('emp1', p);
  const batch = writeBatch(db);
  batch.update(doc(db, 'connections/inv1'), { employeeUid: 'emp1', employeeName: 'E', status: 'accepted', respondedAt: serverTimestamp() });
  batch.update(doc(db, 'users/emp1'), { connectedOwnerUid: 'owner5', entitlementConnectionId: 'inv1', role: 'employee', updatedAt: serverTimestamp() });
  batch.set(doc(db, `employeePhones/${p}`), { ownerUid: 'owner5', connectionId: 'inv1', updatedAt: serverTimestamp() });
  await assertFails(batch.commit());
  await assertSucceeds(acceptInto(1, 1));
  await admin(d => updateDoc(doc(d, 'connections/inv1'), { status: 'removed' }));
  await assertSucceeds(acceptInto(2, 1));
});
test('role: an owner without a shop may go back to role choice (mark removed in the same batch)', async () => {
  const p = '+251962000001';
  await admin(async d => {
    await setDoc(doc(d, 'users/o9'), { role: 'owner', phoneNumber: p, fullName: 'O', createdAt: Timestamp.fromMillis(1) });
    await setDoc(doc(d, `ownerPhones/${p}`), { updatedAt: Timestamp.fromMillis(1) });
  });
  const db = as('o9', p);
  await assertFails(deleteDoc(doc(db, `ownerPhones/${p}`))); // still an owner
  await assertFails(updateDoc(doc(db, 'users/o9'), { role: 'pending', updatedAt: serverTimestamp() })); // mark left behind
  const back = writeBatch(db);
  back.update(doc(db, 'users/o9'), { role: 'pending', updatedAt: serverTimestamp() });
  back.delete(doc(db, `ownerPhones/${p}`));
  await assertSucceeds(back.commit());
});
test('role: an owner whose shop exists can never go back', async () => {
  const p = '+251962000002';
  await admin(async d => {
    await setDoc(doc(d, 'users/o8'), { role: 'owner', phoneNumber: p, fullName: 'O', createdAt: Timestamp.fromMillis(1) });
    await setDoc(doc(d, `ownerPhones/${p}`), { updatedAt: Timestamp.fromMillis(1) });
    await setDoc(doc(d, '_system/internal/owners/o8'), { businessId: 'shop8' });
  });
  const db = as('o8', p);
  const back = writeBatch(db);
  back.update(doc(db, 'users/o8'), { role: 'pending', updatedAt: serverTimestamp() });
  back.delete(doc(db, `ownerPhones/${p}`));
  await assertFails(back.commit());
});
test('role: an accepted employee cannot become owner, an owner cannot accept (one role, also when delayed)', async () => {
  await seedLimit();
  await assertSucceeds(acceptInto(1, 1));
  const p = '+251961000001';
  const emp = as('emp1', p);
  const lock = writeBatch(emp);
  lock.update(doc(emp, 'users/emp1'), { role: 'owner', updatedAt: serverTimestamp() });
  lock.set(doc(emp, `ownerPhones/${p}`), { updatedAt: serverTimestamp() });
  await assertFails(lock.commit());
  // The other order: the owner step landed first, the delayed accept fails.
  const p2 = '+251961000002';
  const o = as('emp2', p2);
  const ownerLock = writeBatch(o);
  ownerLock.update(doc(o, 'users/emp2'), { role: 'owner', updatedAt: serverTimestamp() });
  ownerLock.set(doc(o, `ownerPhones/${p2}`), { updatedAt: serverTimestamp() });
  await assertSucceeds(ownerLock.commit());
  await admin(d => updateDoc(doc(d, 'connections/inv1'), { status: 'removed' }));
  await assertFails(acceptInto(2, 1));
});
test('R4: a removed employee leaves with no role (pending) and can choose again', async () => {
  await seedO106({ shopBStatus: 'removed' });
  const db = as('employee3', phone3);
  await assertSucceeds(leave(db));
  const me = await assertSucceeds(getDoc(doc(db, 'users/employee3')));
  assert.strictEqual(me.data().role, 'pending');
});
test('R4: the shop owner writes the phone entry of his own accepted employee only', async () => {
  await seedLimit();
  await assertSucceeds(acceptInto(1, 1));
  await admin(d => deleteDoc(doc(d, 'employeePhones/+251961000001'))); // legacy: no entry
  await admin(d => setDoc(doc(d, 'users/owner5'), { role: 'owner', phoneNumber: '+251900000005', createdAt: Timestamp.fromMillis(1) }));
  const owner = as('owner5', null);
  await assertFails(setDoc(doc(owner, 'employeePhones/+251961000002'), { ownerUid: 'owner5', connectionId: 'inv2', updatedAt: serverTimestamp() })); // pending
  await assertFails(setDoc(doc(as('otherOwner', null), 'employeePhones/+251961000001'), { ownerUid: 'otherOwner', connectionId: 'inv1', updatedAt: serverTimestamp() }));
  await assertSucceeds(setDoc(doc(owner, 'employeePhones/+251961000001'), { ownerUid: 'owner5', connectionId: 'inv1', updatedAt: serverTimestamp() }));
});
// ── Review 2026-11-07: shop + pointer atomic · legacy employees hold a slot ──
function newShop(db, uid, shopId, { pointer = true, pointTo = shopId, setupState = 'setup' } = {}) {
  const batch = writeBatch(db);
  batch.set(doc(db, `businesses/${shopId}`), { businessId: shopId, ownerId: uid, businessName: 'New', isPremium: false,
    ...(setupState === null ? {} : { setupState }),
    todayEventCount: 0, createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
  if (pointer) batch.set(doc(db, `_system/internal/owners/${uid}`), { businessId: pointTo, createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
  return batch.commit();
}
test('shop: created only by a final owner, together with its owner pointer', async () => {
  const p = '+251963000001';
  await admin(d => setDoc(doc(d, 'users/o7'), { role: 'pending', phoneNumber: p, fullName: 'O', createdAt: Timestamp.fromMillis(1) }));
  const db = as('o7', p);
  await assertFails(newShop(db, 'o7', 'shop7')); // role not final (released / delayed write)
  await admin(d => updateDoc(doc(d, 'users/o7'), { role: 'owner' }));
  await assertFails(newShop(db, 'o7', 'shop7', { pointer: false })); // shop without pointer
  await assertFails(newShop(db, 'o7', 'shop7', { pointTo: 'elsewhere' }));
  await assertSucceeds(newShop(db, 'o7', 'shop7'));
  await assertFails(newShop(db, 'o7', 'shop7b')); // second shop: the pointer names a live shop
});
test('shop: an employee can never create a shop', async () => {
  await seedLimit();
  await assertSucceeds(acceptInto(1, 1));
  await assertFails(newShop(as('emp1', '+251961000001'), 'emp1', 'shopE'));
});
test('limit: a legacy employee (no slot) is given one by his owner; then the free shop is full', async () => {
  await seedLimit();
  await admin(d => updateDoc(doc(d, 'connections/inv1'), { status: 'accepted', employeeUid: 'emp1' })); // legacy accept
  const owner = as('owner5', null);
  const claim = (db, slot, connectionId = 'inv1', business = 'shop5') => setDoc(doc(db, `businesses/${business}/employeeSlots/${slot}`),
    { connectionId, createdAt: serverTimestamp() });
  await assertFails(claim(owner, 1, 'inv2')); // pending invitation
  await assertFails(claim(as('otherOwner', null), 1)); // not his employee
  await assertFails(claim(owner, 2)); // beyond the free plan
  await assertFails(claim(owner, 'x'));
  await assertSucceeds(claim(owner, 1));
  // §19 fix: his own repeat (lost answer / reinstall) is a no-op, not refused
  await assertSucceeds(claim(owner, 1));
  await assertFails(claim(owner, 2)); // still beyond the free plan
  await assertFails(acceptInto(2, 1)); // the shop is full now
  await assertFails(acceptInto(2, 2));
  await admin(d => updateDoc(doc(d, 'connections/inv1'), { status: 'removed' }));
  await assertSucceeds(acceptInto(2, 1)); // removing him frees the slot
});

// ── §19 owner 2026-11-07: shop setup vs approved shop · Back · accept race ──
const ownerPhone5 = '+251900000005';
async function seedSetup({ state = 'setup' } = {}) {
  await seedLimit();
  await admin(async d => {
    await updateDoc(doc(d, 'businesses/shop5'), { setupState: state });
    await setDoc(doc(d, 'users/owner5'), { role: 'owner', phoneNumber: ownerPhone5, fullName: 'O', createdAt: Timestamp.fromMillis(1) });
    await setDoc(doc(d, '_system/internal/owners/owner5'), { businessId: 'shop5' });
    await setDoc(doc(d, `ownerPhones/${ownerPhone5}`), { updatedAt: Timestamp.fromMillis(1) });
    await setDoc(doc(d, '_system/internal/inviteOwners/+251961000001_owner5'), { connectionId: 'inv1', createdAt: Timestamp.fromMillis(1) });
  });
}
function leaveSetup(db = as('owner5', ownerPhone5), { role = true, shop = true, mark = true } = {}) {
  const b = writeBatch(db);
  if (shop) b.update(doc(db, 'businesses/shop5'), { setupState: 'abandoned', updatedAt: serverTimestamp() });
  if (role) b.update(doc(db, 'users/owner5'), { role: 'pending', updatedAt: serverTimestamp() });
  if (mark) b.delete(doc(db, `ownerPhones/${ownerPhone5}`));
  return b.commit();
}
const shopState = async () => {
  let snap;
  await admin(async d => { snap = await getDoc(doc(d, 'businesses/shop5')); });
  return snap.data().setupState;
};
test('§19 shop: an APK older than §19 (no setupState) cannot create a shop', async () => {
  const p = '+251963000009';
  await admin(d => setDoc(doc(d, 'users/o19'), { role: 'owner', phoneNumber: p, fullName: 'O', createdAt: Timestamp.fromMillis(1) }));
  await assertFails(newShop(as('o19', p), 'o19', 'shop19', { setupState: null }));
  await assertFails(newShop(as('o19', p), 'o19', 'shop19', { setupState: 'abandoned' }));
  await assertSucceeds(newShop(as('o19', p), 'o19', 'shop19', { setupState: 'active' }));
});
test('§19 accept: a setup shop becomes active in the accept batch; without it (old APK) the accept is refused', async () => {
  await seedSetup();
  await assertFails(acceptInto(1, 1)); // shop would stay in setup
  await assertSucceeds(acceptInto(1, 1, { activate: true }));
  assert.strictEqual(await shopState(), 'active');
});
test('§19 accept: an active / pre-§19 shop accepts with or without the activation write', async () => {
  await seedLimit({ premium: true });
  await assertSucceeds(acceptInto(1, 1)); // old employee APK, shop without the field
  await assertSucceeds(acceptInto(2, 2, { activate: true }));
});
test('§19 back: the owner leaves an unfinished setup only together with the role release', async () => {
  await seedSetup();
  await assertFails(leaveSetup(undefined, { role: false, mark: false })); // shop alone
  await assertFails(leaveSetup(undefined, { shop: false })); // role alone: the shop exists
  await assertFails(leaveSetup(undefined, { mark: false })); // owner mark left behind
  await assertSucceeds(leaveSetup());
  assert.strictEqual(await shopState(), 'abandoned');
});
test('§19 back after accept: refused (the shop is approved); accept after back: refused', async () => {
  await seedSetup();
  await assertSucceeds(acceptInto(1, 1, { activate: true }));
  await assertFails(leaveSetup());
  await env.clearFirestore();
  await seedSetup();
  await assertSucceeds(leaveSetup());
  await assertFails(acceptInto(1, 1, { activate: true }));
  await assertFails(acceptInto(1, 1));
});
test('§19 race: accept and back at the same moment — exactly one wins', async () => {
  await seedSetup();
  const results = await Promise.allSettled([acceptInto(1, 1, { activate: true }), leaveSetup()]);
  assert.strictEqual(results.filter(r => r.status === 'fulfilled').length, 1);
});
function inviteFromShop5(phone, id) {
  const owner = as('owner5', ownerPhone5);
  const b = writeBatch(owner);
  b.set(doc(owner, `connections/${id}`), { ownerUid: 'owner5', employeePhoneNumber: phone, ownerBusinessId: 'shop5',
    inviteSlot: 1, status: 'pending', requestedAt: serverTimestamp() });
  b.set(doc(owner, `_system/internal/inviteSlots/${phone}_1`), { connectionId: id, createdAt: serverTimestamp() });
  b.set(doc(owner, `_system/internal/inviteOwners/${phone}_owner5`), { connectionId: id, createdAt: serverTimestamp() });
  return b.commit();
}
const countFor = phone => admin(d => setDoc(doc(d, '_system/internal/lookupCounters/owner5'), { phone, windowStart: Timestamp.now(), count: 1 }));
test('§19 left shop: no new invitation; the invited phone may read it (message), not a setup one', async () => {
  await seedSetup();
  await countFor('+251961000004');
  await assertSucceeds(inviteFromShop5('+251961000004', 'inv4')); // control: setup shop invites
  const emp = as('emp1', '+251961000001');
  await assertFails(getDoc(doc(emp, 'businesses/shop5'))); // setup: not readable
  await admin(d => updateDoc(doc(d, 'connections/inv4'), { status: 'cancelled' }));
  await assertSucceeds(leaveSetup());
  await assertSucceeds(getDoc(doc(emp, 'businesses/shop5'))); // left + his pending invitation
  await assertFails(getDoc(doc(as('emp9', '+251961000009'), 'businesses/shop5'))); // not invited
  await admin(d => updateDoc(doc(d, 'users/owner5'), { role: 'owner' })); // only the shop state differs
  await countFor('+251961000006');
  await assertFails(inviteFromShop5('+251961000006', 'inv6'));
});
test('§19 owner steps: setup -> active and abandoned -> setup (as owner) only; never back from active', async () => {
  await seedSetup();
  const owner = as('owner5', ownerPhone5);
  await assertFails(updateDoc(doc(owner, 'businesses/shop5'), { setupState: 'abandoned', businessName: 'X' }));
  await assertSucceeds(updateDoc(doc(owner, 'businesses/shop5'), { setupState: 'active', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(owner, 'businesses/shop5'), { setupState: 'setup', updatedAt: serverTimestamp() }));
  await assertFails(leaveSetup());
  await env.clearFirestore();
  await seedSetup({ state: 'abandoned' });
  await admin(d => updateDoc(doc(d, 'users/owner5'), { role: 'pending' }));
  await assertFails(updateDoc(doc(owner, 'businesses/shop5'), { setupState: 'setup', businessName: 'Again', updatedAt: serverTimestamp() }));
  await admin(d => updateDoc(doc(d, 'users/owner5'), { role: 'owner' }));
  await assertSucceeds(updateDoc(doc(owner, 'businesses/shop5'), { setupState: 'setup', businessName: 'Again', updatedAt: serverTimestamp() }));
});
test('§19 an employee cannot change another shop\'s state, nor leave a shop in setup', async () => {
  await seedSetup();
  await assertSucceeds(acceptInto(1, 1, { activate: true }));
  const emp = as('emp1', '+251961000001');
  await assertFails(updateDoc(doc(emp, 'businesses/shop5'), { setupState: 'abandoned' }));
  await assertFails(updateDoc(doc(emp, 'businesses/other'), { setupState: 'active' }));
});
test('§19 (ሀ): no payment request into a shop that is not active', async () => {
  await admin(d => updateDoc(doc(d, 'businesses/shop'), { setupState: 'setup' }));
  await assertFails(create(as(), { slot: 1 }).commit);
  await admin(d => updateDoc(doc(d, 'businesses/shop'), { setupState: 'active' }));
  await assertSucceeds(create(as(), { slot: 1 }).commit);
});
test('§19 review: the owner cannot drop setupState (it must be written as a step)', async () => {
  await seedSetup();
  const owner = as('owner5', ownerPhone5);
  await assertFails(updateDoc(doc(owner, 'businesses/shop5'), { setupState: deleteField(), updatedAt: serverTimestamp() }));
});
test('§19 review: a pending invitee cannot activate a setup shop on his own', async () => {
  await seedSetup();
  await assertFails(updateDoc(doc(as('emp1', '+251961000001'), 'businesses/shop5'), { setupState: 'active' }));
});
test('§19 review: the owner cannot rewrite a slot held by another live employee', async () => {
  await seedLimit({ premium: true });
  await assertSucceeds(acceptInto(2, 1));
  await admin(d => updateDoc(doc(d, 'connections/inv1'), { status: 'accepted', employeeUid: 'emp1' })); // legacy, no slot
  await assertFails(setDoc(doc(as('owner5', null), 'businesses/shop5/employeeSlots/1'),
    { connectionId: 'inv1', createdAt: serverTimestamp() }));
});
// Worst case for the access-call limit (20 per batch, 10 per write): the
// employee was removed from another shop (stale pointer + stale phone entry)
// and takes a slot freed by a removed employee, in a setup shop.
test('§19 review: worst-case accept batch stays inside the rules access limits', async () => {
  await seedSetup();
  const p = '+251961000001';
  await admin(async d => {
    await setDoc(doc(d, 'connections/old1'), { status: 'removed', ownerUid: 'otherOwner', employeeUid: 'emp1',
      employeePhoneNumber: p, ownerBusinessId: 'other' });
    await updateDoc(doc(d, 'users/emp1'), { role: 'employee', connectedOwnerUid: 'otherOwner', entitlementConnectionId: 'old1' });
    await setDoc(doc(d, `employeePhones/${p}`), { ownerUid: 'otherOwner', connectionId: 'old1', updatedAt: Timestamp.fromMillis(1) });
    await setDoc(doc(d, 'connections/gone'), { status: 'removed', ownerUid: 'owner5', employeeUid: 'empX',
      employeePhoneNumber: '+251961000099', ownerBusinessId: 'shop5', employeeSlot: 1 });
    await setDoc(doc(d, 'businesses/shop5/employeeSlots/1'), { connectionId: 'gone', createdAt: Timestamp.fromMillis(1) });
  });
  await assertSucceeds(acceptInto(1, 1, { activate: true }));
  assert.strictEqual(await shopState(), 'active');
});

// ── Task 9.5 stage 1: _system/internal grouping + unused appVersions/appContent removed ──
test('Task 9.5 stage 1: _system/internal/userSecurity enforces owner-only PIN verifier rules', async () => {
  const emp = as('employee', phone);
  const other = as('owner', null);
  const ref = doc(emp, '_system/internal/userSecurity/employee');
  const verifier = {
    verifier: 'v1', salt: 's1', algorithm: 'PBKDF2-HMAC-SHA256', iterations: 10000,
    failedAttempts: 0, lockoutUntil: null, createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  };
  await assertFails(setDoc(doc(other, '_system/internal/userSecurity/employee'), verifier));
  await assertSucceeds(setDoc(ref, verifier));
  await assertSucceeds(getDoc(ref));
  await assertFails(getDoc(doc(other, '_system/internal/userSecurity/employee')));
  await assertSucceeds(updateDoc(ref, { failedAttempts: 1, lockoutUntil: null, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref, { verifier: 'v2', salt: 's2', failedAttempts: 0, lockoutUntil: null, updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(ref));
});

test('Task 9.5 stage 1: _system/internal doc and removed top-level paths are denied', async () => {
  await admin(async d => {
    await setDoc(doc(d, '_system/internal'), { note: 'internal' });
    await setDoc(doc(d, 'appVersions/v1'), { min: '1.0.0' });
    await setDoc(doc(d, 'appContent/faq'), { title: 'FAQ' });
    await setDoc(doc(d, 'owners/owner'), { businessId: 'shop' });
    await setDoc(doc(d, 'user_security/employee'), { verifier: 'old' });
    await setDoc(doc(d, 'lookupCounters/owner'), { count: 1, phone: phone4, windowStart: Timestamp.now() });
  });
  const owner = as('owner', null);
  const emp = as('employee', phone);
  const anon = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(owner, '_system/internal')));
  await assertFails(setDoc(doc(owner, '_system/internal'), { note: 'x' }));
  await assertFails(getDoc(doc(anon, 'appVersions/v1')));
  await assertFails(getDoc(doc(anon, 'appContent/faq')));
  await assertFails(getDoc(doc(owner, 'owners/owner')));
  await assertFails(getDoc(doc(emp, 'user_security/employee')));
  await assertFails(getDoc(doc(owner, 'lookupCounters/owner')));
  await assertFails(setDoc(doc(owner, `inviteSlots/${phone4}_1`), { connectionId: 'i1', createdAt: serverTimestamp() }));
  await assertFails(setDoc(doc(owner, `inviteOwners/${phone4}_owner`), { connectionId: 'i1', createdAt: serverTimestamp() }));
});

// ── Task 9.5 stage 2: PB-XXXX-XXXX (user) and PBS-XXXX-XXXX (shop) short IDs ──
test('Task 9.5 stage 2: user paybirrId reservation, uniqueness collision, backfill, and immutability', async () => {
  const u = as('u_pb', '+251988888881');
  const ref = doc(u, 'users/u_pb');
  const base = { fullName: 'Abebe', phoneNumber: '+251988888881', role: 'pending', createdAt: serverTimestamp() };
  await assertFails(setDoc(ref, { ...base, paybirrId: 'PBS-1234-5678' })); // shop prefix rejected
  await assertFails(setDoc(ref, { ...base, paybirrId: 'PB-1001' }));       // bad format
  await assertFails(setDoc(ref, { ...base, paybirrId: 'PB-4829-1735' }));  // unreserved rejected
  await assertFails(setDoc(ref, { ...base, businessId: 'shop' }));          // blocked on create
  await assertFails(setDoc(ref, { ...base, primaryBusinessId: 'shop' }));   // blocked on create
  await assertFails(setDoc(ref, { ...base, connectedBusinessId: 'shop' })); // blocked on create
  await assertFails(setDoc(ref, { ...base, shopPaybirrId: 'PBS-1234-5678' })); // blocked on create
  await assertSucceeds(setDoc(ref, base)); // legacy create without paybirrId still works
  await assertFails(updateDoc(ref, { paybirrId: 'PB-1234-567A' }));
  await assertFails(updateDoc(ref, { paybirrId: 'PB-4829-1735', updatedAt: serverTimestamp() })); // unreserved backfill rejected
  // One-time atomic backfill + reservation succeeds
  const backfill = writeBatch(u);
  backfill.update(ref, { paybirrId: 'PB-4829-1735', updatedAt: serverTimestamp() });
  backfill.set(doc(u, '_system/internal/paybirrIds/PB-4829-1735'), {
    kind: 'user', targetId: 'u_pb', createdAt: serverTimestamp(),
  });
  await assertSucceeds(backfill.commit());
  await assertFails(updateDoc(ref, { paybirrId: 'PB-0000-1111' })); // immutable
  await assertFails(updateDoc(ref, { paybirrId: deleteField() }));  // cannot remove
  await assertFails(getDoc(doc(u, '_system/internal/paybirrIds/PB-4829-1735'))); // no reads
  await assertFails(deleteDoc(doc(u, '_system/internal/paybirrIds/PB-4829-1735'))); // no deletes

  // Collision: a second user picking the same candidate PB-4829-1735 is denied
  const u2 = as('u_pb2', '+251988888889');
  const collide = writeBatch(u2);
  collide.set(doc(u2, 'users/u_pb2'), {
    fullName: 'Kebede', phoneNumber: '+251988888889', role: 'pending',
    paybirrId: 'PB-4829-1735', createdAt: serverTimestamp(),
  });
  collide.set(doc(u2, '_system/internal/paybirrIds/PB-4829-1735'), {
    kind: 'user', targetId: 'u_pb2', createdAt: serverTimestamp(),
  });
  await assertFails(collide.commit());
  // Picking a fresh candidate succeeds
  const fresh = writeBatch(u2);
  fresh.set(doc(u2, 'users/u_pb2'), {
    fullName: 'Kebede', phoneNumber: '+251988888889', role: 'pending',
    paybirrId: 'PB-7777-8888', createdAt: serverTimestamp(),
  });
  fresh.set(doc(u2, '_system/internal/paybirrIds/PB-7777-8888'), {
    kind: 'user', targetId: 'u_pb2', createdAt: serverTimestamp(),
  });
  await assertSucceeds(fresh.commit());
});

test('Task 9.5 stage 2: shop paybirrId reservation/uniqueness, authoritative mirrored IDs, abandoned read, and old-APK leave', async () => {
  const ownerPhone = '+251988888882';
  const empPhone = '+251988888883';
  await admin(async d => {
    await setDoc(doc(d, 'users/owner_pb'), {
      role: 'owner', phoneNumber: ownerPhone, fullName: 'Owner PB',
      paybirrId: 'PB-1111-2222', createdAt: Timestamp.fromMillis(1),
    });
    await setDoc(doc(d, 'users/emp_pb'), {
      role: 'employee', phoneNumber: empPhone, fullName: 'Emp PB',
      paybirrId: 'PB-3333-4444', createdAt: Timestamp.fromMillis(1),
    });
  });
  const ownerDb = as('owner_pb', ownerPhone);
  const badShop = writeBatch(ownerDb);
  badShop.set(doc(ownerDb, 'businesses/shop_pb'), {
    businessId: 'shop_pb', ownerId: 'owner_pb', businessName: 'PB Shop', isPremium: false,
    setupState: 'active', paybirrId: 'PB-9999-8888', todayEventCount: 0, createdAt: serverTimestamp(),
  });
  badShop.set(doc(ownerDb, '_system/internal/owners/owner_pb'), { businessId: 'shop_pb', createdAt: serverTimestamp() });
  await assertFails(badShop.commit()); // wrong prefix on shop create

  // Unreserved valid PBS-... on shop create is denied
  const unreservedShop = writeBatch(ownerDb);
  unreservedShop.set(doc(ownerDb, 'businesses/shop_pb'), {
    businessId: 'shop_pb', ownerId: 'owner_pb', businessName: 'PB Shop', isPremium: false,
    setupState: 'active', paybirrId: 'PBS-5555-6666', todayEventCount: 0, createdAt: serverTimestamp(),
  });
  unreservedShop.set(doc(ownerDb, '_system/internal/owners/owner_pb'), { businessId: 'shop_pb', createdAt: serverTimestamp() });
  await assertFails(unreservedShop.commit());

  const okShop = writeBatch(ownerDb);
  okShop.set(doc(ownerDb, 'businesses/shop_pb'), {
    businessId: 'shop_pb', ownerId: 'owner_pb', ownerName: 'Owner PB', ownerPaybirrId: 'PB-1111-2222',
    businessName: 'PB Shop', isPremium: false,
    setupState: 'active', paybirrId: 'PBS-5555-6666', todayEventCount: 0, createdAt: serverTimestamp(),
  });
  okShop.set(doc(ownerDb, '_system/internal/owners/owner_pb'), { businessId: 'shop_pb', createdAt: serverTimestamp() });
  okShop.set(doc(ownerDb, '_system/internal/paybirrIds/PBS-5555-6666'), {
    kind: 'shop', targetId: 'shop_pb', createdAt: serverTimestamp(),
  });
  await assertSucceeds(okShop.commit());

  // Shop collision: a second owner's shop picking the same PBS-5555-6666 is denied
  await admin(d => setDoc(doc(d, 'users/owner_pb2'), {
    role: 'owner', phoneNumber: '+251988888885', fullName: 'Owner PB2', createdAt: Timestamp.fromMillis(1),
  }));
  const owner2Db = as('owner_pb2', '+251988888885');
  const shopCollide = writeBatch(owner2Db);
  shopCollide.set(doc(owner2Db, 'businesses/shop_pb2'), {
    businessId: 'shop_pb2', ownerId: 'owner_pb2', businessName: 'PB Shop 2', isPremium: false,
    setupState: 'active', paybirrId: 'PBS-5555-6666', todayEventCount: 0, createdAt: serverTimestamp(),
  });
  shopCollide.set(doc(owner2Db, '_system/internal/owners/owner_pb2'), { businessId: 'shop_pb2', createdAt: serverTimestamp() });
  shopCollide.set(doc(owner2Db, '_system/internal/paybirrIds/PBS-5555-6666'), {
    kind: 'shop', targetId: 'shop_pb2', createdAt: serverTimestamp(),
  });
  await assertFails(shopCollide.commit());

  // Owner mirroring wrong businessId or shopPaybirrId on users/{uid} is denied; matching unified businessId succeeds
  await assertFails(updateDoc(doc(ownerDb, 'users/owner_pb'), {
    businessId: 'other', updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(doc(ownerDb, 'users/owner_pb'), {
    businessId: 'shop_pb', shopPaybirrId: 'PBS-0000-0000', updatedAt: serverTimestamp(),
  }));
  await assertSucceeds(updateDoc(doc(ownerDb, 'users/owner_pb'), {
    businessId: 'shop_pb', shopPaybirrId: 'PBS-5555-6666', updatedAt: serverTimestamp(),
  }));

  // Invite with forged ownerPaybirrId or shopPaybirrId is denied
  assert.strictEqual(await countLookup(ownerDb, 'owner_pb', empPhone), true);
  const badInv = writeBatch(ownerDb);
  badInv.set(doc(ownerDb, 'connections/inv_pb'), {
    ownerUid: 'owner_pb', ownerName: 'Owner PB', ownerBusinessName: 'PB Shop',
    ownerPhoneNumber: ownerPhone, employeePhoneNumber: empPhone, ownerBusinessId: 'shop_pb',
    ownerPaybirrId: 'PB-9999-9999', shopPaybirrId: 'PBS-5555-6666',
    inviteSlot: 1, employeeUid: null, employeeName: null, status: 'pending',
    requestedAt: serverTimestamp(), respondedAt: null, note: null,
  });
  badInv.set(doc(ownerDb, `_system/internal/inviteSlots/${empPhone}_1`), { connectionId: 'inv_pb', createdAt: serverTimestamp() });
  badInv.set(doc(ownerDb, `_system/internal/inviteOwners/${empPhone}_owner_pb`), { connectionId: 'inv_pb', createdAt: serverTimestamp() });
  await assertFails(badInv.commit());

  const badInvShop = writeBatch(ownerDb);
  badInvShop.set(doc(ownerDb, 'connections/inv_pb'), {
    ownerUid: 'owner_pb', ownerName: 'Owner PB', ownerBusinessName: 'PB Shop',
    ownerPhoneNumber: ownerPhone, employeePhoneNumber: empPhone, ownerBusinessId: 'shop_pb',
    ownerPaybirrId: 'PB-1111-2222', shopPaybirrId: 'PBS-9999-9999',
    inviteSlot: 1, employeeUid: null, employeeName: null, status: 'pending',
    requestedAt: serverTimestamp(), respondedAt: null, note: null,
  });
  badInvShop.set(doc(ownerDb, `_system/internal/inviteSlots/${empPhone}_1`), { connectionId: 'inv_pb', createdAt: serverTimestamp() });
  badInvShop.set(doc(ownerDb, `_system/internal/inviteOwners/${empPhone}_owner_pb`), { connectionId: 'inv_pb', createdAt: serverTimestamp() });
  await assertFails(badInvShop.commit());

  // Invite with matching ownerPaybirrId + shopPaybirrId succeeds
  const inv = writeBatch(ownerDb);
  inv.set(doc(ownerDb, 'connections/inv_pb'), {
    ownerUid: 'owner_pb', ownerName: 'Owner PB', ownerBusinessName: 'PB Shop',
    ownerPhoneNumber: ownerPhone, employeePhoneNumber: empPhone, ownerBusinessId: 'shop_pb',
    ownerPaybirrId: 'PB-1111-2222', shopPaybirrId: 'PBS-5555-6666',
    inviteSlot: 1, employeeUid: null, employeeName: null, status: 'pending',
    requestedAt: serverTimestamp(), respondedAt: null, note: null,
  });
  inv.set(doc(ownerDb, `_system/internal/inviteSlots/${empPhone}_1`), { connectionId: 'inv_pb', createdAt: serverTimestamp() });
  inv.set(doc(ownerDb, `_system/internal/inviteOwners/${empPhone}_owner_pb`), { connectionId: 'inv_pb', createdAt: serverTimestamp() });
  await assertSucceeds(inv.commit());

  // Employee accepts: forged employeePaybirrId, forged shopPaybirrId, or forged connectedBusinessId denied
  const empDb = as('emp_pb', empPhone);
  await assertFails(updateDoc(doc(empDb, 'connections/inv_pb'), {
    employeeUid: 'emp_pb', status: 'rejected', employeePaybirrId: 'PB-3333-4444', respondedAt: serverTimestamp(),
  }));
  const badEmpId = writeBatch(empDb);
  badEmpId.update(doc(empDb, 'connections/inv_pb'), {
    employeeUid: 'emp_pb', employeeName: 'Emp PB', employeePaybirrId: 'PB-9999-9999',
    status: 'accepted', employeeSlot: 1, respondedAt: serverTimestamp(),
  });
  badEmpId.set(doc(empDb, 'businesses/shop_pb/employeeSlots/1'), { connectionId: 'inv_pb', createdAt: serverTimestamp() });
  badEmpId.update(doc(empDb, 'users/emp_pb'), {
    connectedOwnerUid: 'owner_pb', entitlementConnectionId: 'inv_pb',
    connectedBusinessId: 'shop_pb', shopPaybirrId: 'PBS-5555-6666', businessName: 'PB Shop',
    role: 'employee', updatedAt: serverTimestamp(),
  });
  badEmpId.set(doc(empDb, `employeePhones/${empPhone}`), { ownerUid: 'owner_pb', connectionId: 'inv_pb', updatedAt: serverTimestamp() });
  await assertFails(badEmpId.commit());

  const badShopMirror = writeBatch(empDb);
  badShopMirror.update(doc(empDb, 'connections/inv_pb'), {
    employeeUid: 'emp_pb', employeeName: 'Emp PB', employeePaybirrId: 'PB-3333-4444',
    status: 'accepted', employeeSlot: 1, respondedAt: serverTimestamp(),
  });
  badShopMirror.set(doc(empDb, 'businesses/shop_pb/employeeSlots/1'), { connectionId: 'inv_pb', createdAt: serverTimestamp() });
  badShopMirror.update(doc(empDb, 'users/emp_pb'), {
    connectedOwnerUid: 'owner_pb', entitlementConnectionId: 'inv_pb',
    connectedBusinessId: 'shop_pb', shopPaybirrId: 'PBS-0000-0000', businessName: 'PB Shop',
    role: 'employee', updatedAt: serverTimestamp(),
  });
  badShopMirror.set(doc(empDb, `employeePhones/${empPhone}`), { ownerUid: 'owner_pb', connectionId: 'inv_pb', updatedAt: serverTimestamp() });
  await assertFails(badShopMirror.commit());

  const badAcc = writeBatch(empDb);
  badAcc.update(doc(empDb, 'connections/inv_pb'), {
    employeeUid: 'emp_pb', employeeName: 'Emp PB', employeePaybirrId: 'PB-3333-4444',
    status: 'accepted', employeeSlot: 1, respondedAt: serverTimestamp(),
  });
  badAcc.set(doc(empDb, 'businesses/shop_pb/employeeSlots/1'), { connectionId: 'inv_pb', createdAt: serverTimestamp() });
  badAcc.update(doc(empDb, 'users/emp_pb'), {
    connectedOwnerUid: 'owner_pb', entitlementConnectionId: 'inv_pb',
    connectedBusinessId: 'other', shopPaybirrId: 'PBS-5555-6666', businessName: 'PB Shop',
    role: 'employee', updatedAt: serverTimestamp(),
  });
  badAcc.set(doc(empDb, `employeePhones/${empPhone}`), { ownerUid: 'owner_pb', connectionId: 'inv_pb', updatedAt: serverTimestamp() });
  await assertFails(badAcc.commit());

  const okAcc = writeBatch(empDb);
  okAcc.update(doc(empDb, 'connections/inv_pb'), {
    employeeUid: 'emp_pb', employeeName: 'Emp PB', employeePaybirrId: 'PB-3333-4444',
    status: 'accepted', employeeSlot: 1, respondedAt: serverTimestamp(),
  });
  okAcc.set(doc(empDb, 'businesses/shop_pb/employeeSlots/1'), {
    connectionId: 'inv_pb', employeeUid: 'emp_pb', employeeName: 'Emp PB',
    employeePhoneNumber: empPhone, employeePaybirrId: 'PB-3333-4444',
    status: 'active', createdAt: serverTimestamp(),
  });
  okAcc.update(doc(empDb, 'users/emp_pb'), {
    connectedOwnerUid: 'owner_pb', entitlementConnectionId: 'inv_pb',
    businessId: 'shop_pb', shopPaybirrId: 'PBS-5555-6666', businessName: 'PB Shop',
    role: 'employee', updatedAt: serverTimestamp(),
  });
  okAcc.set(doc(empDb, `employeePhones/${empPhone}`), { ownerUid: 'owner_pb', connectionId: 'inv_pb', updatedAt: serverTimestamp() });
  await assertSucceeds(okAcc.commit());

  // Live invitation protection still blocks leaving while accepted
  await assertFails(updateDoc(doc(empDb, 'users/emp_pb'), {
    role: 'pending', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField(), updatedAt: serverTimestamp(),
  }));

  // Owner cannot clear employee shop fields without removing the connection in the same batch
  await assertFails(updateDoc(doc(ownerDb, 'users/emp_pb'), {
    businessId: deleteField(), shopPaybirrId: deleteField(), businessName: deleteField(), updatedAt: serverTimestamp(),
  }));
  // Owner cannot modify unauthorized employee profile fields even inside the removal batch
  const badRem = writeBatch(ownerDb);
  badRem.update(doc(ownerDb, 'connections/inv_pb'), { status: 'removed', removedAt: serverTimestamp() });
  badRem.update(doc(ownerDb, 'users/emp_pb'), {
    role: 'pending', businessId: deleteField(), shopPaybirrId: deleteField(), businessName: deleteField(),
    updatedAt: serverTimestamp(),
  });
  await assertFails(badRem.commit());
  // Owner removes employee atomically: connection removed + slot marked removed + user shop display fields cleared at once
  const rem = writeBatch(ownerDb);
  rem.update(doc(ownerDb, 'connections/inv_pb'), { status: 'removed', removedAt: serverTimestamp() });
  rem.update(doc(ownerDb, 'businesses/shop_pb/employeeSlots/1'), { status: 'removed', removedAt: serverTimestamp() });
  rem.update(doc(ownerDb, 'users/emp_pb'), {
    businessId: deleteField(), connectedBusinessId: deleteField(), primaryBusinessId: deleteField(),
    shopPaybirrId: deleteField(), businessName: deleteField(), updatedAt: serverTimestamp(),
  });
  await assertSucceeds(rem.commit());
  // Immediately after removal (before employee taps OK): shop display fields are gone,
  // while connectedOwnerUid & entitlementConnectionId stay intact for the removal notice.
  const mid = await getDoc(doc(empDb, 'users/emp_pb'));
  assert.strictEqual(mid.data().businessId, undefined);
  assert.strictEqual(mid.data().shopPaybirrId, undefined);
  assert.strictEqual(mid.data().businessName, undefined);
  assert.strictEqual(mid.data().connectedOwnerUid, 'owner_pb');
  assert.strictEqual(mid.data().entitlementConnectionId, 'inv_pb');
  assert.strictEqual(mid.data().role, 'employee');
  // Forging businessId, connectedBusinessId, or shopPaybirrId while returning to pending is still denied
  await assertFails(updateDoc(doc(empDb, 'users/emp_pb'), {
    role: 'pending', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField(),
    businessId: 'other', updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(doc(empDb, 'users/emp_pb'), {
    role: 'pending', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField(),
    connectedBusinessId: 'other', updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(doc(empDb, 'users/emp_pb'), {
    role: 'pending', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField(),
    shopPaybirrId: 'PBS-0000-0000', updatedAt: serverTimestamp(),
  }));
  await assertSucceeds(updateDoc(doc(empDb, 'users/emp_pb'), {
    role: 'pending',
    connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField(),
    businessId: deleteField(), connectedBusinessId: deleteField(), primaryBusinessId: deleteField(),
    shopPaybirrId: deleteField(), businessName: deleteField(),
    updatedAt: serverTimestamp(),
  }));
  const after = await getDoc(doc(empDb, 'users/emp_pb'));
  assert.strictEqual(after.data().paybirrId, 'PB-3333-4444');
  assert.strictEqual(after.data().businessId, undefined);
  assert.strictEqual(after.data().shopPaybirrId, undefined);

  // Review #7: older APK that only drops connectedOwnerUid & entitlementConnectionId still succeeds after removal
  await admin(d => setDoc(doc(d, 'users/emp_old_apk'), {
    role: 'employee', phoneNumber: '+251988888884', fullName: 'Old APK',
    paybirrId: 'PB-4444-5555', connectedOwnerUid: 'owner_pb', entitlementConnectionId: 'inv_pb',
    connectedBusinessId: 'shop_pb', shopPaybirrId: 'PBS-5555-6666', createdAt: Timestamp.fromMillis(1),
  }));
  await assertSucceeds(updateDoc(doc(as('emp_old_apk', '+251988888884'), 'users/emp_old_apk'), {
    role: 'pending', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField(), updatedAt: serverTimestamp(),
  }));

  // Review #2: invited phone can read an abandoned shop that carries paybirrId
  await seedSetup();
  await admin(d => updateDoc(doc(d, 'businesses/shop5'), { paybirrId: 'PBS-1212-3434' }));
  await assertSucceeds(leaveSetup());
  await assertSucceeds(getDoc(doc(as('emp1', '+251961000001'), 'businesses/shop5')));
});

test('Task 9.5 stage 2 review: worst-case accept batch with mirrored paybirrIds stays within rules access limits', async () => {
  await seedSetup();
  const p = '+251961000001';
  await admin(async d => {
    await updateDoc(doc(d, 'businesses/shop5'), { paybirrId: 'PBS-2468-1357' });
    await setDoc(doc(d, 'connections/old1'), { status: 'removed', ownerUid: 'otherOwner', employeeUid: 'emp1',
      employeePhoneNumber: p, ownerBusinessId: 'other' });
    await updateDoc(doc(d, 'users/emp1'), { role: 'employee', paybirrId: 'PB-1357-2468',
      connectedOwnerUid: 'otherOwner', entitlementConnectionId: 'old1' });
    await setDoc(doc(d, `employeePhones/${p}`), { ownerUid: 'otherOwner', connectionId: 'old1', updatedAt: Timestamp.fromMillis(1) });
    await setDoc(doc(d, 'connections/gone'), { status: 'removed', ownerUid: 'owner5', employeeUid: 'empX',
      employeePhoneNumber: '+251961000099', ownerBusinessId: 'shop5', employeeSlot: 1 });
    await setDoc(doc(d, 'businesses/shop5/employeeSlots/1'), { connectionId: 'gone', createdAt: Timestamp.fromMillis(1) });
  });
  const db = as('emp1', p);
  const b = writeBatch(db);
  b.update(doc(db, 'connections/inv1'), {
    employeeUid: 'emp1', employeeName: 'E', employeePaybirrId: 'PB-1357-2468',
    status: 'accepted', employeeSlot: 1, respondedAt: serverTimestamp(),
  });
  b.set(doc(db, 'businesses/shop5/employeeSlots/1'), {
    connectionId: 'inv1', employeeUid: 'emp1', employeeName: 'E',
    employeePhoneNumber: p, employeePaybirrId: 'PB-1357-2468',
    status: 'active', createdAt: serverTimestamp(),
  });
  b.update(doc(db, 'users/emp1'), {
    connectedOwnerUid: 'owner5', entitlementConnectionId: 'inv1',
    businessId: 'shop5', connectedBusinessId: deleteField(), primaryBusinessId: deleteField(),
    shopPaybirrId: 'PBS-2468-1357',
    role: 'employee', updatedAt: serverTimestamp(),
  });
  b.set(doc(db, `employeePhones/${p}`), { ownerUid: 'owner5', connectionId: 'inv1', updatedAt: serverTimestamp() });
  b.update(doc(db, 'businesses/shop5'), { setupState: 'active' });
  await assertSucceeds(b.commit());
});

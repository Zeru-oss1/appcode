// O52 part 2 + Separate clocks (server part): paymentRequests + requestSlots.
// Writes mirror PaymentRequestService.create: slot + request in one commit.
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert');
const { initializeTestEnvironment, assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const { doc, setDoc, getDoc, updateDoc, collection, getDocs, query, where, orderBy, limit,
  writeBatch, serverTimestamp, Timestamp } = require('firebase/firestore');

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
  ownerId = 'owner', amountMinor = 1500, slotId, writeSlot = true, writeRequest = true, slotRequestId } = {}) {
  const sid = slotId ?? `${uid}_${slot}`;
  const rid = requestId ?? `req_${uid}_${slot}_${Math.random().toString(36).slice(2, 8)}`;
  const batch = writeBatch(db);
  if (writeSlot) batch.set(doc(db, `businesses/${business}/requestSlots/${sid}`), {
    employeeId: uid, slot, requestId: slotRequestId ?? rid, createdAt: serverTimestamp(),
  });
  if (writeRequest) batch.set(doc(db, `businesses/${business}/paymentRequests/${rid}`), {
    requestId: rid, businessId: business, employeeId: uid, ownerId, connectionId, slotId: sid,
    amountMinor, status: 'pending', createdAt: serverTimestamp(),
  });
  return { commit: batch.commit(), rid };
}
const cancel = (db, rid, business = 'shop') => updateDoc(doc(db, `businesses/${business}/paymentRequests/${rid}`),
  { status: 'cancelled', updatedAt: serverTimestamp() });

// Admin-seeds a held slot whose request was created `minutesAgo` minutes ago.
async function seedHeld(slot, minutesAgo, status = 'pending', uid = 'employee') {
  const at = Timestamp.fromMillis(Date.now() - minutesAgo * 60 * 1000);
  const rid = `old_${slot}`;
  await admin(async db => {
    await setDoc(doc(db, `businesses/shop/requestSlots/${uid}_${slot}`), { employeeId: uid, slot, requestId: rid, createdAt: at });
    await setDoc(doc(db, `businesses/shop/paymentRequests/${rid}`), { requestId: rid, businessId: 'shop', employeeId: uid,
      ownerId: 'owner', connectionId: 'invitation', slotId: `${uid}_${slot}`, amountMinor: 1500, status, createdAt: at });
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
test('slot is free again after 30 min of SERVER time', async () => {
  await seedHeld(1, 31);
  await assertSucceeds(create(as(), { slot: 1 }).commit);
});
test('slot is still held at 29 min (phone clock cannot free it)', async () => {
  await seedHeld(1, 29);
  await assertFails(create(as(), { slot: 1 }).commit);
});
for (const status of ['matched', 'confirmed', 'rejected']) test(`${status} request frees its slot at once (request doc stays)`, async () => {
  const rid = await seedHeld(1, 5, status);
  await assertSucceeds(create(as(), { slot: 1 }).commit);
  let old;
  await admin(async db => { old = await getDoc(doc(db, `businesses/shop/paymentRequests/${rid}`)); });
  assert.strictEqual(old.data().status, status);
});
test('pending request inside 30 min still holds its slot', async () => {
  await seedHeld(1, 5, 'pending');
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
  await assertSucceeds(setDoc(doc(owner, 'connections/freshInv'), { ownerUid: 'owner', employeePhoneNumber: '+251933333333',
    ownerBusinessId: 'shop', employeeUid: null, status: 'pending', requestedAt: serverTimestamp() }));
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
test('O60: employee → pending only when shop pointers are dropped; never → owner', async () => {
  const { deleteField } = require('firebase/firestore');
  await admin(db => setDoc(doc(db, 'users/employee'), { role: 'employee', phoneNumber: phone, fullName: 'Abebe',
    createdAt: Timestamp.fromMillis(1), connectedOwnerUid: 'owner', entitlementConnectionId: 'invitation' }));
  const me = doc(as(), 'users/employee');
  await assertFails(updateDoc(me, { role: 'owner', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField() }));
  await assertFails(updateDoc(me, { role: 'pending' }));
  await assertFails(updateDoc(me, { role: 'pending', connectedOwnerUid: deleteField() }));
  await assertSucceeds(updateDoc(me, { role: 'pending', connectedOwnerUid: deleteField(), entitlementConnectionId: deleteField(), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(as('employee2', phone2), 'users/employee'), { role: 'employee' }));
});

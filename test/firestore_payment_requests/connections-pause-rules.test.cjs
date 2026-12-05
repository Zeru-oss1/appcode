// Step 7 / O109: owner-given employee name + role on the invitation, employee accept cannot
// change them, and a paused employee cannot request or confirm (claim) a payment.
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
const phoneNew = '+251961000001';
const MIN = 60 * 1000;
before(async () => {
  env = await initializeTestEnvironment({ projectId: 'demo-paybirr-connections-pause', firestore: {
    host: '127.0.0.1', port: 8080,
    rules: readFileSync(path.join(__dirname, '../../firestore.rules'), 'utf8'),
  } });
});
after(async () => { if (env) await env.cleanup(); });
const admin = action => env.withSecurityRulesDisabled(ctx => action(ctx.firestore()));
const as = (uid, verified) => env.authenticatedContext(uid, verified ? { phone_number: verified } : {}).firestore();
const owner = () => as('owner');
const employee = () => as('employee', phone);
const employee2 = () => as('employee2', phone2);
const today = () => Math.floor(Date.now() / 86400000);
const oid = ref => crypto.createHash('sha256').update(`shop|${ref}`).digest('hex');
const connRef = (db, id = 'invitation') => doc(db, `connections/${id}`);
const isPausedOf = async (id = 'invitation') => {
  let v;
  await admin(async db => { v = (await getDoc(connRef(db, id))).data().isPaused; });
  return v;
};

beforeEach(async () => {
  await env.clearFirestore();
  await admin(async db => {
    const values = {
      'users/owner': { role: 'owner', phoneNumber: '+251900000000', createdAt: Timestamp.fromMillis(1) },
      'businesses/shop': { businessId: 'shop', ownerId: 'owner', businessName: 'Shop' },
      'businesses/other': { businessId: 'other', ownerId: 'otherOwner', businessName: 'Other' },
      'connections/invitation': { status: 'accepted', employeeUid: 'employee', employeePhoneNumber: phone, ownerUid: 'owner', ownerBusinessId: 'shop' },
      'connections/invitation2': { status: 'accepted', employeeUid: 'employee2', employeePhoneNumber: phone2, ownerUid: 'owner', ownerBusinessId: 'shop' },
    };
    for (const [p, v] of Object.entries(values)) await setDoc(doc(db, p), v);
  });
});

// ── Change 1: connection create validates owner-typed name and role ──────────
// Mirrors FirebaseService.createConnectionRequest (explicit nulls included).
async function invite(extra = {}, { id = 'inv1', dropKeys = [] } = {}) {
  await admin(db => setDoc(doc(db, '_system/internal/lookupCounters/owner'),
    { count: 1, phone: phoneNew, windowStart: Timestamp.now() }));
  const db = owner();
  const data = { ownerUid: 'owner', ownerName: 'Owner', ownerBusinessName: 'Shop', ownerPhoneNumber: '+251900000000',
    employeePhoneNumber: phoneNew, ownerBusinessId: 'shop', inviteSlot: 1, employeeUid: null, employeeName: null,
    status: 'pending', requestedAt: serverTimestamp(), respondedAt: null, note: null, ...extra };
  for (const k of dropKeys) delete data[k];
  const b = writeBatch(db);
  b.set(doc(db, `connections/${id}`), data);
  b.set(doc(db, `_system/internal/inviteSlots/${phoneNew}_1`), { connectionId: id, createdAt: serverTimestamp() });
  b.set(doc(db, `_system/internal/inviteOwners/${phoneNew}_owner`), { connectionId: id, createdAt: serverTimestamp() });
  return b.commit();
}
test('create: legacy client without name and role still succeeds', async () => {
  await assertSucceeds(invite());
});
test('create: name + role typed by the owner succeed and are stored', async () => {
  await assertSucceeds(invite({ employeeDisplayName: 'Almaz', role: 'Cashier' }));
  await admin(async db => {
    const d = (await getDoc(connRef(db, 'inv1'))).data();
    assert.equal(d.employeeDisplayName, 'Almaz');
    assert.equal(d.role, 'Cashier');
  });
});
test('create: name alone, role alone are fine', async () => {
  await assertSucceeds(invite({ employeeDisplayName: 'Almaz' }));
  await env.clearFirestore(); await admin(db => setDoc(doc(db, 'users/owner'), { role: 'owner', createdAt: Timestamp.fromMillis(1) }));
  await admin(db => setDoc(doc(db, 'businesses/shop'), { businessId: 'shop', ownerId: 'owner', businessName: 'Shop' }));
  await assertSucceeds(invite({ role: 'Cashier' }));
});
test('create: name length 40 ok, 41 refused, empty refused, non-string and null refused', async () => {
  await assertSucceeds(invite({ employeeDisplayName: 'a'.repeat(40) }, { id: 'n40' }));
  await env.clearFirestore(); await admin(db => setDoc(doc(db, 'users/owner'), { role: 'owner', createdAt: Timestamp.fromMillis(1) }));
  await admin(db => setDoc(doc(db, 'businesses/shop'), { businessId: 'shop', ownerId: 'owner', businessName: 'Shop' }));
  await assertFails(invite({ employeeDisplayName: 'a'.repeat(41) }));
  await assertFails(invite({ employeeDisplayName: '' }));
  await assertFails(invite({ employeeDisplayName: 123 }));
  await assertFails(invite({ employeeDisplayName: null }));
  await assertFails(invite({ employeeDisplayName: ['Almaz'] }));
});
test('create: role length 30 ok, 31 refused, empty refused, non-string and null refused', async () => {
  await assertSucceeds(invite({ role: 'r'.repeat(30) }, { id: 'r30' }));
  await env.clearFirestore(); await admin(db => setDoc(doc(db, 'users/owner'), { role: 'owner', createdAt: Timestamp.fromMillis(1) }));
  await admin(db => setDoc(doc(db, 'businesses/shop'), { businessId: 'shop', ownerId: 'owner', businessName: 'Shop' }));
  await assertFails(invite({ role: 'r'.repeat(31) }));
  await assertFails(invite({ role: '' }));
  await assertFails(invite({ role: 5 }));
  await assertFails(invite({ role: null }));
});

// ── Change 2: the employee's accept / reject cannot touch owner-given fields ─
async function seedPending(extra = {}) {
  await admin(async db => {
    await setDoc(doc(db, 'users/emp1'), { role: 'pending', phoneNumber: phoneNew, fullName: 'E', createdAt: Timestamp.fromMillis(1) });
    const data = { status: 'pending', ownerUid: 'owner', employeeUid: null, employeePhoneNumber: phoneNew,
      ownerBusinessId: 'shop', ownerPhoneNumber: '+251900000000', employeeDisplayName: 'Almaz', role: 'Cashier', ...extra };
    await setDoc(connRef(db, 'inv1'), Object.fromEntries(Object.entries(data).filter(([, v]) => v !== undefined)));
  });
}
// Mirrors FirebaseService.acceptConnection (+ extra keys a tampered client might add).
function accept(extra = {}) {
  const db = as('emp1', phoneNew);
  const b = writeBatch(db);
  b.update(connRef(db, 'inv1'), { employeeUid: 'emp1', employeeName: 'Abebe', status: 'accepted', employeeSlot: 1,
    respondedAt: serverTimestamp(), ...extra });
  b.update(doc(db, 'users/emp1'), { connectedOwnerUid: 'owner', entitlementConnectionId: 'inv1', role: 'employee', updatedAt: serverTimestamp() });
  b.set(doc(db, `employeePhones/${phoneNew}`), { ownerUid: 'owner', connectionId: 'inv1', updatedAt: serverTimestamp() });
  b.set(doc(db, 'businesses/shop/employeeSlots/1'), { connectionId: 'inv1', createdAt: serverTimestamp() });
  return b.commit();
}
const reject = (extra = {}) => updateDoc(connRef(as('emp1', phoneNew), 'inv1'),
  { status: 'rejected', employeeUid: 'emp1', respondedAt: serverTimestamp(), ...extra });

test('accept: a normal accept works, keeps the owner-given name and role, employee name stays his own', async () => {
  await seedPending();
  await assertSucceeds(accept());
  await admin(async db => {
    const d = (await getDoc(connRef(db, 'inv1'))).data();
    assert.equal(d.status, 'accepted');
    assert.equal(d.employeeName, 'Abebe');
    assert.equal(d.employeeDisplayName, 'Almaz');
    assert.equal(d.role, 'Cashier');
  });
});
test('accept: legacy invitation without name/role accepts as before', async () => {
  await seedPending({ employeeDisplayName: undefined, role: undefined });
  await assertSucceeds(accept());
});
test('accept: employee cannot change employeeDisplayName, role or isPaused', async () => {
  await seedPending();
  await assertFails(accept({ employeeDisplayName: 'Hacked' }));
  await assertFails(accept({ role: 'Manager' }));
  await assertFails(accept({ role: deleteField() }));
  await assertFails(accept({ employeeDisplayName: deleteField() }));
  await assertFails(accept({ isPaused: false })); // field is added
  await assertSucceeds(accept());
});
test('accept: a seeded isPaused value (true or false) cannot be flipped by the employee', async () => {
  await seedPending({ isPaused: true });
  await assertFails(accept({ isPaused: false }));
  await assertFails(accept({ isPaused: deleteField() }));
  await assertSucceeds(accept());
  assert.equal(await isPausedOf('inv1'), true);
});
test('accept: a seeded explicit null name/role stays writable as null (unchanged)', async () => {
  await seedPending({ employeeDisplayName: null, role: null });
  await assertSucceeds(accept({ employeeDisplayName: null, role: null }));
  await env.clearFirestore();
  await seedPending({ employeeDisplayName: null, role: null });
  await assertFails(accept({ employeeDisplayName: 'Mine' }));
});
test('reject: normal reject works; owner-given fields cannot be changed through it', async () => {
  await seedPending();
  await assertFails(reject({ employeeDisplayName: 'Hacked' }));
  await assertFails(reject({ role: 'Boss' }));
  await assertFails(reject({ isPaused: false }));
  await assertSucceeds(reject());
});

// ── Change 3: a paused employee cannot request or confirm a payment ──────────
function create(db, { uid = 'employee', slot = 1, connectionId = 'invitation', rid } = {}) {
  const requestId = rid ?? `req_${uid}_${slot}_${Math.random().toString(36).slice(2, 8)}`;
  const sid = `${uid}_${slot}`;
  const b = writeBatch(db);
  b.set(doc(db, `businesses/shop/requestSlots/${sid}`), { employeeId: uid, slot, requestId, createdAt: serverTimestamp() });
  b.set(doc(db, `businesses/shop/paymentRequests/${requestId}`), { requestId, businessId: 'shop', employeeId: uid, ownerId: 'owner',
    connectionId, slotId: sid, amountMinor: 1500, bank: 'telebirr', status: 'pending', createdAt: serverTimestamp() });
  return b.commit();
}
const reqPath = rid => `businesses/shop/paymentRequests/${rid}`;
const counterPath = (uid = 'employee') => `businesses/shop/entryCounters/${uid}`;
const setPause = (db, value, id = 'invitation') => updateDoc(connRef(db, id), { isPaused: value });
const pause = (value, id = 'invitation') => admin(db => updateDoc(connRef(db, id), { isPaused: value }));

async function seedRequest(rid, { uid = 'employee', extra = {} } = {}) {
  await admin(db => setDoc(doc(db, reqPath(rid)), {
    requestId: rid, businessId: 'shop', employeeId: uid, ownerId: 'owner',
    connectionId: uid === 'employee' ? 'invitation' : 'invitation2', slotId: `${uid}_1`,
    amountMinor: 10000, bank: 'telebirr', status: 'pending', createdAt: Timestamp.fromMillis(Date.now() - MIN), ...extra,
  }));
}
async function seedOffer(ref, { mode = 'one_tap', requests = ['r1'], employees = ['employee'], code = '1641' } = {}) {
  const id = oid(ref);
  await admin(async db => {
    await setDoc(doc(db, `businesses/shop/offers/${id}`), {
      offerId: id, businessId: 'shop', amountMinor: 10000, bank: 'telebirr',
      paidAt: Timestamp.fromMillis(Date.now() - MIN), mode, codeKind: 'phone', candidateRequestIds: requests,
      candidateEmployeeIds: employees, status: 'open', createdAt: Timestamp.fromMillis(Date.now()),
      ...(mode === 'one_tap' ? { payerName: 'ABEBE' } : {}),
    });
    await setDoc(doc(db, `businesses/shop/offerSecrets/${id}`), { kind: 'phone', code });
  });
  return id;
}
const seedCounter = (data, uid = 'employee') =>
  admin(db => setDoc(doc(db, counterPath(uid)), { updatedAt: Timestamp.now(), ...data }));
function claim(db, id, rid, { uid = 'employee', counter = null } = {}) {
  const b = writeBatch(db);
  b.update(doc(db, `businesses/shop/offers/${id}`),
    { status: 'claimed', claimedRequestId: rid, claimedBy: uid, claimedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  b.update(doc(db, reqPath(rid)),
    { status: 'confirmed', matchedOfferId: id, matchedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  if (counter) b.update(doc(db, counterPath(uid)), { settledOfferId: id, updatedAt: serverTimestamp(), ...counter });
  return b.commit();
}
function enter(db, rid, n, code, uid = 'employee') {
  const b = writeBatch(db);
  b.update(doc(db, reqPath(rid)), { [`attempt${n}`]: code, [`attempt${n}At`]: serverTimestamp(), updatedAt: serverTimestamp() });
  b.set(doc(db, counterPath(uid)), { day: today(), dayWrong: 1, streak: 1, lastRequestId: rid, lastN: n, updatedAt: serverTimestamp() });
  return b.commit();
}

test('pause: owner sets isPaused true, paused employee cannot create a request; false or missing can', async () => {
  await assertSucceeds(create(employee(), { slot: 1 })); // field missing (legacy)
  await assertSucceeds(setPause(owner(), true));
  await assertFails(create(employee(), { slot: 2 }));
  await assertSucceeds(setPause(owner(), false));
  await assertSucceeds(create(employee(), { slot: 2 }));  // false
});
test('pause: after the owner un-pauses, the same employee creates again', async () => {
  await pause(true);
  await assertFails(create(employee(), { slot: 1 }));
  await assertSucceeds(setPause(owner(), false));
  await assertSucceeds(create(employee(), { slot: 1 }));
});
test('pause: an explicit null or non-bool junk value is not a pause (owner rule only writes bool/null)', async () => {
  await pause(null);
  await assertSucceeds(create(employee(), { slot: 1 }));
  await pause('true'); // admin-written junk: only boolean true blocks
  await assertSucceeds(create(employee(), { slot: 2 }));
});
test('pause: ONE_TAP claim is refused while paused, works after un-pause', async () => {
  await seedRequest('r1');
  const id = await seedOffer('P1');
  await pause(true);
  await assertFails(claim(employee(), id, 'r1'));
  await assertSucceeds(setPause(owner(), false));
  await assertSucceeds(claim(employee(), id, 'r1'));
});
test('pause: ONE_TAP claim works with isPaused false and with the field missing', async () => {
  await seedRequest('r1');
  await pause(false);
  await assertSucceeds(claim(employee(), await seedOffer('P2'), 'r1'));
  await seedRequest('r2');
  await admin(db => updateDoc(connRef(db), { isPaused: deleteField() }));
  await assertSucceeds(claim(employee(), await seedOffer('P3', { requests: ['r2'] }), 'r2'));
});
test('pause: LAST_FOUR code claim (entry already written) is refused while paused, works after un-pause', async () => {
  await seedRequest('r1', { extra: { attempt1: '1641', attempt1At: Timestamp.now() } });
  await seedCounter({ day: today(), dayWrong: 1, streak: 1, lastRequestId: 'r1', lastN: 1 });
  const id = await seedOffer('P4', { mode: 'last_four' });
  await pause(true);
  await assertFails(claim(employee(), id, 'r1', { counter: { dayWrong: 0, streak: 0 } }));
  await pause(false);
  await assertSucceeds(claim(employee(), id, 'r1', { counter: { dayWrong: 0, streak: 0 } }));
});
test('pause: a code entry attempt is refused while paused (a step toward confirming)', async () => {
  await seedRequest('r1');
  await pause(true);
  await assertFails(enter(employee(), 'r1', 1, '1641'));
  await pause(false);
  await assertSucceeds(enter(employee(), 'r1', 1, '1641'));
});
test('pause: an already open request can still be cancelled, extended and its ONE_TAP offer rejected (deliberately open)', async () => {
  await seedRequest('r1');
  await seedRequest('r2');
  const offer = await seedOffer('P5', { requests: ['r2'] });
  await pause(true);
  await assertSucceeds(updateDoc(doc(employee(), reqPath('r1')), { extensions: 1, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(employee(), `businesses/shop/offers/${offer}`),
    { status: 'owner_review', reviewReason: 'not_mine', payerName: deleteField(), updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(employee(), reqPath('r1')), { status: 'cancelled', updatedAt: serverTimestamp() }));
});
test('pause: a paused employee still reads his own connection and request', async () => {
  await seedRequest('r1');
  await pause(true);
  await assertSucceeds(getDoc(connRef(employee())));
  await assertSucceeds(getDoc(doc(employee(), reqPath('r1'))));
});
test('pause: two employees in one shop — employee2 keeps working while employee is paused', async () => {
  await pause(true, 'invitation');
  await pause(false, 'invitation2');
  await assertFails(create(employee(), { slot: 1 }));
  await assertSucceeds(create(employee2(), { uid: 'employee2', connectionId: 'invitation2', slot: 1 }));
  await seedRequest('r1');
  await seedRequest('r2', { uid: 'employee2' });
  const o1 = await seedOffer('Q1', { requests: ['r1'] });
  const o2 = await seedOffer('Q2', { requests: ['r2'], employees: ['employee2'] });
  await assertFails(claim(employee(), o1, 'r1'));
  await assertSucceeds(claim(employee2(), o2, 'r2', { uid: 'employee2' }));
});
test('pause: the paused employee cannot un-pause himself; employee2 and another shop owner cannot touch it', async () => {
  await pause(true);
  await assertFails(setPause(employee(), false));
  await assertFails(setPause(employee2(), false));
  await assertFails(setPause(as('otherOwner'), false));
  await assertFails(setPause(as('otherOwner'), true));
  assert.equal(await isPausedOf(), true);
  await pause(false);
  await assertFails(setPause(as('otherOwner'), true));
  await assertFails(setPause(employee(), true));
  assert.equal(await isPausedOf(), false);
});

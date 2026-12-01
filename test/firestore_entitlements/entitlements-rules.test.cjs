const { readFileSync } = require('node:fs');
const { test, before, after, beforeEach } = require('node:test');
const { initializeTestEnvironment, assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const { doc, setDoc, getDoc, updateDoc, deleteDoc, deleteField, collection, getDocs, query, where, limit, Timestamp, writeBatch, serverTimestamp } = require('firebase/firestore');
let env;
const phone = '+251911111111';
before(async () => {
 env = await initializeTestEnvironment({ projectId: 'demo-paybirr-entitlements', firestore: {
  host: '127.0.0.1', port: 8080,
  rules: readFileSync(require('node:path').join(__dirname, '../../firestore.rules'),'utf8'),
 }});
});
after(async () => { if(env) await env.cleanup(); });
const admin = action => env.withSecurityRulesDisabled(ctx => action(ctx.firestore()));
const employee = (uid='employee', verified=phone) => env.authenticatedContext(uid, verified ? {phone_number:verified} : {}).firestore();
beforeEach(async () => {
 await env.clearFirestore();
 await admin(async db => {
  const values = {
   'businesses/shop': { businessId:'shop', ownerId:'owner', businessName:'Shop', subscriptionTier:'premium', premiumExpiresAt:null },
   'businesses/other': { businessId:'other', ownerId:'otherOwner', businessName:'Other' },
   'users/employee': { role:'employee', phoneNumber:phone, createdAt:Timestamp.fromMillis(1), entitlementConnectionId:'invitation' },
   'users/otherEmployee': { role:'employee', entitlementConnectionId:'invitation' },
   'connections/invitation': {status:'accepted', employeeUid:'employee', employeePhoneNumber:phone, ownerUid:'owner', ownerBusinessId:'shop'},
  };
  for (const [p,v] of Object.entries(values)) await setDoc(doc(db,p),v);
 });
});
test('accepted employee may GET only its invited business', async () => { await assertSucceeds(getDoc(doc(employee(),'businesses/shop'))); });
test('owner GET remains allowed', async () => { await assertSucceeds(getDoc(doc(employee('owner'),'businesses/shop'))); });
test('unauthenticated GET is denied', async () => { await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),'businesses/shop'))); });
test('cross-business GET is denied', async () => { await assertFails(getDoc(doc(employee(),'businesses/other'))); });
test('copied profile pointer does not authorize another UID', async () => { await assertFails(getDoc(doc(employee('otherEmployee'),'businesses/shop'))); });
test('incorrect OTP phone is denied', async () => { await assertFails(getDoc(doc(employee('employee','+251922222222'),'businesses/shop'))); });
test('missing OTP phone is denied', async () => { await assertFails(getDoc(doc(employee('employee',null),'businesses/shop'))); });
for (const status of ['pending','rejected','cancelled']) test(`${status} invitation revokes access`, async () => {
 await admin(db => updateDoc(doc(db,'connections/invitation'),{status}));
 await assertFails(getDoc(doc(employee(),'businesses/shop')));
});
test('deleted invitation revokes access', async () => {
 await admin(db => deleteDoc(doc(db,'connections/invitation')));
 await assertFails(getDoc(doc(employee(),'businesses/shop')));
});
test('missing or malformed selector is denied', async () => {
 await admin(db => setDoc(doc(db,'users/employee'),{role:'employee'}));
 await assertFails(getDoc(doc(employee(),'businesses/shop')));
});
test('forged businessId in own profile does not grant membership', async () => {
 await admin(db => setDoc(doc(db,'users/employee'),{role:'employee',businessId:'shop',entitlementConnectionId:'fake'}));
 await assertFails(getDoc(doc(employee(),'businesses/shop')));
});
test('invitation owner must match actual business owner', async () => {
 await admin(db => updateDoc(doc(db,'connections/invitation'),{ownerUid:'otherOwner'}));
 await assertFails(getDoc(doc(employee(),'businesses/shop')));
});
test('invitation business pointer must match exact requested business', async () => {
 await admin(db => updateDoc(doc(db,'connections/invitation'),{ownerBusinessId:'other'}));
 await assertFails(getDoc(doc(employee(),'businesses/shop')));
});
test('unreviewed/private business fields fail closed for employees', async () => {
 await admin(db => updateDoc(doc(db,'businesses/shop'),{privateBankDetails:'sensitive'}));
 await assertFails(getDoc(doc(employee(),'businesses/shop')));
 await assertSucceeds(getDoc(doc(employee('owner'),'businesses/shop')));
});
test('employee business LIST remains denied', async () => {
 await assertFails(getDocs(query(collection(employee(),'businesses'),where('ownerId','==','owner'),limit(10))));
});
test('employee cannot change subscriptionTier', async () => {
 await assertFails(updateDoc(doc(employee(),'businesses/shop'),{subscriptionTier:'premium'}));
});
test('employee PaymentEvent writes remain forbidden', async () => {
 await assertFails(setDoc(doc(employee(),'businesses/shop/paymentEvents/event'),{eventId:'event'}));
});
test('part C (D2): even the owner can no longer create a PaymentEvent; old ones stay owner-readable', async () => {
 const valid = { eventId:'event', businessId:'shop', provider:'telebirr', amountMinor:150000,
  sourceEventTime:Timestamp.fromMillis(Date.now()), createdAt:Timestamp.fromMillis(Date.now()) };
 await assertFails(setDoc(doc(employee('owner'),'businesses/shop/paymentEvents/event'),valid));
 await assertFails(setDoc(doc(employee('owner'),'businesses/shop/paymentEvents/event2'),{...valid, eventId:'event2', balanceMinor:999}));
 await admin(db => setDoc(doc(db,'businesses/shop/paymentEvents/old'),{...valid, eventId:'old'}));
 await assertSucceeds(getDoc(doc(employee('owner'),'businesses/shop/paymentEvents/old')));
 await assertFails(getDoc(doc(employee(),'businesses/shop/paymentEvents/old')));
 await assertFails(updateDoc(doc(employee('owner'),'businesses/shop/paymentEvents/old'),{amountMinor:1}));
 await assertFails(deleteDoc(doc(employee('owner'),'businesses/shop/paymentEvents/old')));
});
test('employee cannot write another users profile selector', async () => {
 await assertFails(updateDoc(doc(employee(),'users/otherEmployee'),{entitlementConnectionId:'invitation'}));
});

// O106 (2026-11-05): the selector may only name the user's own accepted
// invitation, so a forged value is now refused instead of merely useless.
test('employee may keep its own selector; a forged selector is refused', async () => {
 await assertSucceeds(updateDoc(doc(employee(),'users/employee'),{entitlementConnectionId:'invitation'}));
 await assertSucceeds(getDoc(doc(employee(),'businesses/shop')));
 await assertFails(updateDoc(doc(employee(),'users/employee'),{entitlementConnectionId:'forged'}));
 await assertSucceeds(getDoc(doc(employee(),'businesses/shop')));
});

// O128 (owner 2026-11-20): the owner can never set, move or remove his own
// Premium end date or plan (a missing date means "no end" to the rules).
test('O128: the owner cannot set, move or remove premiumExpiresAt', async () => {
 const shop = doc(employee('owner'),'businesses/shop');
 // Seeded: premium with no end date → adding one or extending is refused.
 await assertFails(updateDoc(shop,{premiumExpiresAt:Timestamp.fromMillis(Date.now()+365*86400000)}));
 // An expired Premium cannot be extended, cleared or removed by the owner.
 await admin(db => updateDoc(doc(db,'businesses/shop'),{premiumExpiresAt:Timestamp.fromMillis(Date.now()-1000)}));
 await assertFails(updateDoc(shop,{premiumExpiresAt:Timestamp.fromMillis(Date.now()+86400000)}));
 await assertFails(updateDoc(shop,{premiumExpiresAt:null}));
 await assertFails(updateDoc(shop,{premiumExpiresAt:deleteField()}));
 // Hidden inside an otherwise ordinary update: still refused.
 await assertFails(updateDoc(shop,{businessName:'New name',premiumExpiresAt:deleteField()}));
});
test('O128: the owner cannot change premiumPlan', async () => {
 const shop = doc(employee('owner'),'businesses/shop');
 await assertFails(updateDoc(shop,{premiumPlan:'yearly'}));
 await admin(db => updateDoc(doc(db,'businesses/shop'),{premiumPlan:'monthly'}));
 await assertFails(updateDoc(shop,{premiumPlan:'yearly'}));
 await assertFails(updateDoc(shop,{premiumPlan:deleteField()}));
});
test('O128: an ordinary owner update still works; an employee still cannot touch the plan', async () => {
 await assertSucceeds(updateDoc(doc(employee('owner'),'businesses/shop'),{businessName:'New name'}));
 await assertFails(updateDoc(doc(employee(),'businesses/shop'),{premiumExpiresAt:deleteField()}));
});
test('Task 9.5 stage 2: connected employee may GET business with paybirrId; owner cannot change paybirrId once set', async () => {
 const ownerDb = employee('owner');
 const shop = doc(ownerDb,'businesses/shop');
 // Unreserved or wrong-prefix paybirrId is denied
 await assertFails(updateDoc(shop,{paybirrId:'PB-1234-5678'}));
 await assertFails(updateDoc(shop,{paybirrId:'PBS-4829-1735'}));
 // Atomic reservation in _system/internal/paybirrIds succeeds once
 const reserve = writeBatch(ownerDb);
 reserve.update(shop,{paybirrId:'PBS-4829-1735'});
 reserve.set(doc(ownerDb,'_system/internal/paybirrIds/PBS-4829-1735'),{kind:'shop',targetId:'shop',createdAt:serverTimestamp()});
 await assertSucceeds(reserve.commit());
 await assertSucceeds(getDoc(doc(employee(),'businesses/shop'))); // allowlisted for employee
 await assertFails(updateDoc(shop,{paybirrId:'PBS-9999-0000'})); // immutable once set
 await assertFails(updateDoc(shop,{paybirrId:deleteField()})); // cannot remove
});

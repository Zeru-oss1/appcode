// Issue #14: a payment document that does not exist must be DENIED cleanly.
// Before the fix `match /payments/{paymentId}` read the ownership fields straight
// off `resource.data`, and `resource` is null when the document does not exist.
// The rule then stopped with a "Null value error" instead of a verdict
// (Firebase Rules Playground: "Simulator error (line 244 null value error)",
// .kiro/DEFERRED_TASKS.md item 2).
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert');
const { initializeTestEnvironment, assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const { doc, setDoc, getDoc, updateDoc, serverTimestamp, Timestamp } = require('firebase/firestore');

let env;
before(async () => {
  env = await initializeTestEnvironment({ projectId: 'demo-paybirr-payments', firestore: {
    host: '127.0.0.1', port: 8080,
    rules: readFileSync(path.join(__dirname, '../../firestore.rules'), 'utf8'),
  } });
});
after(async () => { if (env) await env.cleanup(); });

const admin = action => env.withSecurityRulesDisabled(ctx => action(ctx.firestore()));
const as = uid => env.authenticatedContext(uid).firestore();

// Shape written by the app (cashierId/cashierName/ownerId/amount/status/createdAt/queueNumber).
const payment = (over = {}) => ({
  cashierId: 'employee', cashierName: 'Employee', ownerId: 'owner', amount: 1500,
  status: 'pending', createdAt: Timestamp.fromMillis(1), queueNumber: 1, ...over,
});

beforeEach(async () => {
  await env.clearFirestore();
  await admin(db => setDoc(doc(db, 'payments/payment1'), payment()));
});

// The client sees PERMISSION_DENIED for both a deny and a rule evaluation error,
// so the rule's own message is what separates a verdict from a null value error.
async function denialMessage(promise) {
  try {
    await promise;
  } catch (e) {
    assert.strictEqual(e.code, 'permission-denied', `unexpected error: ${e.code} ${e.message}`);
    return e.message;
  }
  assert.fail('expected the request to be denied, but it was allowed');
}
const assertNoNullValueError = (message, where) =>
  assert.ok(!/null value error/i.test(message),
    `${where}: rules stopped with a null value error instead of a verdict: ${message}`);

// ── Acceptance 1: missing document -> deny, no evaluation (null value) error ──
test('read of a payment that does not exist is denied without a null value error', async () => {
  const message = await denialMessage(getDoc(doc(as('owner'), 'payments/does-not-exist')));
  assertNoNullValueError(message, 'owner read');
});

test('update of a payment that does not exist is denied without a null value error', async () => {
  const message = await denialMessage(updateDoc(doc(as('owner'), 'payments/does-not-exist'),
    { status: 'confirmed', updatedAt: serverTimestamp() }));
  assertNoNullValueError(message, 'owner update');
});

test('the cashier is denied the same way for a missing payment', async () => {
  const message = await denialMessage(getDoc(doc(as('employee'), 'payments/does-not-exist')));
  assertNoNullValueError(message, 'cashier read');
});

test('an unauthenticated read of a missing payment is denied, not an error', async () => {
  const message = await denialMessage(getDoc(doc(env.unauthenticatedContext().firestore(), 'payments/does-not-exist')));
  assertNoNullValueError(message, 'unauthenticated read');
});

// ── Acceptance 2: existing document keeps the intended verdicts ──
test('the owner reads its own payment (allow)', async () => {
  await assertSucceeds(getDoc(doc(as('owner'), 'payments/payment1')));
});

test('the cashier of the payment reads it (allow)', async () => {
  await assertSucceeds(getDoc(doc(as('employee'), 'payments/payment1')));
});

test('a user of another shop cannot read the payment (deny)', async () => {
  await assertFails(getDoc(doc(as('otherOwner'), 'payments/payment1')));
});

test('a user of another shop cannot update the payment (deny)', async () => {
  await assertFails(updateDoc(doc(as('otherOwner'), 'payments/payment1'),
    { status: 'confirmed', updatedAt: serverTimestamp() }));
});

test('the owner confirms a pending payment (allow)', async () => {
  await assertSucceeds(updateDoc(doc(as('owner'), 'payments/payment1'),
    { status: 'confirmed', updatedAt: serverTimestamp() }));
});

test('the cashier cancels its own pending payment (allow)', async () => {
  await assertSucceeds(updateDoc(doc(as('employee'), 'payments/payment1'),
    { status: 'cancelled', updatedAt: serverTimestamp() }));
});

test('a non-party cannot cancel the payment (deny)', async () => {
  await assertFails(updateDoc(doc(as('otherOwner'), 'payments/payment1'),
    { status: 'cancelled', updatedAt: serverTimestamp() }));
});

test('delete stays forbidden (deny)', async () => {
  const { deleteDoc } = require('firebase/firestore');
  await assertFails(deleteDoc(doc(as('owner'), 'payments/payment1')));
});

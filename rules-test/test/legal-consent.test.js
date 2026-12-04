import { after, before, beforeEach, test } from 'node:test';

import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteField, doc, serverTimestamp, Timestamp, updateDoc } from 'firebase/firestore';

import { createEnv, googleUser, profile, seed } from './helpers.js';

let env;

before(async () => {
  env = await createEnv();
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed(env, {
    'users/ana': profile({ tier: 2 }),
    'users/done': profile({ tier: 2, legalAcceptedAt: Timestamp.fromMillis(1_700_000_000_000) }),
    'users/bob': profile({ tier: 2 }),
  });
});

test('a user records their own legal acceptance once, with the server time', async () => {
  await assertSucceeds(updateDoc(doc(googleUser(env, 'ana'), 'users/ana'), { legalAcceptedAt: serverTimestamp() }));
});

test('the acceptance time must be the server time', async () => {
  await assertFails(
    updateDoc(doc(googleUser(env, 'ana'), 'users/ana'), { legalAcceptedAt: Timestamp.fromMillis(1_000) }),
  );
});

test('an acceptance cannot be changed or removed', async () => {
  const db = googleUser(env, 'done');
  await assertFails(updateDoc(doc(db, 'users/done'), { legalAcceptedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db, 'users/done'), { legalAcceptedAt: deleteField() }));
});

test('no one records an acceptance for another user', async () => {
  await assertFails(updateDoc(doc(googleUser(env, 'bob'), 'users/ana'), { legalAcceptedAt: serverTimestamp() }));
});

test('the acceptance cannot carry other profile changes', async () => {
  await assertFails(
    updateDoc(doc(googleUser(env, 'ana'), 'users/ana'), { legalAcceptedAt: serverTimestamp(), tier: 5 }),
  );
});

// Tests for firebase/firestore.rules. Run from this folder: npm test
// (starts the Firestore emulator, runs these, stops it).
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  arrayUnion,
  doc,
  getDoc,
  getDocs,
  collection,
  setDoc,
  updateDoc,
  deleteDoc,
} from 'firebase/firestore';

let env;

// Where someone's email is filed: the app makes the same key.
const key = (email) => createHash('sha256').update(email.toLowerCase()).digest('hex');

const now = () => Timestamp.now();
const inDays = (d) => Timestamp.fromMillis(Date.now() + d * 86400000);

// Signed-in users. Diya's Google email is verified; Mallory's is not.
const vivek = () => env.authenticatedContext('vivek', { email: 'vivek@gmail.com', email_verified: true }).firestore();
const aarav = () => env.authenticatedContext('aarav', { email: 'aarav@gmail.com', email_verified: true }).firestore();
const diya = () => env.authenticatedContext('diya', { email: 'Diya@Gmail.com', email_verified: true }).firestore();
const mallory = () => env.authenticatedContext('mallory', { email: 'diya@gmail.com', email_verified: false }).firestore();
const nobody = () => env.unauthenticatedContext().firestore();

const group = (overrides = {}) => ({
  name: 'Goa trip',
  type: 'group',
  memberIds: ['vivek'],
  createdBy: 'vivek',
  createdAt: now(),
  memberInfo: { vivek: { name: 'Vivek', upiId: 'vivek@okhdfcbank' } },
  guests: { g_diya: { name: 'Diya', email: 'diya@gmail.com' }, g_kabir: { name: 'Kabir' } },
  claims: {},
  ...overrides,
});

const expense = (overrides = {}) => ({
  title: 'Beach shack',
  amountPaise: 240000,
  date: now(),
  paidBy: 'vivek',
  shares: { vivek: 60000, aarav: 60000, g_diya: 60000, g_kabir: 60000 },
  splitMode: 'equal',
  createdBy: 'vivek',
  updatedAt: now(),
  deleted: false,
  ...overrides,
});

// Set up data without rules.
async function seed(fn) {
  await env.withSecurityRulesDisabled(async (ctx) => fn(ctx.firestore()));
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-paisapal',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});
after(async () => env.cleanup());
beforeEach(async () => env.clearFirestore());

describe('users', () => {
  test('each user reads and writes only their own document', async () => {
    await assertSucceeds(setDoc(doc(vivek(), 'users/vivek'), { name: 'Vivek', backupKey: 'k' }));
    await assertSucceeds(getDoc(doc(vivek(), 'users/vivek')));
    await assertFails(getDoc(doc(aarav(), 'users/vivek')));
    await assertFails(setDoc(doc(aarav(), 'users/vivek'), { name: 'x' }));
    await assertFails(getDoc(doc(nobody(), 'users/vivek')));
  });
});

describe('groups', () => {
  test('anyone signed in can create a group with only themselves', async () => {
    await assertSucceeds(setDoc(doc(vivek(), 'groups/g1'), group()));
    await assertFails(setDoc(doc(nobody(), 'groups/g2'), group()));
    await assertFails(setDoc(doc(vivek(), 'groups/g3'), group({ memberIds: ['vivek', 'aarav'] })));
    await assertFails(setDoc(doc(vivek(), 'groups/g4'), group({ createdBy: 'aarav' })));
    await assertFails(setDoc(doc(vivek(), 'groups/g5'), group({ claims: { g_diya: 'vivek' } })));
  });

  test('only members can read a group', async () => {
    await seed((db) => setDoc(doc(db, 'groups/g1'), group()));
    await assertSucceeds(getDoc(doc(vivek(), 'groups/g1')));
    await assertFails(getDoc(doc(aarav(), 'groups/g1')));
    await assertFails(getDoc(doc(nobody(), 'groups/g1')));
  });

  test('a member edits the name and guests, but not who is in it', async () => {
    await seed((db) => setDoc(doc(db, 'groups/g1'), group({ memberIds: ['vivek', 'aarav'] })));
    await assertSucceeds(updateDoc(doc(aarav(), 'groups/g1'), { name: 'Goa 2027' }));
    await assertSucceeds(updateDoc(doc(aarav(), 'groups/g1'), { 'guests.g_riya': { name: 'Riya' } }));
    await assertSucceeds(updateDoc(doc(aarav(), 'groups/g1'), { 'memberInfo.aarav': { name: 'Aarav' } }));
    await assertFails(updateDoc(doc(aarav(), 'groups/g1'), { 'memberInfo.vivek': { name: 'Bad' } }));
    await assertFails(updateDoc(doc(aarav(), 'groups/g1'), { memberIds: ['aarav'] }));
    await assertFails(updateDoc(doc(aarav(), 'groups/g1'), { 'claims.g_diya': 'aarav' }));
  });

  test('groups are never deleted', async () => {
    await seed((db) => setDoc(doc(db, 'groups/g1'), group()));
    await assertFails(deleteDoc(doc(vivek(), 'groups/g1')));
  });
});

describe('invites and joining', () => {
  const invite = (overrides = {}) => ({
    groupId: 'g1', groupName: 'Goa trip', createdBy: 'vivek', createdByName: 'Vivek',
    expiresAt: inDays(7), ...overrides,
  });

  test('a member creates a 6-character invite for up to 8 days', async () => {
    await seed((db) => setDoc(doc(db, 'groups/g1'), group()));
    await assertSucceeds(setDoc(doc(vivek(), 'invites/K7M2QX'), invite()));
    await assertFails(setDoc(doc(aarav(), 'invites/AAAAAA'), invite({ createdBy: 'aarav' })));
    await assertFails(setDoc(doc(vivek(), 'invites/LONGCODE'), invite()));
    await assertFails(setDoc(doc(vivek(), 'invites/BBBBBB'), invite({ expiresAt: inDays(30) })));
  });

  test('read one invite by code, never list them; expired ones are hidden', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'invites/K7M2QX'), invite());
      await setDoc(doc(db, 'invites/OLDOLD'), invite({ expiresAt: inDays(-1) }));
    });
    await assertSucceeds(getDoc(doc(aarav(), 'invites/K7M2QX')));
    await assertFails(getDoc(doc(aarav(), 'invites/OLDOLD')));
    await assertFails(getDocs(collection(aarav(), 'invites')));
    await assertFails(getDoc(doc(nobody(), 'invites/K7M2QX')));
  });

  test('joining with a valid code adds only yourself', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'groups/g1'), group());
      await setDoc(doc(db, 'invites/K7M2QX'), invite());
    });
    await assertSucceeds(updateDoc(doc(aarav(), 'groups/g1'), {
      memberIds: arrayUnion('aarav'),
      'memberInfo.aarav': { name: 'Aarav' },
      lastJoinCode: 'K7M2QX',
    }));
    await assertSucceeds(getDoc(doc(aarav(), 'groups/g1')));
  });

  test('joining fails with no code, a wrong group, an expired code, or for someone else', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'groups/g1'), group());
      await setDoc(doc(db, 'groups/g2'), group({ name: 'Other' }));
      await setDoc(doc(db, 'invites/K7M2QX'), invite());
      await setDoc(doc(db, 'invites/OLDOLD'), invite({ expiresAt: inDays(-1) }));
    });
    const join = (code) => ({ memberIds: arrayUnion('aarav'), 'memberInfo.aarav': { name: 'Aarav' }, lastJoinCode: code });
    await assertFails(updateDoc(doc(aarav(), 'groups/g1'), { memberIds: arrayUnion('aarav') }));
    await assertFails(updateDoc(doc(aarav(), 'groups/g2'), join('K7M2QX')));
    await assertFails(updateDoc(doc(aarav(), 'groups/g1'), join('OLDOLD')));
    await assertFails(updateDoc(doc(aarav(), 'groups/g1'), {
      memberIds: arrayUnion('mallory'), lastJoinCode: 'K7M2QX',
    }));
    await assertFails(updateDoc(doc(aarav(), 'groups/g1'), { ...join('K7M2QX'), name: 'Hijacked' }));
  });
});

describe('claiming a guest', () => {
  beforeEach(async () => {
    await seed((db) => setDoc(doc(db, 'groups/g1'), group({ memberIds: ['vivek', 'diya', 'mallory'] })));
  });

  test('the member whose verified email matches can claim the guest', async () => {
    await assertSucceeds(updateDoc(doc(diya(), 'groups/g1'), {
      'claims.g_diya': 'diya', lastClaim: 'g_diya', 'memberInfo.diya': { name: 'Diya' },
    }));
  });

  test('nobody else can claim it, and not with an unverified email', async () => {
    await assertFails(updateDoc(doc(vivek(), 'groups/g1'), { 'claims.g_diya': 'vivek', lastClaim: 'g_diya' }));
    await assertFails(updateDoc(doc(mallory(), 'groups/g1'), { 'claims.g_diya': 'mallory', lastClaim: 'g_diya' }));
    // Kabir has no email, so he cannot be claimed this way.
    await assertFails(updateDoc(doc(diya(), 'groups/g1'), { 'claims.g_kabir': 'diya', lastClaim: 'g_kabir' }));
    // Claiming for someone else.
    await assertFails(updateDoc(doc(diya(), 'groups/g1'), { 'claims.g_diya': 'vivek', lastClaim: 'g_diya' }));
  });

  test('a claimed guest cannot be taken over by anyone else', async () => {
    // Another member whose verified email is also diya@gmail.com.
    const diya2 = () => env.authenticatedContext('diya2', { email: 'diya@gmail.com', email_verified: true }).firestore();
    await seed((db) => updateDoc(doc(db, 'groups/g1'), {
      'claims.g_diya': 'diya', memberIds: ['vivek', 'diya', 'mallory', 'diya2'],
    }));
    await assertFails(updateDoc(doc(diya2(), 'groups/g1'), { 'claims.g_diya': 'diya2', lastClaim: 'g_diya' }));
    await assertFails(updateDoc(doc(vivek(), 'groups/g1'), { 'claims.g_diya': 'vivek' }));
  });
});

describe('one-to-one (direct) splits', () => {
  const direct = (overrides = {}) => group({
    name: 'Aarav', type: 'direct', guests: { g_aarav: { name: 'Aarav' } }, ...overrides,
  });
  const friendCode = (overrides = {}) => ({
    groupId: 'd1', groupName: 'Aarav', createdBy: 'vivek', createdByName: 'Vivek',
    guestId: 'g_aarav', expiresAt: inDays(7), ...overrides,
  });
  const joinAs = (uid) => ({
    memberIds: arrayUnion(uid), [`memberInfo.${uid}`]: { name: uid },
    lastJoinCode: 'FRND22', [`claims.g_aarav`]: uid, lastClaim: 'g_aarav',
  });

  test('made with exactly one friend', async () => {
    await assertSucceeds(setDoc(doc(vivek(), 'groups/d1'), direct()));
    await assertFails(setDoc(doc(vivek(), 'groups/d2'), direct({ guests: {} })));
    await assertFails(setDoc(doc(vivek(), 'groups/d3'), direct({
      guests: { g_aarav: { name: 'Aarav' }, g_kabir: { name: 'Kabir' } },
    })));
  });

  test('no one can be added as a guest later', async () => {
    await seed((db) => setDoc(doc(db, 'groups/d1'), direct()));
    await assertFails(updateDoc(doc(vivek(), 'groups/d1'), { 'guests.g_kabir': { name: 'Kabir' } }));
    // Fixing the friend's name or email is fine.
    await assertSucceeds(updateDoc(doc(vivek(), 'groups/d1'), {
      'guests.g_aarav': { name: 'Aarav S', email: 'aarav@gmail.com' },
    }));
  });

  test('the friend joins with the code and becomes the guest, with no email needed', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'groups/d1'), direct());
      await setDoc(doc(db, 'invites/FRND22'), friendCode());
    });
    await assertSucceeds(setDoc(doc(vivek(), 'invites/FRND33'), friendCode()));
    await assertSucceeds(updateDoc(doc(aarav(), 'groups/d1'), joinAs('aarav')));
    await assertSucceeds(getDoc(doc(aarav(), 'groups/d1')));
  });

  test('a third person cannot join, even with the code', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'groups/d1'), direct({
        memberIds: ['vivek', 'aarav'], claims: { g_aarav: 'aarav' },
      }));
      await setDoc(doc(db, 'invites/FRND22'), friendCode());
    });
    await assertFails(updateDoc(doc(diya(), 'groups/d1'), joinAs('diya')));
  });

  test('joining a direct group needs its friend code and must take over the friend', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'groups/d1'), direct());
      await setDoc(doc(db, 'invites/FRND22'), friendCode());
      await setDoc(doc(db, 'invites/K7M2QX'), friendCode({ groupId: 'other' }));
    });
    // A plain group-style join is refused for a direct group.
    await assertFails(updateDoc(doc(aarav(), 'groups/d1'), {
      memberIds: arrayUnion('aarav'), 'memberInfo.aarav': { name: 'Aarav' }, lastJoinCode: 'FRND22',
    }));
    // A code for another group.
    await assertFails(updateDoc(doc(aarav(), 'groups/d1'), { ...joinAs('aarav'), lastJoinCode: 'K7M2QX' }));
    // Claiming for someone else.
    await assertFails(updateDoc(doc(aarav(), 'groups/d1'), { ...joinAs('aarav'), 'claims.g_aarav': 'vivek' }));
  });
});

describe('expenses and settlements', () => {
  beforeEach(async () => {
    await seed((db) => setDoc(doc(db, 'groups/g1'), group({ memberIds: ['vivek', 'aarav'] })));
  });

  test('members add and read expenses that only name people of the group', async () => {
    await assertSucceeds(setDoc(doc(vivek(), 'groups/g1/expenses/e1'), expense()));
    await assertSucceeds(getDoc(doc(aarav(), 'groups/g1/expenses/e1')));
    await assertFails(getDoc(doc(diya(), 'groups/g1/expenses/e1')));
    await assertFails(setDoc(doc(vivek(), 'groups/g1/expenses/e2'), expense({ paidBy: 'stranger' })));
    await assertFails(setDoc(doc(vivek(), 'groups/g1/expenses/e3'), expense({ shares: { vivek: 1, stranger: 1 } })));
    await assertFails(setDoc(doc(vivek(), 'groups/g1/expenses/e4'), expense({ amountPaise: 0 })));
    await assertFails(setDoc(doc(vivek(), 'groups/g1/expenses/e5'), expense({ amountPaise: 24.5 })));
    await assertFails(setDoc(doc(vivek(), 'groups/g1/expenses/e6'), expense({ createdBy: 'aarav' })));
    await assertFails(setDoc(doc(vivek(), 'groups/g1/expenses/e7'), expense({ smsText: 'Rs 2400 debited' })));
    await assertFails(setDoc(doc(diya(), 'groups/g1/expenses/e8'), expense({ createdBy: 'diya' })));
  });

  test('a guest can pay', async () => {
    await assertSucceeds(setDoc(doc(vivek(), 'groups/g1/expenses/e1'), expense({ paidBy: 'g_kabir' })));
  });

  test('expenses are marked deleted, never removed', async () => {
    await seed((db) => setDoc(doc(db, 'groups/g1/expenses/e1'), expense()));
    await assertSucceeds(updateDoc(doc(aarav(), 'groups/g1/expenses/e1'), { deleted: true, updatedAt: now() }));
    await assertFails(deleteDoc(doc(vivek(), 'groups/g1/expenses/e1')));
    await assertFails(updateDoc(doc(aarav(), 'groups/g1/expenses/e1'), { createdBy: 'aarav' }));
  });

  test('settlements between two different people of the group', async () => {
    const s = (o = {}) => ({ from: 'aarav', to: 'vivek', amountPaise: 84000, date: now(), method: 'upi', createdBy: 'aarav', deleted: false, ...o });
    await assertSucceeds(setDoc(doc(aarav(), 'groups/g1/settlements/s1'), s()));
    await assertSucceeds(setDoc(doc(vivek(), 'groups/g1/settlements/s2'), s({ from: 'g_diya', method: 'cash', createdBy: 'vivek' })));
    await assertFails(setDoc(doc(aarav(), 'groups/g1/settlements/s3'), s({ to: 'aarav' })));
    await assertFails(setDoc(doc(aarav(), 'groups/g1/settlements/s4'), s({ method: 'cheque' })));
    await assertFails(setDoc(doc(diya(), 'groups/g1/settlements/s5'), s({ createdBy: 'diya' })));
    await assertFails(deleteDoc(doc(aarav(), 'groups/g1/settlements/s1')));
  });
});

describe('finding a friend by email', () => {
  const entry = (o = {}) => ({ uid: 'aarav', name: 'Aarav Sharma', ...o });

  test('each person files only their own verified email', async () => {
    const mine = `directory/${key('aarav@gmail.com')}`;
    await assertSucceeds(setDoc(doc(aarav(), mine), entry()));
    await assertSucceeds(setDoc(doc(aarav(), mine), entry({ name: 'Aarav' })));
    await assertFails(setDoc(doc(vivek(), mine), entry({ uid: 'vivek' })));
    await assertFails(setDoc(doc(aarav(), mine), entry({ uid: 'vivek' })));
    await assertFails(setDoc(doc(aarav(), mine), entry({ email: 'aarav@gmail.com' })));
    await assertFails(setDoc(doc(aarav(), mine), entry({ name: '' })));
    // Capitals in the Google email do not matter; an unverified email does.
    const diyas = `directory/${key('diya@gmail.com')}`;
    await assertFails(setDoc(doc(mallory(), diyas), entry({ uid: 'mallory' })));
    await assertSucceeds(setDoc(doc(diya(), diyas), entry({ uid: 'diya', name: 'Diya' })));
  });

  test('anyone signed in looks up one email; nobody lists them', async () => {
    const mine = `directory/${key('aarav@gmail.com')}`;
    await seed((db) => setDoc(doc(db, mine), entry()));
    await assertSucceeds(getDoc(doc(vivek(), mine)));
    await assertSucceeds(getDoc(doc(vivek(), `directory/${key('no@one.com')}`)));
    await assertFails(getDoc(doc(nobody(), mine)));
    await assertFails(getDocs(collection(vivek(), 'directory')));
    await assertFails(deleteDoc(doc(vivek(), mine)));
    await assertSucceeds(deleteDoc(doc(aarav(), mine)));
  });
});

describe('friend requests', () => {
  const diyaBox = `requests/${key('diya@gmail.com')}/from`;
  const request = (o = {}) => ({
    groupName: 'Goa trip', type: 'group', guestId: 'g_diya', fromUid: 'vivek', fromName: 'Vivek',
    fromEmail: 'vivek@gmail.com', bills: 2, dismissed: false, ...o,
  });
  const accept = (uid, guestId) => ({
    memberIds: arrayUnion(uid), [`memberInfo.${uid}`]: { name: uid }, [`claims.${guestId}`]: uid, lastClaim: guestId,
  });
  beforeEach(async () => {
    await seed((db) => setDoc(doc(db, 'groups/g1'), group({
      guests: {
        g_diya: { name: 'Diya', email: 'diya@gmail.com' },
        g_aarav: { name: 'Aarav', email: null, uid: 'aarav' },
        g_kabir: { name: 'Kabir', email: null },
      },
    })));
  });

  test('a member sends one to the person they added, by email or account', async () => {
    await assertSucceeds(getDoc(doc(vivek(), `${diyaBox}/g1`)));
    await assertSucceeds(setDoc(doc(vivek(), `${diyaBox}/g1`), request()));
    await assertSucceeds(setDoc(doc(vivek(), `${diyaBox}/g1`), request({ bills: 3 })));
    await assertSucceeds(setDoc(doc(vivek(), 'requests/aarav/from/g1'), request({ guestId: 'g_aarav' })));
  });

  test('not to anyone else, not as someone else, not from outside the group', async () => {
    const aaravBox = `requests/${key('aarav@gmail.com')}/from/g1`;
    await assertFails(setDoc(doc(vivek(), aaravBox), request()));
    await assertFails(setDoc(doc(vivek(), 'requests/mallory/from/g1'), request({ guestId: 'g_kabir' })));
    await assertFails(setDoc(doc(vivek(), `${diyaBox}/g1`), request({ fromEmail: 'boss@gmail.com' })));
    await assertFails(setDoc(doc(vivek(), `${diyaBox}/g1`), request({ fromUid: 'aarav' })));
    await assertFails(setDoc(doc(vivek(), `${diyaBox}/g1`), request({ note: 'Rs 2400' })));
    await assertFails(setDoc(doc(aarav(), `${diyaBox}/g1`), request({ fromUid: 'aarav', fromEmail: 'aarav@gmail.com' })));
  });

  test('only the person it is for sees it, with a verified email', async () => {
    await seed((db) => setDoc(doc(db, `${diyaBox}/g1`), request()));
    await assertSucceeds(getDocs(collection(diya(), diyaBox)));
    await assertSucceeds(getDocs(collection(diya(), 'requests/diya/from')));
    await assertFails(getDocs(collection(aarav(), diyaBox)));
    await assertFails(getDocs(collection(mallory(), diyaBox)));
    await assertFails(getDocs(collection(nobody(), diyaBox)));
    // The sender sees their own, but cannot look through the box.
    await assertSucceeds(getDoc(doc(vivek(), `${diyaBox}/g1`)));
    await assertFails(getDocs(collection(vivek(), diyaBox)));
  });

  test('"Not now" sticks: the sender cannot ask again', async () => {
    await seed((db) => setDoc(doc(db, `${diyaBox}/g1`), request()));
    await assertFails(updateDoc(doc(diya(), `${diyaBox}/g1`), { bills: 9 }));
    await assertFails(updateDoc(doc(aarav(), `${diyaBox}/g1`), { dismissed: true }));
    await assertSucceeds(updateDoc(doc(diya(), `${diyaBox}/g1`), { dismissed: true }));
    await assertFails(setDoc(doc(vivek(), `${diyaBox}/g1`), request()));
    await assertFails(deleteDoc(doc(aarav(), `${diyaBox}/g1`)));
    await assertSucceeds(deleteDoc(doc(diya(), `${diyaBox}/g1`)));
  });

  test('accepting joins the group as the guest they were added as', async () => {
    await assertSucceeds(updateDoc(doc(diya(), 'groups/g1'), accept('diya', 'g_diya')));
    await assertSucceeds(updateDoc(doc(aarav(), 'groups/g1'), accept('aarav', 'g_aarav')));
    await assertSucceeds(getDoc(doc(diya(), 'groups/g1')));
  });

  test('nobody else can use it to get in', async () => {
    await assertFails(updateDoc(doc(mallory(), 'groups/g1'), accept('mallory', 'g_diya')));
    await assertFails(updateDoc(doc(aarav(), 'groups/g1'), accept('aarav', 'g_diya')));
    await assertFails(updateDoc(doc(aarav(), 'groups/g1'), accept('aarav', 'g_kabir')));
    await assertFails(updateDoc(doc(diya(), 'groups/g1'), { ...accept('diya', 'g_diya'), name: 'Hijacked' }));
    await assertFails(updateDoc(doc(diya(), 'groups/g1'), { memberIds: arrayUnion('diya'), 'memberInfo.diya': { name: 'Diya' } }));
    await assertFails(updateDoc(doc(diya(), 'groups/g1'), { ...accept('diya', 'g_diya'), memberIds: arrayUnion('diya', 'mallory') }));
  });

  test('a one-to-one split is accepted once, by the friend', async () => {
    await seed((db) => setDoc(doc(db, 'groups/d1'), group({
      name: 'Diya', type: 'direct', guests: { g_diya: { name: 'Diya', email: 'diya@gmail.com' } },
    })));
    await assertSucceeds(setDoc(doc(vivek(), `${diyaBox}/d1`), request({ groupName: 'Diya', type: 'direct' })));
    await assertSucceeds(updateDoc(doc(diya(), 'groups/d1'), accept('diya', 'g_diya')));
    const diya2 = () => env.authenticatedContext('diya2', { email: 'diya@gmail.com', email_verified: true }).firestore();
    await assertFails(updateDoc(doc(diya2(), 'groups/d1'), accept('diya2', 'g_diya')));
    // Once in, no new request for the same person.
    await assertFails(setDoc(doc(vivek(), `${diyaBox}/d1`), request({ groupName: 'Diya', type: 'direct', bills: 5 })));
  });

  test('a member added by account can take over that guest', async () => {
    await seed((db) => updateDoc(doc(db, 'groups/g1'), { memberIds: ['vivek', 'aarav'] }));
    await assertSucceeds(updateDoc(doc(aarav(), 'groups/g1'), { 'claims.g_aarav': 'aarav', lastClaim: 'g_aarav' }));
  });
});

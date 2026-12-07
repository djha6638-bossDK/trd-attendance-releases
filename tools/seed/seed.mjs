import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const useEmulator = process.argv.includes('--emulator');
const resetPasswords = process.argv.includes('--reset-passwords');
const projectId = process.env.FIREBASE_PROJECT_ID ?? 'kir-staff-attendance';

if (useEmulator) {
  process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
  process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
} else if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.error(
    'GOOGLE_APPLICATION_CREDENTIALS is required for production seeding.\n' +
      'Download a service account key and set the variable before running.',
  );
  process.exit(1);
}

const app = initializeApp({ projectId });
const auth = getAuth(app);
const db = getFirestore(app);

const folder = dirname(fileURLToPath(import.meta.url));
const data = JSON.parse(
  readFileSync(join(folder, 'sample-data.json'), 'utf8'),
);

const loginEmail = (empId) =>
  `${empId.trim().toLowerCase()}@staff.kir.example`;

async function upsertAuthUser(person) {
  const email = loginEmail(person.empId);
  const password = person.password ?? data.defaultPassword;

  let user;
  let created = false;

  try {
    user = await auth.getUserByEmail(email);
  } catch (error) {
    if (error.code !== 'auth/user-not-found') {
      throw error;
    }
    user = await auth.createUser({
      email,
      password,
      displayName: person.name,
    });
    created = true;
  }

  await auth.updateUser(user.uid, {
    email,
    displayName: person.name,
    disabled: person.active === false,
    ...(created || resetPasswords ? { password } : {}),
  });

  return { user, created };
}

async function main() {
  console.log(
    `Seeding ${useEmulator ? 'LOCAL EMULATORS' : `project ${projectId}`} ...`,
  );

  for (const person of data.staff) {
    const empId = person.empId.trim().toUpperCase();
    const empRef = db.collection('empIds').doc(empId);
    const empDoc = await empRef.get();

    // Never overwrite an account that a staff member created from the app.
    if (empDoc.exists) {
      const reservedStaff = await db
        .collection('staff')
        .doc(empDoc.data().uid)
        .get();
      if (reservedStaff.exists && reservedStaff.data().source === 'self') {
        console.warn(
          `SKIP  ${empId.padEnd(10)} is a self-registered account.`,
        );
        continue;
      }
    }

    const { user, created } = await upsertAuthUser(person);

    if (empDoc.exists && empDoc.data().uid !== user.uid) {
      console.warn(
        `SKIP  ${empId.padEnd(10)} is already reserved by another account.`,
      );
      continue;
    }

    const docRef = db.collection('staff').doc(user.uid);
    const existing = await docRef.get();

    await docRef.set(
      {
        empId,
        name: person.name,
        designation: person.designation,
        phone: person.phone,
        role: person.role ?? 'staff',
        active: person.active !== false,
        source: 'seed',
        updatedAt: FieldValue.serverTimestamp(),
        ...(existing.exists
          ? {}
          : {
              mustChangePassword: true,
              createdAt: FieldValue.serverTimestamp(),
            }),
      },
      { merge: true },
    );

    // Keep the employee-id reservation in sync for accounts created by the
    // seed script. Self-registered accounts create this document themselves.
    if (!empDoc.exists) {
      await empRef.set({
        empId,
        uid: user.uid,
        createdAt: FieldValue.serverTimestamp(),
      });
    }

    console.log(
      `Staff ready: ${person.empId.padEnd(10)} ${person.name.padEnd(20)} ` +
        `${person.role ?? 'staff'}${created ? ' (new)' : ''}`,
    );
  }

  console.log('\nDone.');
  console.log(
    resetPasswords || useEmulator
      ? `Login password for every seeded account: ${data.defaultPassword}`
      : 'Existing passwords were left unchanged. Use --reset-passwords to reset them.',
  );
  console.log('Staff log in with their employee id (e.g. KIR001).');
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});

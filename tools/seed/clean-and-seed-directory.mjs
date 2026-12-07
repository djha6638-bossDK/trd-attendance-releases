// One-time cleanup + staff-directory seeding (Admin SDK, free tier).
//
// Default run is a DRY RUN: it only prints counts. Pass flags to apply:
//   node clean-and-seed-directory.mjs --confirm-clean --confirm-seed
//
// Credentials: uses Application Default Credentials (run
// `gcloud auth application-default login` once and tick the
// cloud-platform scope) or GOOGLE_APPLICATION_CREDENTIALS pointing at a
// service-account JSON. Never commit that JSON file.
//
// --confirm-clean deletes ALL Firebase Auth users and the data
// collections below (staff, empIds, attendance, attendanceRequests,
// appSettings). --confirm-seed writes staff-directory.json into the
// staffDirectory collection. Re-running the seed part is safe (merge).
import { readFileSync } from 'node:fs';
import { applicationDefault, cert, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

const args = process.argv.slice(2);
const confirmClean = args.includes('--confirm-clean');
const confirmSeed = args.includes('--confirm-seed');
const projectId = process.env.GCLOUD_PROJECT || 'kir-staff-attendance';
const credPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;

initializeApp({
  credential: credPath
    ? cert(JSON.parse(readFileSync(credPath, 'utf8')))
    : applicationDefault(),
  projectId,
});

const auth = getAuth();
const db = getFirestore();
const COLLECTIONS = [
  'staff',
  'empIds',
  'attendance',
  'attendanceRequests',
  'appSettings',
];

async function listAllUids() {
  const uids = [];
  let page;
  do {
    page = await auth.listUsers(1000, page?.pageToken);
    uids.push(...page.users.map((user) => user.uid));
  } while (page.pageToken);
  return uids;
}

async function countCollection(name) {
  const result = await db.collection(name).count().get();
  return result.data().count;
}

async function deleteCollection(name) {
  let deleted = 0;
  for (;;) {
    const snap = await db.collection(name).limit(400).get();
    if (snap.empty) {
      break;
    }
    const batch = db.batch();
    snap.docs.forEach((doc) => batch.delete(doc.ref));
    await batch.commit();
    deleted += snap.size;
    console.log(`  ${name}: deleted ${deleted} so far...`);
  }
  return deleted;
}

async function deleteAllUsers() {
  const uids = await listAllUids();
  let deleted = 0;
  for (let i = 0; i < uids.length; i += 1000) {
    const result = await auth.deleteUsers(uids.slice(i, i + 1000));
    deleted += result.successCount;
    if (result.errors.length > 0) {
      console.log('  delete errors:', result.errors);
    }
  }
  return { total: uids.length, deleted };
}

async function seedDirectory() {
  const entries = JSON.parse(
    readFileSync(new URL('./staff-directory.json', import.meta.url), 'utf8'),
  );
  const batch = db.batch();
  for (const entry of entries) {
    batch.set(db.collection('staffDirectory').doc(entry.empId), {
      ...entry,
      seededAt: new Date(),
    });
  }
  await batch.commit();
  return entries.length;
}

async function main() {
  console.log(`Project: ${projectId}`);
  const uids = await listAllUids();
  console.log(`Auth users: ${uids.length}`);
  for (const name of COLLECTIONS) {
    console.log(` ${name}: ${await countCollection(name)}`);
  }
  console.log(
    ` staffDirectory (existing): ${await countCollection('staffDirectory')}`,
  );

  if (!confirmClean && !confirmSeed) {
    console.log(
      '\nDry run only. Re-run with --confirm-clean and/or --confirm-seed to apply.',
    );
    return;
  }

  if (confirmClean) {
    console.log('\nDeleting all Auth users...');
    const result = await deleteAllUsers();
    console.log(` deleted users: ${result.deleted}/${result.total}`);
    for (const name of COLLECTIONS) {
      console.log(`Deleting ${name}...`);
      console.log(` deleted: ${await deleteCollection(name)}`);
    }
  }

  if (confirmSeed) {
    console.log('\nSeeding staff directory...');
    console.log(` seeded entries: ${await seedDirectory()}`);
  }

  console.log('\nDone.');
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });

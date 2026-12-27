#!/usr/bin/env node

// One-time move of jamaat_times from YYYY-MM-DD documents to yearless MM-DD.
//
//   node scripts/migrateJamaatYearless.js --project <id> --backup <file> --copy-savar [--live]
//   node scripts/migrateJamaatYearless.js --project <id> --backup <file> --delete-demo [--live]
//
// Dry run unless --live is given. Every run writes a fresh backup first and
// refuses to overwrite an existing backup file.

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const SOURCE_CITY = 'savar_cantt';
const SOURCE_YEAR = '2026';
const DEMO_CITIES = [
  'barishal_cantt',
  'bogra_cantt',
  'chittagong_cantt',
  'dhaka_cantt',
  'ghatail_cantt',
  'jashore_cantt',
  'kumilla_cantt',
  'ramu_cantt',
  'rangpur_cantt',
  'sylhet_cantt',
];
const DATED_ID = /^\d{4}-\d{2}-\d{2}$/;
const BATCH_SIZE = 400;

function parseArgs(argv) {
  const args = { live: false, copySavar: false, deleteDemo: false };
  for (let i = 2; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--live') args.live = true;
    else if (arg === '--dry-run') args.live = false;
    else if (arg === '--copy-savar') args.copySavar = true;
    else if (arg === '--delete-demo') args.deleteDemo = true;
    else if (arg === '--project') args.project = argv[++i];
    else if (arg === '--backup') args.backup = argv[++i];
    else throw new Error(`Unknown arg: ${arg}`);
  }
  if (!args.project || !args.backup) {
    throw new Error('--project and --backup are required');
  }
  if (args.copySavar === args.deleteDemo) {
    throw new Error('Choose exactly one of --copy-savar and --delete-demo');
  }
  return args;
}

async function readCity(db, city) {
  const snap = await db.collection(`jamaat_times/${city}/daily_times`).get();
  return snap.docs;
}

async function commitInBatches(db, items, apply) {
  for (let i = 0; i < items.length; i += BATCH_SIZE) {
    const batch = db.batch();
    items.slice(i, i + BATCH_SIZE).forEach((item) => apply(batch, item));
    await batch.commit();
  }
}

async function copySavar(db, docs, live) {
  const source = docs.filter((doc) => doc.id.startsWith(`${SOURCE_YEAR}-`));
  if (source.length !== 365) {
    throw new Error(`Expected 365 ${SOURCE_YEAR} records, found ${source.length}`);
  }
  const existing = new Set(docs.map((doc) => doc.id));
  const pending = source.filter((doc) => !existing.has(doc.id.slice(5)));
  console.log(
    `${SOURCE_CITY}: ${pending.length} to create, ` +
      `${source.length - pending.length} day records already exist`,
  );
  if (!live) return;

  const col = db.collection(`jamaat_times/${SOURCE_CITY}/daily_times`);
  // create(), not set(): never overwrite a timetable uploaded in the meantime.
  await commitInBatches(db, pending, (batch, doc) => {
    const dayKey = doc.id.slice(5);
    batch.create(col.doc(dayKey), { ...doc.data(), date: dayKey });
  });

  const after = new Map((await readCity(db, SOURCE_CITY)).map((d) => [d.id, d]));
  const canonical = (times) => JSON.stringify(Object.entries(times ?? {}).sort());
  const wrong = pending.filter(
    (doc) =>
      canonical(after.get(doc.id.slice(5))?.data().times) !==
      canonical(doc.data().times),
  );
  if (wrong.length > 0) {
    throw new Error(`Verification failed for: ${wrong.map((d) => d.id).join(', ')}`);
  }
  console.log(`Verified ${pending.length} new day records against ${SOURCE_YEAR}`);
}

async function deleteDemo(db, docsByCity, live) {
  let total = 0;
  for (const city of DEMO_CITIES) {
    const docs = docsByCity.get(city) ?? [];
    const dated = docs.filter((doc) => DATED_ID.test(doc.id));
    total += dated.length;
    console.log(`${city}: ${dated.length} to delete, ${docs.length - dated.length} kept`);
    if (live) {
      // Skip a record that changed since the backup rather than lose the change.
      await commitInBatches(db, dated, (batch, doc) =>
        batch.delete(doc.ref, { lastUpdateTime: doc.updateTime }),
      );
      const left = (await readCity(db, city)).filter((d) => DATED_ID.test(d.id));
      if (left.length > 0) throw new Error(`${city}: ${left.length} records remain`);
    }
  }
  console.log(`Total: ${total}`);
}

async function main() {
  const args = parseArgs(process.argv);
  admin.initializeApp({ projectId: args.project });
  const db = admin.firestore();

  const cities = [SOURCE_CITY, ...DEMO_CITIES];
  const docsByCity = new Map(
    await Promise.all(cities.map(async (city) => [city, await readCity(db, city)])),
  );
  const backup = Object.fromEntries(
    [...docsByCity].map(([city, docs]) => [
      city,
      Object.fromEntries(docs.map((doc) => [doc.id, doc.data()])),
    ]),
  );
  fs.writeFileSync(args.backup, JSON.stringify(backup, null, 1), { flag: 'wx' });
  const count = [...docsByCity.values()].reduce((sum, docs) => sum + docs.length, 0);
  console.log(`Backed up ${count} records to ${path.resolve(args.backup)}`);
  console.log(args.live ? 'LIVE' : 'DRY RUN');

  if (args.copySavar) await copySavar(db, docsByCity.get(SOURCE_CITY), args.live);
  if (args.deleteDemo) await deleteDemo(db, docsByCity, args.live);
}

main().catch((err) => {
  console.error(err.message);
  process.exit(1);
});

import assert from 'node:assert/strict';

const authBase = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1';
const firestoreBase =
  'http://127.0.0.1:8080/v1/projects/kir-staff-attendance/databases/(default)';
const apiKey = 'fake-api-key';

const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Asia/Kolkata',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
}).format(new Date());

async function signIn(email, password) {
  const response = await fetch(
    `${authBase}/accounts:signInWithPassword?key=${apiKey}`,
    {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  const body = await response.json();
  if (!response.ok) {
    throw new Error(`Sign-in failed: ${JSON.stringify(body)}`);
  }
  return body;
}

async function signUp(email, password) {
  const response = await fetch(`${authBase}/accounts:signUp?key=${apiKey}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  const body = await response.json();
  if (!response.ok) {
    throw new Error(`Sign-up failed: ${JSON.stringify(body)}`);
  }
  return body;
}

async function getDoc(path, token) {
  return fetch(`${firestoreBase}/documents/${path}`, {
    headers: { authorization: `Bearer ${token}` },
  });
}

async function commit(writes, token) {
  return fetch(`${firestoreBase}/documents:commit`, {
    method: 'POST',
    headers: {
      authorization: `Bearer ${token}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify({ writes }),
  });
}

const firestoreDocs =
  'projects/kir-staff-attendance/databases/(default)/documents';

function profileWrite(uid, empId, name) {
  return {
    update: {
      name: `${firestoreDocs}/staff/${uid}`,
      fields: {
        uid: { stringValue: uid },
        empId: { stringValue: empId },
        name: { stringValue: name },
        designation: { stringValue: 'Staff' },
        phone: { stringValue: '' },
        role: { stringValue: 'staff' },
        active: { booleanValue: true },
        mustChangePassword: { booleanValue: false },
        source: { stringValue: 'self' },
      },
    },
  };
}

function empIdWrite(uid, empId) {
  return {
    update: {
      name: `${firestoreDocs}/empIds/${empId}`,
      fields: {
        empId: { stringValue: empId },
        uid: { stringValue: uid },
      },
    },
  };
}

function attendanceWrite(
  uid,
  {
    date = today,
    status,
    station,
    withMarkedAt,
    empId = 'KIR001',
    staffName = 'Rahul Kumar',
  },
) {
  const docId = `${date}_${uid}`;
  const fields = {
    uid: { stringValue: uid },
    phone: { stringValue: '+919000000001' },
    empId: { stringValue: empId },
    staffName: { stringValue: staffName },
    date: { stringValue: date },
    status: { stringValue: status },
    source: { stringValue: 'self' },
  };

  if (station !== undefined) {
    fields.station = station
      ? { stringValue: station }
      : { nullValue: 'NULL_VALUE' };
  }

  const transforms = [
    { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
  ];
  if (withMarkedAt) {
    transforms.push({
      fieldPath: 'markedAt',
      setToServerValue: 'REQUEST_TIME',
    });
  }

  return {
    update: {
      name: `projects/kir-staff-attendance/databases/(default)/documents/attendance/${docId}`,
      fields,
    },
    updateTransforms: transforms,
  };
}

async function main() {
  console.log(`Smoke testing emulator data for ${today}`);

  const session = await signIn('kir001@staff.kir.example', 'Kir@12345');
  assert.ok(session.idToken, 'Expected an ID token');
  assert.ok(session.localId, 'Expected a local user id');
  console.log('PASS  password sign-in');

  const ownProfile = await getDoc(`staff/${session.localId}`, session.idToken);
  assert.equal(ownProfile.status, 200, 'Own staff profile should be readable');
  console.log('PASS  read own staff profile');

  const otherProfile = await getDoc(
    'staff/someone-elses-uid',
    session.idToken,
  );
  assert.equal(otherProfile.status, 403, 'Other staff profiles must be denied');
  console.log('PASS  other staff profile blocked');

  const missingStation = await commit(
    [
      attendanceWrite(session.localId, {
        date: '2099-01-01',
        status: 'on_duty',
        station: null,
        withMarkedAt: true,
      }),
    ],
    session.idToken,
  );
  assert.equal(
    missingStation.status,
    403,
    'On duty without a working station must be denied',
  );
  console.log('PASS  on duty without station blocked');

  const create = await commit(
    [
      attendanceWrite(session.localId, {
        status: 'on_duty',
        station: 'Main gate',
        withMarkedAt: true,
      }),
    ],
    session.idToken,
  );
  const createBody = await create.text();
  assert.equal(create.status, 200, `Attendance create failed: ${createBody}`);
  console.log('PASS  create today attendance');

  const update = await commit(
    [
      attendanceWrite(session.localId, {
        status: 'rest',
        station: null,
        withMarkedAt: false,
      }),
    ],
    session.idToken,
  );
  const updateBody = await update.text();
  assert.equal(update.status, 200, `Attendance update failed: ${updateBody}`);
  console.log('PASS  update today attendance');

  const readAttendance = await getDoc(
    `attendance/${today}_${session.localId}`,
    session.idToken,
  );
  assert.equal(readAttendance.status, 200, 'Own attendance should be readable');
  console.log('PASS  read own attendance');

  // A day that has not been marked yet must be readable as "not found".
  // Otherwise the home screen shows a spinner forever on a fresh day.
  const unmarkedAttendance = await getDoc(
    `attendance/2099-01-03_${session.localId}`,
    session.idToken,
  );
  assert.equal(
    unmarkedAttendance.status,
    404,
    'An unmarked own day must return not-found, not permission-denied',
  );
  console.log('PASS  unmarked own day readable as not found');

  const otherAttendance = await getDoc(
    `attendance/${today}_someone-else`,
    session.idToken,
  );
  assert.equal(
    otherAttendance.status,
    403,
    'Other staff attendance must be denied',
  );
  console.log('PASS  other attendance blocked');

  const suffix = Math.random().toString(36).slice(2, 8).toUpperCase();
  const selfEmpId = `T${suffix}`;
  const selfEmail = `${selfEmpId.toLowerCase()}@staff.kir.example`;
  const selfPassword = 'Test@12345';

  const selfSession = await signUp(selfEmail, selfPassword);
  console.log('PASS  self sign-up');

  const unpairedProfile = await commit(
    [profileWrite(selfSession.localId, selfEmpId, 'Test User')],
    selfSession.idToken,
  );
  assert.equal(
    unpairedProfile.status,
    403,
    'A profile without an employee-id reservation must be denied',
  );
  console.log('PASS  profile without employee-id reservation blocked');

  const registration = await commit(
    [
      profileWrite(selfSession.localId, selfEmpId, 'Test User'),
      empIdWrite(selfSession.localId, selfEmpId),
    ],
    selfSession.idToken,
  );
  const registrationBody = await registration.text();
  assert.equal(
    registration.status,
    200,
    `Self-registration failed: ${registrationBody}`,
  );
  console.log('PASS  self-registration profile + employee-id reservation');

  const selfProfile = await getDoc(
    `staff/${selfSession.localId}`,
    selfSession.idToken,
  );
  assert.equal(selfProfile.status, 200, 'Own profile should be readable');
  console.log('PASS  read self-registered profile');

  const selfAttendance = await commit(
    [
      attendanceWrite(selfSession.localId, {
        status: 'on_duty',
        station: 'Main gate',
        withMarkedAt: true,
        empId: selfEmpId,
        staffName: 'Test User',
      }),
    ],
    selfSession.idToken,
  );
  const selfAttendanceBody = await selfAttendance.text();
  assert.equal(
    selfAttendance.status,
    200,
    `Self-registered attendance failed: ${selfAttendanceBody}`,
  );
  console.log('PASS  self-registered user can mark attendance');

  const duplicateSession = await signUp(
    `duplicate-${suffix.toLowerCase()}@staff.kir.example`,
    selfPassword,
  );
  const duplicateRegistration = await commit(
    [
      profileWrite(duplicateSession.localId, selfEmpId, 'Duplicate User'),
      empIdWrite(duplicateSession.localId, selfEmpId),
    ],
    duplicateSession.idToken,
  );
  assert.equal(
    duplicateRegistration.status,
    403,
    'A taken employee id must be denied',
  );
  console.log('PASS  duplicate employee-id blocked');

  console.log('\nAll smoke tests passed.');
}

main().catch((error) => {
  console.error('\nSMOKE TEST FAILED');
  console.error(error);
  process.exit(1);
});

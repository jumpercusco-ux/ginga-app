#!/usr/bin/env node
'use strict';

/**
 * scripts/set_staging_teacher_password.js
 *
 * Establece de forma segura una nueva contraseña para el usuario existente
 * `prof_staging@ginga.test` usando Firebase Admin SDK exclusivamente sobre
 * `ginga-capoeira-staging`, mediante entrada oculta en terminal (sin guardar
 * ni exponer la contraseña en código, Git, archivos o historial de shell).
 *
 * Conserva intactos UID, Custom Claims y perfil en Firestore.
 *
 * Uso:
 *   node scripts/set_staging_teacher_password.js
 *   node scripts/set_staging_teacher_password.js --verify-only
 */

const assert = require('assert');
const https = require('https');
const { execFileSync } = require('child_process');
const admin = require('../functions/node_modules/firebase-admin');

const TARGET_PROJECT_ID = String(
  process.env.STAGING_PROJECT_ID || 'ginga-capoeira-staging'
).trim();
const TARGET_EMAIL = 'prof_staging@ginga.test';
const EXPECTED_UID = 'prof_staging';
const PREFERRED_ACCOUNT = 'capoeirafiuapp@gmail.com';
const STAGING_WEB_APP_ID = '1:113866371476:web:239b2c3296e1e19af65f81';

if (!TARGET_PROJECT_ID || TARGET_PROJECT_ID === 'capoeirafiu-ea8ljo') {
  console.error('BLOQUEADO: prohibido ejecutar contra producción (capoeirafiu-ea8ljo).');
  process.exit(1);
}
if (TARGET_PROJECT_ID !== 'ginga-capoeira-staging') {
  console.error(`BLOQUEADO: este script opera exclusivamente sobre ginga-capoeira-staging (recibido: ${TARGET_PROJECT_ID}).`);
  process.exit(1);
}

function getAccessToken() {
  const fromEnv = String(process.env.GCLOUD_ACCESS_TOKEN || '').trim();
  if (fromEnv) return fromEnv;
  return execFileSync(
    'gcloud',
    ['auth', 'print-access-token', `--account=${PREFERRED_ACCOUNT}`],
    { encoding: 'utf8' }
  ).trim();
}

function getStagingWebApiKey() {
  const fromEnv = String(process.env.STAGING_WEB_API_KEY || '').trim();
  if (fromEnv) return fromEnv;
  const sdkOut = execFileSync(
    'firebase',
    ['apps:sdkconfig', 'WEB', STAGING_WEB_APP_ID, '--project', TARGET_PROJECT_ID],
    { encoding: 'utf8' }
  );
  const match = sdkOut.match(/"apiKey"\s*:\s*"([^"]+)"/);
  if (!match || !match[1]) {
    throw new Error('No se pudo obtener la Web API Key pública de ginga-capoeira-staging en memoria.');
  }
  return match[1];
}

function patchIdentityToolkitQuotaHeader() {
  const origRequest = https.request;
  https.request = function patchedRequest(...args) {
    let opts = null;
    if (args[0] && typeof args[0] === 'object' && !(args[0] instanceof URL)) {
      opts = args[0];
    } else if (args[1] && typeof args[1] === 'object') {
      opts = args[1];
    }
    const host = String(opts?.hostname || opts?.host || (args[0] instanceof URL ? args[0].hostname : typeof args[0] === 'string' ? args[0] : ''));
    if (opts && host.includes('identitytoolkit.googleapis.com')) {
      opts.headers = opts.headers || {};
      if (!opts.headers['x-goog-user-project']) {
        opts.headers['x-goog-user-project'] = TARGET_PROJECT_ID;
      }
    }
    return origRequest.apply(this, args);
  };
}

function initStagingAdmin(token) {
  patchIdentityToolkitQuotaHeader();
  if (!admin.apps.length) {
    admin.initializeApp({
      projectId: TARGET_PROJECT_ID,
      credential: {
        getAccessToken: async () => ({
          access_token: token,
          expires_in: 3600,
        }),
      },
    });
  }
  return admin;
}

async function fetchFirestoreTeacherProfile(token, uid) {
  const url = `https://firestore.googleapis.com/v1/projects/${TARGET_PROJECT_ID}/databases/(default)/documents/users/${encodeURIComponent(uid)}`;
  const res = await fetch(url, {
    headers: {
      Authorization: `Bearer ${token}`,
      'x-goog-user-project': TARGET_PROJECT_ID,
    },
  });
  const body = await res.json();
  if (!res.ok) {
    throw new Error(`No se pudo verificar perfil Firestore users/${uid} (${res.status}): ${JSON.stringify(body)}`);
  }
  const fields = body.fields || {};
  return {
    rol: fields.rol?.stringValue || '',
    nombre: fields.nombre?.stringValue || '',
    uid: fields.uid?.stringValue || uid,
  };
}

function readHiddenPassword(promptLabel) {
  return new Promise((resolve, reject) => {
    if (!process.stdin.isTTY) {
      reject(new Error('Se requiere una terminal interactiva (TTY) para lectura oculta de contraseña.'));
      return;
    }

    process.stdout.write(promptLabel);
    const stdin = process.stdin;
    const prevRaw = Boolean(stdin.isRaw);
    stdin.setRawMode(true);
    stdin.resume();
    stdin.setEncoding('utf8');

    let buffer = '';

    const cleanup = () => {
      stdin.removeListener('data', onData);
      try {
        stdin.setRawMode(prevRaw);
      } catch (_) {}
      stdin.pause();
    };

    const onData = (chunk) => {
      for (const ch of chunk) {
        if (ch === '\u0003') {
          cleanup();
          process.stdout.write('\n');
          reject(new Error('Operación cancelada por el usuario.'));
          return;
        }
        if (ch === '\r' || ch === '\n') {
          cleanup();
          process.stdout.write('\n');
          resolve(buffer);
          return;
        }
        if (ch === '\u007f' || ch === '\b') {
          if (buffer.length > 0) buffer = buffer.slice(0, -1);
          continue;
        }
        buffer += ch;
      }
    };

    stdin.on('data', onData);
  });
}

function decodeJwtClaims(jwt) {
  const parts = String(jwt || '').split('.');
  assert(parts.length >= 2, 'JWT inválido devuelto por Firebase Auth.');
  return JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
}

async function verifySignIn(apiKey, email, password) {
  const res = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${encodeURIComponent(apiKey)}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    }
  );
  const body = await res.json();
  if (!res.ok) {
    throw new Error(`Fallo verificación de login (${res.status}): ${JSON.stringify(body)}`);
  }
  const claims = decodeJwtClaims(body.idToken);
  assert.strictEqual(body.localId, EXPECTED_UID);
  assert.strictEqual(claims.profesor, true);
  assert.strictEqual(claims.instructor, true);
  assert.strictEqual(claims.rol, 'profesor');
  assert.notStrictEqual(claims.admin, true);
  return { uid: body.localId, email: body.email, claimsVerified: true };
}

async function main() {
  const verifyOnly = process.argv.includes('--verify-only');
  const token = getAccessToken();
  if (!token) {
    throw new Error(
      `No se pudo obtener token OAuth de ${PREFERRED_ACCOUNT}. Ejecuta 'gcloud auth login ${PREFERRED_ACCOUNT}'.`
    );
  }
  const firebaseAdmin = initStagingAdmin(token);
  const auth = firebaseAdmin.auth();

  const existingUser = await auth.getUserByEmail(TARGET_EMAIL);
  assert.strictEqual(existingUser.uid, EXPECTED_UID, `UID inesperado: ${existingUser.uid}`);
  const claimsBefore = existingUser.customClaims || {};
  assert.strictEqual(claimsBefore.profesor, true, 'El usuario debe tener claim profesor=true');
  assert.strictEqual(claimsBefore.instructor, true, 'El usuario debe tener claim instructor=true');
  assert.strictEqual(claimsBefore.rol, 'profesor', 'El usuario debe tener claim rol=profesor');

  const profileData = await fetchFirestoreTeacherProfile(token, existingUser.uid);
  assert.strictEqual(profileData.rol, 'profesor');

  console.log(`✔ Usuario localizado vía Firebase Admin SDK en ${TARGET_PROJECT_ID}: ${TARGET_EMAIL} (UID: ${existingUser.uid})`);
  console.log(`✔ Custom Claims actuales: ${JSON.stringify(claimsBefore)}`);
  console.log(`✔ Perfil Firestore intacto: rol=${profileData.rol}, nombre=${profileData.nombre}`);

  if (verifyOnly) {
    console.log('✔ Modo --verify-only completado sin modificaciones.');
    process.exit(0);
  }

  let p1 = await readHiddenPassword(`Nueva contraseña para ${TARGET_EMAIL} (mínimo 8 caracteres, entrada oculta): `);
  if (p1.length < 8) {
    throw new Error('La contraseña debe tener al menos 8 caracteres.');
  }
  let p2 = await readHiddenPassword('Confirma la nueva contraseña (entrada oculta): ');
  if (p1 !== p2) {
    p1 = '';
    p2 = '';
    throw new Error('Las contraseñas no coinciden. No se aplicaron cambios.');
  }
  p2 = '';

  const updated = await auth.updateUser(existingUser.uid, {
    password: p1,
    disabled: false,
    emailVerified: true,
  });

  assert.strictEqual(updated.uid, existingUser.uid, 'El UID cambió inesperadamente');
  assert.deepStrictEqual(updated.customClaims || {}, claimsBefore, 'Los Custom Claims cambiaron inesperadamente');

  const apiKey = getStagingWebApiKey();
  const loginCheck = await verifySignIn(apiKey, TARGET_EMAIL, p1);
  p1 = '';

  const profileAfter = await fetchFirestoreTeacherProfile(token, existingUser.uid);
  assert.strictEqual(profileAfter.rol, 'profesor');

  console.log(`✔ Contraseña actualizada vía Firebase Admin SDK sin recrear el usuario.`);
  console.log(`✔ UID (${loginCheck.uid}), Custom Claims y perfil Firestore conservados intactos.`);
  console.log(`✔ Acceso verificado contra Firebase Auth de ${TARGET_PROJECT_ID}.`);
  console.log(`✔ Listo para iniciar sesión en https://${TARGET_PROJECT_ID}.web.app con ${TARGET_EMAIL}.`);
  process.exit(0);
}

main().catch((err) => {
  console.error('❌ Error:', err.message);
  process.exit(1);
});

import { createHash, sign } from 'node:crypto';
import { readFile } from 'node:fs/promises';

// Exchange the service account assertion directly without impersonation privileges.
async function token() {
  if (!process.env.PLAY_ACCOUNT) throw Error('Missing Google Play service account');
  let account;
  try { account = JSON.parse(process.env.PLAY_ACCOUNT); }
  catch { throw Error('Invalid Google Play service account JSON'); }
  const endpoint = 'https://oauth2.googleapis.com/token';
  const now = Math.floor(Date.now() / 1000);
  const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');
  const claims = {
    iss: account.client_email, scope: 'https://www.googleapis.com/auth/androidpublisher',
    aud: endpoint, iat: now, exp: now + 3600,
  };
  const message = encode({alg: 'RS256', typ: 'JWT'}) + '.' + encode(claims);
  const signature = sign('RSA-SHA256', Buffer.from(message), account.private_key);
  const response = await fetch(endpoint, {
    method: 'POST', redirect: 'error',
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: message + '.' + signature.toString('base64url'),
    }),
  });
  if (!response.ok) throw Error('Google Play authentication failed: HTTP ' + response.status);
  return (await response.json()).access_token;
}

const accessToken = await token();
async function request(method, path, data) {
  const binary = Buffer.isBuffer(data);
  const response = await fetch('https://androidpublisher.googleapis.com' + path, {
    method, redirect: 'error',
    headers: {
      Authorization: 'Bearer ' + accessToken,
      'Content-Type': binary ? 'application/octet-stream' : 'application/json',
    },
    body: binary ? data : JSON.stringify(data),
  });
  if (!response.ok) throw Error('Play ' + method + ' ' + path + ' HTTP ' + response.status);
  return method === 'DELETE' ? null : response.json();
}

async function verifyRelease(version) {
  const path = '/androidpublisher/v3/applications/dev.kakumine.rateumi/tracks/internal/releases';
  for (let attempt = 0; attempt < 18; attempt++) {
    if (attempt) await new Promise(resolve => setTimeout(resolve, 10000));
    const { releases = [] } = await request('GET', path);
    const release = releases.find(r => r.track === 'internal' &&
      r.activeArtifacts?.some(a => String(a.versionCode) === version));
    if (!release) continue;
    const state = release.releaseLifecycleState;
    console.log('Internal version ' + version + ': ' + state);
    if (state === 'RELEASE_LIFECYCLE_STATE_PUBLISHED') return;
    if (state === 'RELEASE_LIFECYCLE_STATE_NOT_APPROVED') break;
  }
  throw Error('Play has not confirmed internal availability. Inspect the track before retrying.');
}

async function publish() {
  const version = process.env.VERSION_CODE;
  const draft = process.env.PLAY_DRAFT?.trim().toLowerCase();
  if (!['true', 'false'].includes(draft)) throw Error('Set PLAY_DRAFT to true or false');
  const status = draft === 'true' ? 'draft' : 'completed';
  const note = await readFile('android/test-notes.txt', 'utf8').catch(error => {
    if (error.code !== 'ENOENT') throw error;
    return '';
  });
  const text = note.trim() || 'RateUmi internal build ' + version + '.';
  if (text.length > 500) throw Error('Android test notes must fit in 500 characters.');
  const edits = '/androidpublisher/v3/applications/dev.kakumine.rateumi/edits';
  const edit = edits + '/' + (await request('POST', edits, {})).id;
  const track = edit + '/tracks/internal';
  let committed = false;
  try {
    const { releases = [] } = await request('GET', track);
    for (const release of releases) {
      const codes = (release.versionCodes ?? []).map(String);
      if (codes.some(code => Number(code) > Number(version))) {
        throw Error('A newer internal build exists. Use a higher versionCode.');
      }
      if (codes.includes(version) && [status, 'completed'].includes(release.status)) {
        console.log('Already on the internal track: ' + version + ' (' + release.status + ').');
        if (release.status === 'completed') await verifyRelease(version);
        return;
      }
    }

    // A track update replaces the release list. Never overwrite a pending edit or
    // replace a live version with a draft.
    if (releases.some(r => r.status !== 'completed') || (status === 'draft' && releases.length)) {
      throw Error('Resolve the existing Play release in Console before changing this track.');
    }
    // The first rollout belongs in Play Console. Automate subsequent internal updates only.
    if (status === 'completed' && !releases.some(r => r.status === 'completed')) {
      throw Error('Complete the first internal release in Play Console or set PLAY_DRAFT=true.');
    }
    // Never promote a different bundle just because its versionCode matches.
    const data = await readFile('android/app/build/outputs/RateUmi.aab');
    const { bundles = [] } = await request('GET', edit + '/bundles');
    const existing = bundles.find(b => String(b.versionCode) === version);
    if (!existing) {
      const uploaded = await request('POST', '/upload' + edit + '/bundles?uploadType=media', data);
      if (String(uploaded.versionCode) !== version) throw Error('Unexpected bundle versionCode');
    } else if (existing.sha256 !== createHash('sha256').update(data).digest('hex')) {
      throw Error('Version already used. Finish the draft in Play Console or bump versionCode.');
    }

    await request('PUT', track, {
      track: 'internal',
      releases: [{ versionCodes: [version], status, releaseNotes: [{ language: 'en-US', text }] }],
    });
    // Google rejects changesNotSentForReview on ordinary internal updates.
    // Never cancel an existing review or retry a rejected edit automatically.
    await request('POST', edit + ':commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW');
    committed = true;
    if (status === 'completed') await verifyRelease(version);
    console.log('Committed internal version ' + version + ' (' + status + ').');
  } finally {
    if (!committed) await request('DELETE', edit).catch(() => console.warn('Unused edit will expire.'));
  }
}

await publish();

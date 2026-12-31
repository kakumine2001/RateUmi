// Uses only Node's standard library on the Xcode runner. No private key on disk.
import { sign } from 'node:crypto';
import { appendFileSync } from 'node:fs';
import { setTimeout as sleep } from 'node:timers/promises';

const { ASC_APP_ID: app, ASC_INTERNAL_GROUP_ID: group, APPSTORE_API_KEY_ID: kid,
  APPSTORE_API_ISSUER_ID: iss, APPSTORE_API_KEY_P8_B64: pem, APPLE_TEAM_ID: team,
  APP_VERSION: version, BUILD_NUMBER: number, NOTES_B64: notes } = process.env;
if (!/^\d+$/.test(app) || !/^[a-f\d-]{36}$/i.test(group) || !/^[A-Z\d]{10}$/.test(team)
    || !/^[A-Z\d]{10}$/.test(kid) || !/^[a-f\d-]{36}$/i.test(iss) || !pem) {
  throw Error('Check the ios-internal environment variables and signing secrets.');
}

const host = 'https://api.appstoreconnect.apple.com';
const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');

async function request(path, method = 'GET', data) {
  const url = new URL(path, host + '/v1/');
  if (url.origin !== host) throw Error('Unexpected App Store Connect link');
  const iat = Math.floor(Date.now() / 1000);
  const token = encode({ alg: 'ES256', kid, typ: 'JWT' }) + '.' +
    encode({ iss, iat, exp: iat + 600, aud: 'appstoreconnect-v1' });
  const signature = sign('sha256', Buffer.from(token), {
    key: Buffer.from(pem, 'base64'), dsaEncoding: 'ieee-p1363'
  }).toString('base64url');
  for (let attempt = 0; ; attempt++) {
    const response = await fetch(url, {
      method, redirect: 'error', signal: AbortSignal.timeout(45000),
      headers: { Authorization: 'Bearer ' + token + '.' + signature, 'Content-Type': 'application/json' },
      body: data ? JSON.stringify({ data }) : undefined
    });
    if (response.ok) return response.status === 204 ? null : response.json();
    if (method === 'GET' && attempt < 3 && (response.status === 429 || response.status >= 500)) {
      await sleep(5000 * (attempt + 1));
      continue;
    }
    const { errors = [] } = await response.json().catch(() => ({}));
    throw Error(method + ' ' + url.pathname + ' HTTP ' + response.status + ' ' +
      errors.map(e => e.code).join(', '));
  }
}

async function list(path) {
  const result = [];
  while (path) {
    const page = await request(path);
    result.push(...page.data);
    path = page.links?.next;
  }
  return result;
}

async function allocate() {
  const { data } = await request('apps/' + app);
  if (data.attributes.bundleId !== 'dev.kakumine.rateumi') throw Error('Wrong app');
  const groups = await list('apps/' + app + '/betaGroups?limit=200');
  if (!groups.some(g => g.id === group && g.attributes.isInternalGroup === true)) {
    throw Error('The target must be a RateUmi internal TestFlight group');
  }
  if (groups.some(g => g.id !== group && g.attributes.hasAccessToAllBuilds)) {
    throw Error('Another TestFlight group has automatic access. Check the intended audience.');
  }
  // Include processing uploads and builds that outlive upload records.
  const uploads = await list('apps/' + app + '/buildUploads?limit=200');
  const builds = await list('builds?filter[app]=' + app + '&limit=200');
  const values = [...uploads.map(u => u.attributes.cfBundleVersion), ...builds.map(b => b.attributes.version)];
  if (values.some(v => !/^\d{1,9}$/.test(v))) throw Error('Expected integer build numbers');
  const next = Math.max(1, ...values.map(Number)) + 1;
  console.log('RateUmi build ' + next);
  appendFileSync(process.env.GITHUB_ENV, 'BUILD_NUMBER=' + next + '\n');
}

async function waitFor(label, read) {
  const end = Date.now() + 20 * 60_000;
  do {
    const result = await read();
    if (result) return result;
    console.log('Waiting for ' + label);
    await sleep(20_000);
  } while (Date.now() < end);
  throw Error('Timed out waiting for ' + label);
}

async function distribute() {
  if (!/^\d+$/.test(number) || !/^\d+(\.\d+){0,2}$/.test(version) || !notes) throw Error('Missing build details');
  const build = await waitFor('Apple validation', async () => {
    const [b] = await list('builds?filter[app]=' + app + '&filter[preReleaseVersion.version]=' + version +
      '&filter[preReleaseVersion.platform]=IOS&filter[version]=' + number);
    if (!b) {
      const uploads = await list('apps/' + app + '/buildUploads?filter[cfBundleVersion]=' + number);
      if (uploads.some(u => u.attributes.state?.state === 'FAILED')) throw Error('Apple rejected the uploaded binary');
      return;
    }
    if (b.attributes.processingState === 'PROCESSING') return;
    if (b.attributes.processingState !== 'VALID' || b.attributes.expired) throw Error('Invalid or expired build');
    return b;
  });
  const { id } = build;
  const path = 'builds/' + id;
  // RateUmi only uses system HTTPS. Revisit this and the Info.plist flag if encryption changes.
  if (build.attributes.usesNonExemptEncryption === true) throw Error('Export compliance review required');
  if (build.attributes.usesNonExemptEncryption == null) {
    await request(path, 'PATCH', { type: 'builds', id, attributes: { usesNonExemptEncryption: false } });
  }
  const locale = 'en-US';
  const whatsNew = Buffer.from(notes, 'base64').toString().trim();
  const record = (await list(path + '/betaBuildLocalizations')).find(r => r.attributes.locale === locale);
  const type = 'betaBuildLocalizations';
  if (record) {
    await request(type + '/' + record.id, 'PATCH', { type, id: record.id, attributes: { whatsNew } });
  } else {
    await request(type, 'POST', { type, attributes: { locale, whatsNew },
      relationships: { build: { data: { type: 'builds', id } } } });
  }
  const members = 'betaGroups/' + group + '/relationships/builds';
  const assigned = async () => (await list(members + '?limit=200')).some(b => b.id === id);
  if (!await assigned()) await request(members, 'POST', [{ type: 'builds', id }]);
  await waitFor('internal testing', async () => {
    const { data } = await request(path + '/buildBetaDetail');
    return data.attributes.internalBuildState === 'IN_BETA_TESTING' && await assigned();
  });
  console.log('RateUmi ' + version + ' (' + number + ') is available for internal testing.');
}

if (process.argv[2] === 'next') await allocate();
else if (process.argv[2] === 'distribute') await distribute();
else throw Error('Expected next or distribute');

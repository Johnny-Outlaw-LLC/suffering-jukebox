// @suite Roku hearts
// @area Audio playback
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { loadTs, readRepoFile } from './_load.mjs';

const trackId = '8638188f-b010-4f7d-8ee5-60eacf4c1780';
const next = { NextResponse: { json: (body, init) => Response.json(body, init) } };

function fakeDb() {
  const rows = [
    { track_id: trackId, reaction: 'heart', user_id: 'someone-else' },
    { track_id: trackId, reaction: 'heart', user_id: 'listener' },
    { track_id: trackId, reaction: 'sad', user_id: 'listener' },
  ];
  const inserts = [];
  const from = (table) => {
    assert.equal(table, 'track_reactions');
    const filters = [];
    const query = {
      select: () => query,
      eq(column, value) { filters.push([column, value]); return query; },
      then(resolve) {
        const count = rows.filter(row => filters.every(([c, v]) => row[c] === v)).length;
        return Promise.resolve({ count, error: null }).then(resolve);
      },
      insert: async (row) => { inserts.push(row); rows.push(row); return { error: null }; },
    };
    return query;
  };
  return { sb: { schema: (name) => { assert.equal(name, 'jukebox'); return { from }; } }, inserts };
}

function loadRoute(state, sb) {
  return loadTs('src/app/api/roku/hearts/route.ts', {
    'next/server': next,
    'artist-rights': { isUuid: id => id === trackId },
    'carplay-library': {
      carKeyUser: async () => state.userId,
      carplayStoragePath: async () => state.path,
    },
    'sj-admin-auth': { JUKEBOX_SCHEMA: 'jukebox', createSjServiceClient: () => sb },
  });
}

const get = (id) => ({ nextUrl: new URL('https://example.test/api/roku/hearts?trackId=' + id) });
const post = (body) => ({ json: async () => body });

test('Roku reads the song’s total hearts and the listener’s own', async () => {
  const state = { userId: null, path: 'owner/song.mp3' };
  const { sb } = fakeDb();
  const hearts = loadRoute(state, sb);
  assert.equal((await hearts.GET(get(trackId))).status, 401);
  state.userId = 'listener';
  assert.equal((await hearts.GET(get('nope'))).status, 400);
  const response = await hearts.GET(get(trackId));
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { ok: true, hearts: 2, mine: 1 });
});

test('a Roku heart is one heart row for the signed-in account, on a song it can play', async () => {
  const state = { userId: null, path: null };
  const { sb, inserts } = fakeDb();
  const hearts = loadRoute(state, sb);
  const body = { trackId, deviceId: 'roku-abcdef123456', positionMs: 61234.4, userId: 'other-user' };
  assert.equal((await hearts.POST(post(body))).status, 401);
  state.userId = 'listener';
  // A missing or short device id no longer blocks the heart (it used to fail as "Invalid heart").
  assert.equal((await hearts.POST(post({ ...body, deviceId: 'roku-' }))).status, 404);
  assert.equal((await hearts.POST(post({ ...body, trackId: 'nope' }))).status, 400);
  assert.equal((await hearts.POST(post(body))).status, 404);
  assert.deepEqual(inserts, []);

  state.path = 'owner/song.mp3';
  const response = await hearts.POST(post(body));
  assert.equal(response.status, 200);
  assert.deepEqual(inserts, [{
    track_id: trackId, reaction: 'heart', user_id: 'listener', device_id: 'roku-abcdef123456', position_ms: 61234,
  }]);
  assert.deepEqual(await response.json(), { ok: true, hearts: 3, mine: 2 });
  assert.equal((await hearts.POST(post({ ...body, deviceId: 'roku-' }))).status, 200);
  assert.equal(inserts.at(-1).device_id, 'roku');
  // The Roku's FormatJson can lowercase keys; that was "Invalid track" on the TV.
  const lowered = { trackid: trackId, deviceid: 'roku-abcdef123456', positionms: 5000 };
  assert.equal((await hearts.POST(post(lowered))).status, 200);
  assert.deepEqual(inserts.at(-1), {
    track_id: trackId, reaction: 'heart', user_id: 'listener', device_id: 'roku-abcdef123456', position_ms: 5000,
  });

  await hearts.POST(post({ ...body, positionMs: null }));
  assert.equal(inserts.at(-1).position_ms, null);
});

test('Now Playing has a focusable heart with a counter between Skip and Shuffle', () => {
  const scene = readRepoFile('roku/channel/components/Jukebox.xml').replace(/\r\n/g, '\n');
  assert.match(scene, /<script type="text\/brightscript" uri="pkg:\/components\/RokuHearts\.brs" \/>/);
  for (const id of ['heartButton', 'heartIcon', 'heartCount', 'heartPulse']) assert.match(scene, new RegExp(`id="${id}"`));
  const player = readRepoFile('roku/channel/components/RokuPlayer.brs').replace(/\r\n/g, '\n');
  assert.match(player, /controls\.Push\(m\.skipNext\)\n\s+if m\.heartButton\.visible then controls\.Push\(m\.heartButton\)\n\s+controls\.Push\(m\.shuffleButton\)/);
  const hearts = readRepoFile('roku/channel/components/RokuHearts.brs').replace(/\r\n/g, '\n');
  assert.match(hearts, /path = "\/api\/roku\/hearts"/);
  assert.match(hearts, /track\.favorite = true/);
});

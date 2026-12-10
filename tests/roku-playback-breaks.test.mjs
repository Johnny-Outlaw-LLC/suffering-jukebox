// @suite Roku playback breaks
// @area Audio playback
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { loadTs } from './_load.mjs';

const trackId = '8638188f-b010-4f7d-8ee5-60eacf4c1780';
const next = { NextResponse: { json: (body, init) => Response.json(body, init) } };
const validId = { isUuid: id => id === trackId };

test('reads all of the signed-in listener’s active timed and permanent breaks', async () => {
  const active = new Date(Date.now() + 86_400_000).toISOString();
  const expired = new Date(Date.now() - 86_400_000).toISOString();
  const filters = [];
  const rows = Array.from({ length: 500 }, (_, i) => ({ track_id: 'expired-' + i, until: expired }));
  const query = {
    select: () => query,
    eq(column, value) {
      filters.push([column, value]);
      return query;
    },
    order: () => query,
    range: async (start, end) => ({
      data: [...rows, { track_id: 'active', until: active }, { track_id: 'permanent', until: null }].slice(start, end + 1),
    }),
    maybeSingle: async () => ({ data: { until: expired } }),
  };
  const sb = { schema: () => ({ from: () => query }) };
  const { rokuPlaybackBreaks, rokuTrackBreak } = loadTs('src/lib/roku-breaks.ts', {
    'sj-admin-auth': { JUKEBOX_SCHEMA: 'jukebox' },
  });
  assert.deepEqual([...await rokuPlaybackBreaks(sb, 'listener')], [
    ['active', Math.ceil(Date.parse(active) / 1000)], ['permanent', 0],
  ]);
  assert.equal(await rokuTrackBreak(sb, 'listener', trackId), null);
  assert.deepEqual(filters, [['user_id', 'listener'], ['user_id', 'listener'], ['user_id', 'listener'], ['track_id', trackId]]);
});

test('Roku writes breaks only for the authenticated account and for accessible catalog audio', async () => {
  let userId = null;
  let path = null;
  const writes = [];
  const sb = { schema: () => ({ rpc: async (name, args) => {
    assert.equal(name, 'set_roku_playback_break');
    writes.push(args);
    return { data: true };
  } }) };
  const breaks = loadTs('src/app/api/roku/breaks/route.ts', {
    'next/server': next,
    'artist-rights': validId,
    'carplay-library': {
      carKeyUser: async () => userId,
      carKeyAccount: async () => ({ email: 'listener@example.test' }),
      carplayStoragePath: async () => path,
    },
    'roku-breaks': { rokuPlaybackBreaks: async () => new Map([[trackId, 0]]) },
    'sj-admin-auth': { JUKEBOX_SCHEMA: 'jukebox', createSjServiceClient: () => sb },
  });
  const request = (scope, days) => ({
    json: async () => ({ trackId, scope, days, userId: 'other-user' }),
  });
  assert.equal((await breaks.GET({})).status, 401);
  assert.equal((await breaks.POST(request('song', 7))).status, 401);
  userId = 'listener';
  assert.equal((await breaks.POST(request('song', '7'))).status, 400);
  assert.equal((await breaks.POST(request('playlist', 7))).status, 400);
  assert.equal((await breaks.POST(request('song', 7))).status, 404);
  assert.deepEqual(writes, []);

  path = 'owner/audio.mp3';
  for (const [scope, days] of [['song', 7], ['album', 30], ['artist', 180]]) {
    const before = Date.now();
    const response = await breaks.POST(request(scope, days));
    assert.equal(response.status, 200);
    const { p_until, ...params } = writes.at(-1);
    assert.deepEqual(params, {
      p_user_id: 'listener', p_user_email: 'listener@example.test', p_track_id: trackId, p_scope: scope,
    });
    const duration = days * 86_400_000;
    assert.ok(Date.parse(p_until) >= before + duration);
    assert.ok(Date.parse(p_until) <= Date.now() + duration);
    assert.deepEqual(await response.json(), { ok: true, until: Math.ceil(Date.parse(p_until) / 1000) });
  }

  // Never play again: no end date, reported as until 0 (the GET convention for forever).
  assert.equal((await breaks.POST(request('song', 'forever'))).status, 400);
  for (const scope of ['song', 'album', 'artist']) {
    const response = await breaks.POST(request(scope, 'never'));
    assert.equal(response.status, 200);
    assert.deepEqual(writes.at(-1), {
      p_user_id: 'listener', p_user_email: 'listener@example.test', p_track_id: trackId, p_scope: scope, p_until: null,
    });
    assert.deepEqual(await response.json(), { ok: true, until: 0 });
  }
  // The Roku's FormatJson can lowercase keys; trackid must still be read.
  const lowered = await breaks.POST({ json: async () => ({ trackid: trackId, scope: 'album', days: 30 }) });
  assert.equal(lowered.status, 200);
  assert.equal(writes.at(-1).p_track_id, trackId);
  assert.equal(writes.at(-1).p_scope, 'album');
  assert.deepEqual(await (await breaks.GET({})).json(), { ok: true, breaks: { [trackId]: 0 } });
});

test('Roku queues cannot stream active breaks, and direct selection allows only timed breaks', async () => {
  let until = 2_000_000_000;
  let path = 'owner/song.mp3';
  let signed = 0;
  const stream = loadTs('src/app/api/sj-carplay-stream/route.ts', {
    'next/server': next,
    'artist-rights': validId,
    'b2-audio': {
      createB2DownloadUrl: async () => { signed++; return 'https://example.test/signed'; },
      sisterB2RedirectUrl: () => null,
    },
    'sj-admin-auth': { createSjServiceClient: () => ({}) },
    'carplay-library': {
      CARPLAY_URL_SECONDS: 3600,
      carKeyUser: async () => 'listener',
      carplayStoragePath: async () => path,
      rokuAudioFormat: () => 'mp3',
    },
    'jukebox-db': {},
    'lrc': {},
    'roku-breaks': { rokuTrackBreak: async () => until },
  });
  const get = flags => stream.GET({ nextUrl: new URL('https://example.test/?track_id=' + trackId + flags) });
  const blocked = await get('&device=roku');
  assert.equal(blocked.status, 409);
  assert.deepEqual(await blocked.json(), { ok: false, blocked: true, until });
  assert.equal(signed, 0);
  assert.equal((await get('&device=roku&manual=1')).status, 200);
  until = 0;
  assert.equal((await get('&device=roku&manual=1')).status, 409);
  assert.equal((await get('')).status, 200);
  path = null;
  assert.equal((await get('&device=roku')).status, 404);
  assert.equal(signed, 2);
});

// @suite Shared background audio
// @area Audio playback
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { loadTs } from './_load.mjs';

test('Background Play signs explicitly shared files and prefers the listener’s own recording', async () => {
  const rows = [
    { track_id: 'first', uploaded_by: 'owner', storage_path: 'owner/first/old.mp3' },
    { track_id: 'first', uploaded_by: 'listener', storage_path: 'listener/first/new.mp3' },
    { track_id: 'second', uploaded_by: 'owner', storage_path: 'owner/second/shared.mp3' },
    { track_id: 'third', uploaded_by: 'outsider', storage_path: 'outsider/third/private.mp3' },
    { track_id: 'fourth', uploaded_by: 'owner', storage_path: 'outsider/fourth/private.mp3' },
  ];
  const sb = {
    schema: () => ({
      from(table) {
        const query = {
          select: () => query,
          eq(column, value) {
            assert.equal(column, 'recipient_user_id');
            assert.equal(value, 'listener');
            return query;
          },
          order: () => query,
          in(column, values) {
            if (column === 'uploaded_by') assert.deepEqual([...values], ['listener', 'owner']);
            return query;
          },
          then(resolve) {
            const data = table === 'audio_library_shares' ? [{ owner_user_id: 'owner' }] : rows;
            return Promise.resolve({ data, error: null }).then(resolve);
          },
        };
        return query;
      },
    }),
  };
  const auth = { getAuthUser: async () => ({ id: 'listener' }), createSjServiceClient: () => sb, JUKEBOX_SCHEMA: 'jukebox' };
  const personalAudio = loadTs('src/lib/personal-audio.ts', { 'sj-admin-auth': auth });
  const signed = [];
  const route = loadTs('src/app/api/sj-audio/route.ts', {
    'next/server': { NextResponse: { json: (body, init) => Response.json(body, init) } },
    'artist-rights': { isUuid: () => true },
    'b2-audio': {
      isOwnedAudioKey: (path, owner, track) => path.startsWith(owner + '/' + track + '/'),
      createB2DownloadUrl: async path => {
        signed.push(path);
        return 'https://example.test/' + path;
      },
    },
    'sj-admin-auth': auth,
    'user-levels': {},
    'bg-entitlement': {},
    'personal-audio': personalAudio,
  });
  const response = await route.GET({ nextUrl: new URL('https://example.test/?track_ids=first,second,third,fourth') });
  assert.equal(response.status, 200);
  const data = await response.json();
  assert.deepEqual(data.tracks.map(({ trackId, uploadedBy }) => [trackId, uploadedBy]),
    [['first', 'listener'], ['second', 'owner']]);
  assert.deepEqual(signed, ['listener/first/new.mp3', 'owner/second/shared.mp3']);
});

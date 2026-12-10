// @suite Personal audio pagination
// @area Audio storage
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { loadTs } from './_load.mjs';

test('background availability and quota include uploads beyond the first 1,000 rows', async () => {
  const owner = 'listener';
  const rows = Array.from({ length: 1_001 }, (_, index) => ({
    id: String(index).padStart(4, '0'),
    track_id: `track-${index}`,
    file_bytes: '100',
  }));
  const sb = {
    schema: () => ({
      from(table) {
        let after = '';
        let size = 1_000;
        const query = {
          select: () => query,
          eq(column, value) {
            assert.equal(column, table === 'audio_library_shares' ? 'recipient_user_id' : 'uploaded_by');
            assert.equal(value, owner);
            return query;
          },
          order(column) {
            if (table === 'track_audio') assert.equal(column, 'id');
            return query;
          },
          gt(column, value) {
            assert.equal(column, 'id');
            after = value;
            return query;
          },
          limit(value) {
            size = value;
            return query;
          },
          in: () => query,
          then(resolve) {
            const data = table === 'track_audio' ? rows.filter(row => row.id > after).slice(0, size) : [];
            return Promise.resolve({ data, error: null }).then(resolve);
          },
        };
        return query;
      },
    }),
  };
  const auth = { JUKEBOX_SCHEMA: 'jukebox', createSjServiceClient: () => sb, getAuthUser: async () => ({ id: owner }) };
  const audio = loadTs('src/lib/personal-audio.ts', { 'sj-admin-auth': auth });
  const quota = loadTs('src/lib/bg-entitlement.ts', { 'sj-admin-auth': auth, 'personal-audio': audio, stripe: {} });
  assert.equal(await quota.recalcStorageUsed(sb, owner), 100_100);

  const route = loadTs('src/app/api/sj-bg-available/route.ts', {
    'next/server': { NextResponse: { json: (body, options) => Response.json(body, options) } },
    'sj-admin-auth': auth,
    'bg-audio-eligibility': { approvedArtistAudioTracks: async () => [], onDemandArtistAudioTracks: async () => [] },
    'artist-rights': { ARTIST_AGREEMENT_VERSION: 'current' },
    'personal-audio': audio,
  });
  const response = await route.GET({});
  assert.equal(response.status, 200);
  assert.deepEqual((await response.json()).trackIds, rows.map(row => row.track_id));
});

test('My Jukebox includes older saved tracks in libraries over 1,000 songs', async () => {
  const rows = Array.from({ length: 1_175 }, (_, index) => ({
    id: String(index),
    title: `Song ${index}`,
    catalog_track_id: `track-${index}`,
  }));
  const ranges = [];
  const orders = [];
  const query = {
    select: () => query,
    eq(column, value) {
      assert.equal(column, 'jukebox_id');
      assert.equal(value, 'library');
      return query;
    },
    order(column, options) {
      assert.equal(options.ascending, false);
      orders.push(column);
      return query;
    },
    async range(from, to) {
      ranges.push([from, to]);
      return { data: rows.slice(from, to + 1), error: null };
    },
  };
  const myJukebox = loadTs('src/lib/my-jukebox.ts', {
    'sj-admin-auth': { JUKEBOX_SCHEMA: 'jukebox' },
    'jukebox-db': {},
  });
  const items = await myJukebox.loadLibrary({ schema: () => ({ from: () => query }) }, 'library');
  assert.deepEqual(items.map(item => item.catalogTrackId), rows.map(row => row.catalog_track_id));
  assert.deepEqual(ranges, [[0, 499], [500, 999], [1000, 1499]]);
  assert.deepEqual(orders, ['created_at', 'id', 'created_at', 'id', 'created_at', 'id']);
});

// @suite Audio auto-advance keeps Now Playing honest
// @area Playback
// @covers taAdvanceBg / taOnAudioEnded refreshing title, art and lyrics; desktop overlay
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { loadHtmlFnsInScope } from './_load.mjs';

// An artist upload has no YouTube video. When it ended, the next song started
// on the audio element but nothing told the player, so the last song's title,
// cover and lyrics stayed up for the rest of the session.
function scope(overrides = {}) {
  const calls = [];
  const s = {
    calls,
    ytQueue: [
      { videoId: null, trackId: 't1', title: 'Ballad of Reverend War Character' },
      { videoId: null, trackId: 't2', title: 'Tennessee' },
    ],
    ytQueueIdx: 0,
    ytShuffle: false,
    ytRepeat: false,
    _ytPlayNext: null,
    _liveRoomListen: false,
    _taBgActive: true,
    _ytpLyricsOpen: true,
    ytPlayerEl: null,
    console,
    ytPlayNextIndex: () => -1,
    _taBgShuffleNextIdx: () => -1,
    taStopBg: () => calls.push('stop'),
    taPlayBgIdx: (i) => { s.ytQueueIdx = i; return true; },
    ytpUpdateLyrics: (id) => calls.push('lyrics:' + id),
    ytpOnTrackChange: (v, id) => calls.push('change:' + id),
    updateYTQueueUI: () => calls.push('queue'),
    taIsMobileDevice: () => true,
    taNativeBgPlugin: () => null,
    ytNextTrack: () => calls.push('ytNext'),
    ...overrides,
  };
  return s;
}

test('advancing on the audio element repaints Now Playing for the new song', () => {
  const s = scope();
  const { taAdvanceBg } = loadHtmlFnsInScope(['taAdvanceBg', 'taBgShowNowPlaying'], s);
  taAdvanceBg();
  assert.equal(s.ytQueueIdx, 1);
  assert.ok(s.calls.includes('change:t2'), 'ytpOnTrackChange ran for the new song');
  assert.ok(s.calls.includes('lyrics:t2'), 'lyrics moved to the new song');
});

test('a desktop page takes the normal next-track path when an upload ends', () => {
  const s = scope({ taIsMobileDevice: () => false });
  const { taOnAudioEnded } = loadHtmlFnsInScope(['taOnAudioEnded'], s);
  taOnAudioEnded();
  assert.deepEqual(s.calls, ['ytNext']);
});

test('a phone keeps the screen-off advance', () => {
  const s = scope();
  const { taOnAudioEnded } = loadHtmlFnsInScope(['taOnAudioEnded', 'taAdvanceBg', 'taBgShowNowPlaying'], s);
  taOnAudioEnded();
  assert.ok(!s.calls.includes('ytNext'));
  assert.ok(s.calls.includes('change:t2'));
});

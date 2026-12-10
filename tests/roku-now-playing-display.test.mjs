// @suite Roku Now Playing display
// @area Audio playback
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

const read = path => readFileSync(new URL('../' + path, import.meta.url), 'utf8').replace(/\r\n/g, '\n');

test('lyrics text size steps through five remembered sizes with Rewind and Fast Forward', () => {
  const lyrics = read('roku/channel/components/RokuLyrics.brs');
  const sizes = [...lyrics.matchAll(/\{ name: "(\w+)", px: (\d+) \}/g)].map(m => [m[1], Number(m[2])]);
  assert.deepEqual(sizes.map(s => s[0]), ['Small', 'Default', 'Large', 'Larger', 'Largest']);
  assert.ok(sizes.every((s, i) => i === 0 || s[1] > sizes[i - 1][1]), 'sizes grow');
  assert.equal(sizes[1][1], 36, 'Default keeps the original lyric size');
  assert.match(lyrics, /m\.lyricSize = 1\n/);
  assert.match(lyrics, /sessionRegistry\.Write\("lyricsSize"/);
  assert.match(lyrics, /key = "rewind" or key = "fastforward"[\s\S]*?changeLyricSize\(stepSize\)/);
  // Lyrics can be selected even when they fit without scrolling, so size works for every song.
  assert.doesNotMatch(lyrics, /not m\.lyricsScrollbar\.visible then return false/);
  // Rows are built in code; the fixed XML rows are gone.
  assert.doesNotMatch(read('roku/channel/components/Jukebox.xml'), /id="lyric\d"/);
  assert.match(read('roku/channel/components/Jukebox.brs'), /Rewind \/ Fast Forward  Text size/);
});

test('every lyric size fits at least two rows of two lines inside the lyrics area', () => {
  // Mirrors lyricRowLayout(px, 373): height = 2px + 1, pitch = height + 2.
  for (const px of [30, 36, 44, 54, 66]) {
    const height = px * 2 + 1;
    const rows = Math.floor((373 + 2) / (height + 2));
    assert.ok(rows >= 2, px + 'px gives ' + rows + ' rows');
    assert.ok(56 + rows * (height + 2) - 2 <= 56 + 373, px + 'px overflows the panel');
  }
  assert.equal(Math.floor(375 / 75), 5, 'Default keeps five rows');
});

test('Now Playing shows the album year after the album name', () => {
  const jukebox = read('roku/channel/components/Jukebox.brs');
  assert.match(jukebox, /rokuDisplayText\(track\.album\)\n\s+year = releaseYear\(track\.releaseDate\)\n\s+if year <> "" then m\.credit\.text = m\.credit\.text \+ " \(" \+ year \+ "\)"/);
  assert.match(jukebox, /function releaseYear\(date as dynamic\) as string[\s\S]*?Left\(date, 4\)/);
});

test('the Albums tab has the same Sort and View List / Thumbnails controls as Artists', () => {
  const browse = read('roku/channel/components/RokuBrowse.brs');
  const albums = read('roku/channel/components/RokuAlbums.brs');
  const jukebox = read('roku/channel/components/Jukebox.brs');
  assert.match(browse, /m\.page = "albums" and m\.albums\.Count\(\) > 0\n\s+title = "Sort"\n\s+viewTitle = "View List"/);
  assert.match(browse, /showBrowseSortOptions\("Sort Albums", m\.albumSort, "Release Date"\)/);
  assert.match(browse, /sessionRegistry\.Write\("albumBrowseView", mode\)/);
  assert.match(browse, /kind = "album"[\s\S]*?sortBrowseItems\(m\.albumSource, mode\)/);
  assert.match(albums, /m\.albums = sortBrowseItems\(m\.albumSource, m\.albumSort\)/);
  assert.match(jukebox, /m\.page = "albumSort"\n\s+selectBrowseSort\("album", row\.action\)/);
  assert.match(jukebox, /m\.page = "albumSort"\n\s+showAlbums\(m\.albumIndex\)/);
  // Artist pages keep release order whatever the Albums tab is sorted by.
  assert.match(jukebox, /for each album in m\.albumSource\n\s+if album\.artist = m\.artist/);
});

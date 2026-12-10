# Suffering Jukebox for Roku

This local Roku channel browses music by artist and album. Pick a song to play the rest of the album in order, choose **Play all** in an artist’s library, or choose **Shuffle all** from the home screen. Use the Roku remote’s Play/Pause, Rewind, and Fast Forward buttons for audio playback, previous track, and next track. Videos use Roku’s full-screen player.

The library opens on the **Artists** cover grid. Press **Up** from the first row of a grid or list to reach the on-screen options and navigation bar. Use **Left** and **Right** in the navigation bar to choose a section, **OK** to open it, and **Down** to return to browsing. Choose **Artists** in the bar to return from Playlists or Albums. In either album browser, choose **View Options** to switch between **Album Art** and **Details**. Roku remembers your choice.

On an artist page, select **View Options** to switch between **Albums** and **All Tracks**. Both views start with **Shuffle All** and **Play All**. Albums are listed by release date, oldest first, with undated albums at the end. **Play All** and **All Tracks** follow that order and keep the disc and track sequence within each album.

Use **Search** to find a song, artist, or album. Results update as you type on the on-screen keyboard. Press **Right** from its right edge to enter the results and **Left** to return to the keyboard. **Playlists** shows playable songs in their original order and hides lists with no playable songs. Open a playlist to choose **Shuffle All**, **Play All**, or a song.

On **Artists** and **Playlists**, use **Sort** for **Most Tracks**, **Favorites**, and **Most Recently Added**. Use **View List** or **View Thumbnails** beside it to switch views. Favorites ranks entries by the number of playable songs you’ve hearted. Recency uses the latest audio added for an artist or the playlist’s creation date.

In **Now Playing**, press **Down** to land on the **heart**, then press **OK** to send a heart to the song that's playing. Each press is one heart, the same as the heart button on the web player, and the number beside it is the song's total hearts. The heart fills in once you've hearted that song, and the song counts toward the **Favorites** sort. Hearts need the signed-in cloud library.

In **Now Playing**, press **Down**, then **Left**, and select **Skip Up Next** to remove the next song from the current queue while the current song keeps playing. Timed lyrics follow the song. To scroll the lyrics yourself, press **Right**, use **Up** and **Down**, then press **Left** to return to the playback controls. While the lyrics are selected, **Rewind** makes the text smaller and **Fast Forward** makes it larger (five sizes, remembered on that Roku). The album name is followed by its release year when the catalog has one. A **No timing available** badge appears on untimed lyrics. Press **Back** to browse while the song plays.

Press **Down** from **Now Playing**, then select **Shuffle On** or **Shuffle Off** to change the shuffle setting. The song you’re listening to keeps playing, and turning Shuffle off restores the original order of the remaining songs.

**Albums** works like **Artists**: **Sort** (Release Date, Most Tracks, Favorites, Most Recently Added) and **View List** / **View Thumbnails** sit above the grid, and both choices are remembered. Artist pages keep their albums in release order.

Select **Take a Break**, choose **Song**, **Album**, or **Artist**, then choose **7**, **30**, **90**, or **180 days**, or **Never Play Again**. Roku skips that music in queues and shuffle, and saves the break to the same account the web player uses. You can still select a song on a temporary break directly, as on the web; Never Play Again blocks it everywhere until you let it play again on the web.

## Stream your uploaded library

```bash
python3 build.py
```

Upload `dist/suffering-jukebox-roku.zip` in the Roku’s [Development Application Installer](https://developer.roku.com/dev/docs/developer-setup). Choose **Sign in with email** on the TV, share your Roku email or type your Suffering Jukebox email, then enter the four-digit code from your inbox. You can use your account password if you have one. The Roku keeps a revocable audio-library key across restarts and updates installed with **Replace with zip** and requests a fresh online stream each time you choose a track. Open **Account** from the library to refresh the library or sign out.

The web deployment needs the `/api/roku/sign-in` route and the `roku_email_sign_in` database migration. Sign-in email uses the same Resend configuration as playlist invitations. The Roku supports uploaded MP3, AAC, M4A, FLAC, and WAV files. A Roku has one development app slot. Suffering Jukebox can coexist with a Store-installed Shutterfield app.

## Optional local library

Use Python 3.10 or later on a machine the Roku can reach on the home network. Put each artist’s files directly inside an artist folder or inside album subfolders. The host reads titles, albums, and track numbers from media tags and falls back to filenames and folders. For artwork, put `cover.jpg`, `folder.jpg`, `cover.png`, or `folder.png` beside the media. The host supports MP3 audio and Roku-compatible MP4 video such as H.264 with AAC audio.

```bash
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python serve.py /path/to/library \
  --artist 'Silver Jews' --artist 'Purple Mountains' \
  --bind 10.0.0.139 --port 8743
```

Run these commands from `roku/`. On Windows, use `python` to create the environment and `.venv\Scripts\python.exe` to run it. Choose the host’s current home-network IPv4 address for `--bind`. The server indexes only the artist folders listed on the command line. Restart it after adding or retagging files.

### Run on the Beast

The library lives in `~/apps/suffering-jukebox-roku/library`. The Docker container mounts it read-only and accepts clients on the home subnet. From a folder containing this Dockerfile, `serve.py`, and `requirements.txt`, run:

```bash
docker build -t suffering-jukebox-roku .
docker run -d --name suffering-jukebox-roku --restart unless-stopped \
  --user "$(id -u):$(id -g)" \
  --publish 10.0.0.139:8743:8743 \
  --mount "type=bind,source=$HOME/apps/suffering-jukebox-roku/library,target=/library,readonly" \
  suffering-jukebox-roku /library --bind 0.0.0.0 --port 8743 \
  --client-network 10.0.0.0/24 --artist 'Silver Jews' --artist 'Purple Mountains'
```

Run `docker restart suffering-jukebox-roku` after changing the Beast’s library. The catalog is available at `http://10.0.0.139:8743/catalog.json` on the home network.

### Build for the local host

```bash
python3 build.py http://10.0.0.139:8743
```

If the music host’s address changes, rebuild the ZIP with the new address and reinstall it.

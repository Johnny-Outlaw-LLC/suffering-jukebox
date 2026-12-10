sub init()
    m.menu = m.top.FindNode("menu")
    m.libraryNav = m.top.FindNode("libraryNav")
    m.heading = m.top.FindNode("heading")
    m.context = m.top.FindNode("context")
    m.help = m.top.FindNode("help")
    m.browser = m.top.FindNode("browser")
    m.player = m.top.FindNode("player")
    m.song = m.top.FindNode("song")
    m.credit = m.top.FindNode("credit")
    m.art = m.top.FindNode("art")
    m.playback = m.top.FindNode("playback")
    m.audio = m.top.FindNode("audio")
    m.video = m.top.FindNode("video")
    m.tracks = []
    m.queue = []
    m.current = -1
    m.rows = []
    m.page = "loading"
    m.homeArtistIndex = 0
    m.libraryReady = false
    m.navIndex = 0
    m.navActions = []
    m.videoActive = false
    m.signInEmail = ""
    m.signInDigits = 4
    m.sessionRegistry = CreateObject("roRegistrySection", "SufferingJukebox")
    initAlbums()
    initMosaicGrid()
    initPlayer()
    initLyrics()
    m.menu.ObserveField("itemSelected", "selectRow")
    m.audio.ObserveField("state", "audioStateChanged")
    m.video.ObserveField("state", "videoStateChanged")
    m.top.SetFocus(true)
end sub

sub loadLibrary()
    if m.top.serverUrl = "" then return
    m.libraryReady = false
    if m.top.cloud and m.top.accessKey = ""
        showSignIn("Sign in with your email to stream your uploaded music.")
        return
    end if
    m.page = "loading"
    if m.current < 0 then m.loadingScreen.visible = true
    m.heading.text = "Music library"
    m.context.text = "Connecting…"
    m.help.text = ""
    m.menu.visible = false
    m.libraryNav.visible = false
    if m.top.cloud
        cloudRequest("catalog", "/api/sj-carplay-library?device=roku", "GET", invalid)
        return
    end if
    m.task = CreateObject("roSGNode", "CatalogTask")
    m.task.serverUrl = m.top.serverUrl
    m.task.path = "/catalog.json"
    m.task.ObserveField("result", "catalogLoaded")
    m.task.control = "run"
end sub

sub catalogLoaded()
    result = m.task.result
    if result.code <> 200 or result.data = invalid
        showRetry("Couldn’t reach the music library.")
        return
    end if
    catalog = result.data
    if catalog.version <> 1 or type(catalog.tracks) <> "roArray"
        showRetry("The server returned an unreadable library.")
        return
    end if

    m.tracks = []
    for each track in catalog.tracks
        if isPlayableTrack(track)
            if track.album = invalid then track.album = ""
            m.tracks.Push(track)
        end if
    end for
    rebuildAlbumIndex()

    if m.tracks.Count() = 0
        showRetry("No MP3s or videos are available on the music host.")
    else
        showHome(0)
    end if
end sub

function isPlayableTrack(track as dynamic) as boolean
    if type(track) <> "roAssociativeArray" then return false
    if track.title = invalid or track.title = "" or track.artist = invalid or track.artist = "" then return false
    if type(track.path) <> "roString" and type(track.path) <> "String" then return false
    if Left(track.path, 7) <> "/media/" then return false
    return track.format = "mp3" or track.format = "mp4"
end function

sub showRetry(message as string)
    m.page = "retry"
    showMenu("Music library", message, [{ title: "Try again" }], 0)
end sub

sub showArtist(focusIndex as integer)
    m.page = "artist"
    if m.artistMode = "tracks"
        showArtistTracks(focusIndex)
        return
    end if
    albums = [{ title: "Play all", action: "playArtist", artist: m.artist }]
    for each album in m.albums
        if album.artist = m.artist then albums.Push(album)
    end for
    showAlbumCollection(m.artist, albums, focusIndex)
end sub

sub showAlbum()
    m.page = "album"
    rows = []
    m.albumTracks = []
    for each track in m.tracks
        if track.artist = m.artist and track.album = m.album
            m.albumTracks.Push(track)
            rows.Push({ title: track.title })
        end if
    end for
    showMenu(m.albumTitle, m.artist, rows, 0)
end sub

function rokuDisplayText(value as string) as string
    return value.Replace("‐", "-").Replace("‑", "-")
end function

sub showMenu(title as string, context as string, rows as object, focusIndex as integer)
    m.loadingScreen.visible = false
    m.coverGrid.visible = false
    m.mosaicGrid.visible = false
    m.libraryNav.visible = m.libraryReady
    m.heading.translation = [88, 170]
    m.context.translation = [88, 240]
    m.menu.translation = [88, 306]
    if m.libraryReady
        m.heading.translation = [88, 216]
        m.context.translation = [88, 268]
        m.menu.translation = [88, 320]
        updateNavigationTab()
    end if
    m.menu.itemSize = [1096, 66]
    if m.page = "albums" or m.page = "artist" or m.page = "playlists" then m.menu.itemSize = [1700, 66]
    m.heading.text = rokuDisplayText(title)
    m.context.text = rokuDisplayText(context)
    m.rows = rows
    content = CreateObject("roSGNode", "ContentNode")
    for each row in rows
        content.CreateChild("ContentNode").title = rokuDisplayText(row.title)
    end for
    m.menu.content = content
    m.menu.jumpToItem = focusIndex
    m.menu.visible = true
    if rows.Count() > 0
        m.menu.SetFocus(true)
    else if m.libraryReady
        focusLibraryNavigation()
    else
        m.top.SetFocus(true)
    end if
    m.lyricsFocused = false
    updateDock()
    updateHelp()
end sub

sub selectRow()
    index = m.menu.itemSelected
    if index < 0 or index >= m.rows.Count() then return
    row = m.rows[index]
    if m.page = "retry"
        loadLibrary()
    else if m.page = "signin"
        if index = 0
            beginEmailSignIn()
        else if m.signInBusy <> true
            m.useExistingCode = true
            askEmail("")
        end if
    else if m.page = "account"
        if index = 0
            loadLibrary()
        else
            cloudRequest("signout", "/api/sj-carplay-key", "DELETE", invalid)
        end if
    else if m.page = "artist" and m.artistMode = "tracks"
        startQueue(m.browseTracks, row.trackIndex)
    else if m.page = "artist" or m.page = "albums"
        chooseAlbum(index)
    else if m.page = "albumView"
        selectAlbumViewOption(row.action)
    else if m.page = "artistSort"
        selectBrowseSort("artist", row.action)
    else if m.page = "album"
        startQueue(m.albumTracks, index)
    else if m.page = "playlists"
        choosePlaylist(index)
    else if m.page = "playlistView"
        if row.action = "nowPlaying"
            showPlaylists(m.playlistIndex)
            showNowPlaying()
        else if Left(row.action, 5) = "sort:"
            selectBrowseSort("playlist", row.action)
        else
            savePlaylistMode(row.action)
            showPlaylists(m.playlistIndex)
        end if
    else if m.page = "playlist" or m.page = "search"
        if row.action = "search"
            askSearch()
        else
            startQueue(m.browseTracks, row.trackIndex)
        end if
    else if m.page = "playlistsRetry"
        loadPlaylists()
    end if
end sub

function shuffledTracks() as object
    result = []
    result.Append(m.tracks)
    shuffleItems(result)
    return result
end function

sub shuffleItems(items as object)
    for index = items.Count() - 1 to 1 step -1
        other = Rnd(index + 1) - 1
        item = items[index]
        items[index] = items[other]
        items[other] = item
    end for
end sub

sub startQueue(tracks as object, index as integer)
    m.queueSource = tracks
    m.queue = []
    m.queue.Append(tracks)
    m.queuePositions = []
    for position = 0 to tracks.Count() - 1
        m.queuePositions.Push(position)
    end for
    m.shufflePlayback = false
    playTrack(index)
end sub

sub playTrack(index as integer)
    if index < 0 or index >= m.queue.Count() then return
    stopMedia()
    firstPlayback = m.current < 0
    m.current = index
    if firstPlayback and m.libraryReady then buildLibraryNavigation()
    track = m.queue[index]
    clearLyrics()
    m.song.text = rokuDisplayText(track.title)
    m.credit.text = rokuDisplayText(track.artist)
    if track.album <> "" then m.credit.text = m.credit.text + "  ·  " + rokuDisplayText(track.album)
    m.art.uri = libraryArt(track.art)
    m.dockArt.uri = m.art.uri
    m.dockTitle.text = m.song.text + "  ·  " + rokuDisplayText(track.artist)
    resetPlaybackProgress()
    m.playback.text = "Loading…"
    showNowPlaying()
    if m.top.cloud
        resolveCloudStream(track)
    else
        playUrl(track.title, m.top.serverUrl + track.path, track.format)
    end if
end sub

sub playUrl(title as string, url as string, streamFormat as string)
    content = CreateObject("roSGNode", "ContentNode")
    content.title = title
    content.url = url
    content.streamFormat = streamFormat
    content.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
    if streamFormat = "mp4"
        m.videoActive = true
        m.video.content = content
        m.browser.visible = false
        m.nowPlaying = false
        m.player.visible = false
        m.video.visible = true
        m.video.SetFocus(true)
        m.video.control = "play"
    else
        m.audio.content = content
        m.audio.control = "play"
    end if
end sub

sub stopMedia()
    if m.streamTask <> invalid
        m.streamTask.UnobserveField("result")
        m.streamTask = invalid
    end if
    m.audio.control = "stop"
    if m.videoActive
        m.videoActive = false
        m.video.control = "stop"
        m.video.visible = false
        m.browser.visible = true
        focusBrowser()
    end if
end sub

sub finishTrack()
    if m.current + 1 < m.queue.Count()
        playTrack(m.current + 1)
    else
        stopMedia()
        m.playback.text = "Queue finished"
        updateUpNext()
    end if
end sub

sub audioStateChanged()
    if m.videoActive or m.current < 0 then return
    state = m.audio.state
    if state = "finished"
        finishTrack()
    else if state = "error"
        m.playback.text = "Couldn’t play this track"
    else if state = "playing"
        m.playback.text = "Playing"
        trackPositionChanged()
    else if state = "paused"
        m.playback.text = "Paused"
    else if state = "buffering"
        m.playback.text = "Loading…"
    end if
end sub

sub videoStateChanged()
    if not m.videoActive then return
    state = m.video.state
    if state = "finished"
        finishTrack()
    else if state = "error"
        stopMedia()
        m.playback.text = "Couldn’t play this video"
    else if state = "stopped"
        stopMedia()
        m.playback.text = "Stopped"
    end if
end sub

sub updateHelp()
    m.help.text = "OK  Select"
    if m.libraryNav.visible then m.help.text = m.help.text + "     ·     Up  Navigation"
    if m.page = "albums" or m.page = "artist" then m.help.text = m.help.text + "     ·     *  View options"
    if m.page = "home" and m.artists.Count() > 0 then m.help.text = m.help.text + "     ·     *  Sort"
    if m.page = "playlists" and m.playlists.Count() > 0 then m.help.text = m.help.text + "     ·     *  View and sort"
    if m.current >= 0 then m.help.text = m.help.text + "     ·     Play/Pause"
    m.playerHelp.text = "Back  Library    ·    OK / Play  Pause    ·    Rewind / Fast Forward  Previous / Next"
    if m.lyricsPanel.visible and not m.lyricsTimed and m.nowPlaying
        if m.lyricsFocused
            m.playerHelp.text = "Up / Down  Scroll lyrics     ·     Left  Playback controls     ·     Back  Library"
        else
            m.playerHelp.text = m.playerHelp.text + "     ·     Right  Read lyrics"
        end if
    end if
    if m.skipNext.visible and not m.lyricsFocused then m.playerHelp.text = m.playerHelp.text + "    ·    Down  Skip Up Next"
    m.playerHelp.text = m.playerHelp.text + "    ·    *  Settings"
end sub

function onKeyEvent(key as string, pressed as boolean) as boolean
    if not pressed then return false
    if key = "options" and m.nowPlaying
        showPlaybackSettings()
        return true
    end if
    if handleLyricsKey(key) then return true
    if m.nowPlaying and m.skipNext.visible
        if key = "down"
            m.skipNext.SetFocus(true)
            return true
        else if key = "up" and m.skipNext.HasFocus()
            m.player.SetFocus(true)
            return true
        end if
    end if
    if not m.nowPlaying and m.libraryNav.visible and handleLibraryNavigation(key) then return true
    if key = "back"
        if m.videoActive
            stopMedia()
            m.playback.text = "Stopped"
        else if m.nowPlaying
            closeNowPlaying()
        else if m.page = "album"
            returnToAlbums()
        else if m.page = "artist"
            showHome(m.homeArtistIndex)
        else if m.page = "artistSort"
            showHome(m.homeArtistIndex)
        else if m.page = "albums"
            showHome(m.homeArtistIndex)
        else if m.page = "albumView"
            returnToAlbums()
        else if m.page = "account"
            showHome(m.homeArtistIndex)
        else if m.page = "playlist"
            showPlaylists(m.playlistIndex)
        else if m.page = "playlistView"
            showPlaylists(m.playlistIndex)
        else if m.page = "playlists" or m.page = "playlistsLoading" or m.page = "playlistsRetry" or m.page = "search"
            showHome(m.homeArtistIndex)
        else
            return false
        end if
        return true
    end if

    if key = "options" and m.page = "home" and not m.nowPlaying
        if m.artists.Count() > 0 then showArtistSortOptions()
        return true
    end if
    if key = "options" and not m.nowPlaying and (m.page = "artist" or m.page = "albums")
        showAlbumViewOptions()
        return true
    end if
    if key = "options" and not m.nowPlaying and m.page = "playlists"
        if m.playlists.Count() > 0
            showPlaylistViewOptions()
            return true
        end if
    end if
    if m.current < 0 or m.videoActive then return false
    if key = "right" and not m.nowPlaying and not m.coverGrid.visible and not m.mosaicGrid.visible
        showNowPlaying()
        return true
    end if
    if key = "play" or (key = "OK" and m.nowPlaying and not m.lyricsFocused and not m.skipNext.HasFocus())
        if m.audio.state = "playing"
            m.audio.control = "pause"
        else if m.audio.state = "paused"
            m.audio.control = "resume"
        else if m.audio.state <> "buffering"
            playTrack(m.current)
        end if
        return true
    else if key = "rewind"
        playTrack(m.current - 1)
        return true
    else if key = "fastforward"
        playTrack(m.current + 1)
        return true
    end if
    return false
end function

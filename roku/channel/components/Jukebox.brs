sub init()
    m.menu = m.top.FindNode("menu")
    m.libraryNav = m.top.FindNode("libraryNav")
    m.browseOptions = m.top.FindNode("browseOptions")
    m.browseOptions.ObserveField("buttonSelected", "selectBrowseOptions")
    m.browseOptionsLabel = m.top.FindNode("browseOptionsLabel")
    m.browseView = m.top.FindNode("browseView")
    m.browseView.ObserveField("buttonSelected", "toggleBrowseView")
    m.browseViewLabel = m.top.FindNode("browseViewLabel")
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
    initSearch()
    initPlayer()
    initHearts()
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
    updateBrowseOptions()
    m.searchPanel.visible = false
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
    albums = [
        { title: "Shuffle All", action: "shuffleArtist" }
        { title: "Play All", action: "playArtist" }
    ]
    for each album in m.albumSource
        if album.artist = m.artist then albums.Push(album)
    end for
    showAlbumCollection(m.artist, albums, focusIndex)
end sub

sub showAlbum(album as object)
    m.page = "album"
    rows = []
    m.albumTracks = album.tracks
    for each track in m.albumTracks
        rows.Push({ title: track.title })
    end for
    showMenu(album.title, album.artist, rows, 0)
end sub

function rokuDisplayText(value as string) as string
    return value.Replace("‐", "-").Replace("‑", "-")
end function

sub showMenu(title as string, context as string, rows as object, focusIndex as integer)
    m.loadingScreen.visible = false
    m.coverGrid.visible = false
    m.mosaicGrid.visible = false
    m.searchPanel.visible = m.page = "search"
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
    if m.page = "albums" or m.page = "artist" or m.page = "home" or m.page = "playlists" then m.menu.itemSize = [1700, 66]
    if m.page = "search"
        m.menu.translation = [830, 320]
        m.menu.itemSize = [990, 66]
    end if
    m.heading.text = rokuDisplayText(title)
    m.context.text = rokuDisplayText(context)
    updateBrowseOptions()
    setMenuRows(rows, focusIndex)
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

sub setMenuRows(rows as object, focusIndex as integer)
    m.rows = rows
    content = CreateObject("roSGNode", "ContentNode")
    for each row in rows
        content.CreateChild("ContentNode").title = rokuDisplayText(row.title)
    end for
    m.menu.content = content
    m.menu.jumpToItem = focusIndex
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
    else if m.page = "home"
        chooseArtist(index)
    else if m.page = "artist" and m.artistMode = "tracks"
        startQueue(m.browseTracks, row.trackIndex, row.action = "shuffle", row.action = invalid)
    else if m.page = "artist" or m.page = "albums"
        chooseAlbum(index)
    else if m.page = "albumView"
        selectAlbumViewOption(row.action)
    else if m.page = "artistSort"
        selectBrowseSort("artist", row.action)
    else if m.page = "albumSort"
        selectBrowseSort("album", row.action)
    else if m.page = "album"
        startQueue(m.albumTracks, index, false, true)
    else if m.page = "playlists"
        choosePlaylist(index)
    else if m.page = "playlistSort"
        selectBrowseSort("playlist", row.action)
    else if m.page = "playlist" or m.page = "search"
        startQueue(m.browseTracks, row.trackIndex, row.action = "shuffle", row.action = invalid)
    else if m.page = "playlistsRetry"
        loadPlaylists()
    end if
end sub

sub shuffleItems(items as object)
    for index = items.Count() - 1 to 1 step -1
        other = Rnd(index + 1) - 1
        item = items[index]
        items[index] = items[other]
        items[other] = item
    end for
end sub

sub startQueue(tracks as object, index as integer, shuffled as boolean, manual as boolean)
    positions = []
    for position = 0 to tracks.Count() - 1
        positions.Push(position)
    end for
    if shuffled then shuffleItems(positions)
    queue = []
    for each position in positions
        queue.Push(tracks[position])
    end for
    if playableQueueIndex(queue, index, 1, manual) < 0
        if manual
            showPlaybackNotice("Song is blocked", "Change the break in Suffering Jukebox to play this song.")
        else
            showPlaybackNotice("No songs available", "The songs in this queue are on a break.")
        end if
        return
    end if
    m.queueSource = tracks
    m.queuePositions = positions
    m.queue = queue
    m.shufflePlayback = shuffled
    playTrack(index, 1, manual)
end sub

sub playTrack(index as integer, stepSize as integer, manual as boolean)
    index = playableQueueIndex(m.queue, index, stepSize, manual)
    if index < 0 then return
    stopMedia()
    firstPlayback = m.current < 0
    m.current = index
    m.currentManual = manual
    if firstPlayback and m.libraryReady then buildLibraryNavigation()
    track = m.queue[index]
    clearLyrics()
    m.song.text = rokuDisplayText(track.title)
    m.credit.text = rokuDisplayText(track.artist)
    if track.album <> ""
        m.credit.text = m.credit.text + "  ·  " + rokuDisplayText(track.album)
        year = releaseYear(track.releaseDate)
        if year <> "" then m.credit.text = m.credit.text + " (" + year + ")"
    end if
    m.art.uri = libraryArt(track.art)
    m.dockArt.uri = m.art.uri
    m.dockTitle.text = m.song.text + "  ·  " + rokuDisplayText(track.artist)
    resetPlaybackProgress()
    m.playback.text = "Loading…"
    showNowPlaying()
    loadHearts()
    if m.top.cloud
        resolveCloudStream(track, stepSize, manual)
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
    nextIndex = playableQueueIndex(m.queue, m.current + 1, 1, false)
    if nextIndex >= 0
        playTrack(nextIndex, 1, false)
    else
        stopMedia()
        m.currentManual = false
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
    browseControlFocused = m.browseOptions.HasFocus() or m.browseView.HasFocus()
    if m.browseOptions.visible and not browseControlFocused and not m.libraryNav.IsInFocusChain()
        m.help.text = m.help.text + "     ·     Up  " + m.browseOptionsLabel.text
    else if m.libraryNav.visible
        m.help.text = m.help.text + "     ·     Up  Navigation"
    end if
    if browseControlFocused
        if m.browseView.visible then m.help.text = m.help.text + "     ·     Left / Right  Options"
        m.help.text = m.help.text + "     ·     Down  Browse"
    end if
    if m.page = "search"
        if m.searchKeyboard.IsInFocusChain()
            m.help.text = "OK  Type    ·    Right edge  Results    ·    Back  Library"
        else if m.menu.HasFocus()
            m.help.text = "OK  Play    ·    Left  Keyboard    ·    Back  Library"
        end if
    end if
    if m.current >= 0 then m.help.text = m.help.text + "     ·     Play/Pause"
    m.playerHelp.text = "Back  Library    ·    OK / Play  Pause    ·    Rewind / Fast Forward  Tracks"
    if m.lyricsPanel.visible and m.nowPlaying
        if m.lyricsFocused
            m.playerHelp.text = "Up / Down  Scroll    ·    Rewind / Fast Forward  Text size    ·    Left  Playback controls"
        else
            m.playerHelp.text = m.playerHelp.text + "     ·     Right  Lyrics"
        end if
    end if
    if m.heartButton.HasFocus()
        m.playerHelp.text = "OK  Send a heart    ·    Left / Right  Playback controls    ·    Up  Now Playing"
    else if playbackControlFocused()
        m.playerHelp.text = "Left / Right  Playback controls    ·    OK  Select    ·    Up  Now Playing"
    else if not m.lyricsFocused
        m.playerHelp.text = m.playerHelp.text + "    ·    Down  Controls"
    end if
end sub

function onKeyEvent(key as string, pressed as boolean) as boolean
    if not pressed then return false
    if handlePlaybackControlKey(key) then return true
    if handleLyricsKey(key) then return true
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
        else if m.page = "albumSort"
            showAlbums(m.albumIndex)
        else if m.page = "albumView"
            returnToAlbums()
        else if m.page = "account"
            showHome(m.homeArtistIndex)
        else if m.page = "playlist"
            showPlaylists(m.playlistIndex)
        else if m.page = "playlistSort"
            showPlaylists(m.playlistIndex)
        else if m.page = "playlists" or m.page = "playlistsLoading" or m.page = "playlistsRetry" or m.page = "search"
            showHome(m.homeArtistIndex)
        else
            return false
        end if
        return true
    end if

    if m.current < 0 or m.videoActive then return false
    if key = "right" and not m.nowPlaying and not m.coverGrid.visible and not m.mosaicGrid.visible
        showNowPlaying()
        return true
    end if
    if key = "play" or (key = "OK" and m.nowPlaying and not m.lyricsFocused and not playbackControlFocused())
        if m.audio.state = "playing"
            m.audio.control = "pause"
        else if m.audio.state = "paused"
            m.audio.control = "resume"
        else if m.audio.state <> "buffering"
            playTrack(m.current, 1, m.currentManual)
        end if
        return true
    else if key = "rewind"
        playTrack(m.current - 1, -1, false)
        return true
    else if key = "fastforward"
        playTrack(m.current + 1, 1, false)
        return true
    end if
    return false
end function

' The year from a release date such as 1994-03-08, or an empty string.
function releaseYear(date as dynamic) as string
    if date = invalid then return ""
    if type(date) <> "roString" and type(date) <> "String" then return ""
    year = Left(date, 4)
    if Len(year) <> 4 or year.ToInt() < 1000 then return ""
    return year
end function

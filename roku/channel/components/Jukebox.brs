sub init()
    m.menu = m.top.FindNode("menu")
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
    m.videoActive = false
    m.signInEmail = ""
    m.signInDigits = 4
    initLyrics()
    m.menu.ObserveField("itemSelected", "selectRow")
    m.audio.ObserveField("state", "audioStateChanged")
    m.video.ObserveField("state", "videoStateChanged")
    m.top.SetFocus(true)
end sub

sub loadLibrary()
    if m.top.serverUrl = "" then return
    if m.top.cloud and m.top.accessKey = ""
        showSignIn("Sign in with your email to stream your uploaded music.")
        return
    end if
    m.page = "loading"
    m.heading.text = "Music library"
    m.context.text = "Connecting…"
    m.help.text = ""
    m.menu.visible = false
    if m.top.cloud
        cloudRequest("catalog", "/api/sj-carplay-library", "GET", invalid)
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
    m.artists = []
    for each track in catalog.tracks
        if isPlayableTrack(track)
            if track.album = invalid then track.album = ""
            m.tracks.Push(track)
            if m.artists.Count() = 0 or m.artists.Peek() <> track.artist then m.artists.Push(track.artist)
        end if
    end for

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

sub showHome(focusIndex as integer)
    m.page = "home"
    rows = []
    if m.tracks.Count() > 0 then rows.Push({ title: "Shuffle all", action: "shuffle" })
    if m.top.cloud then rows.Push({ title: "Playlists", action: "playlists" })
    rows.Push({ title: "Search", action: "search" })
    for each artist in m.artists
        rows.Push({ title: artist, artist: artist })
    end for
    context = "Choose an artist"
    if m.top.cloud then context = m.libraryName
    showMenu("Music library", context, rows, focusIndex)
end sub

sub showArtist(focusIndex as integer)
    m.page = "artist"
    rows = [{ title: "Play all" }]
    lastAlbum = invalid
    for each track in m.tracks
        if track.artist = m.artist and track.album <> lastAlbum
            album = track.album
            title = album
            if title = "" then title = "Singles and other tracks"
            rows.Push({ title: title, album: album })
            lastAlbum = album
        end if
    end for
    showMenu(m.artist, "Albums", rows, focusIndex)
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

sub showMenu(title as string, context as string, rows as object, focusIndex as integer)
    m.heading.text = title
    m.context.text = context
    m.rows = rows
    content = CreateObject("roSGNode", "ContentNode")
    for each row in rows
        content.CreateChild("ContentNode").title = row.title
    end for
    m.menu.content = content
    m.menu.jumpToItem = focusIndex
    m.menu.visible = true
    if rows.Count() > 0
        m.menu.SetFocus(true)
    else
        m.top.SetFocus(true)
    end if
    m.lyricsFocused = false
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
    else if m.page = "home"
        if row.action = "shuffle"
            startQueue(shuffledTracks(), 0)
        else if row.action = "playlists"
            m.browseHomeIndex = index
            loadPlaylists()
        else if row.action = "search"
            m.browseHomeIndex = index
            askSearch()
        else
            m.artist = row.artist
            m.artistIndex = index
            showArtist(0)
        end if
    else if m.page = "artist"
        if index = 0
            tracks = []
            for each track in m.tracks
                if track.artist = m.artist then tracks.Push(track)
            end for
            startQueue(tracks, 0)
        else
            m.album = row.album
            m.albumTitle = row.title
            m.albumIndex = index
            showAlbum()
        end if
    else if m.page = "album"
        startQueue(m.albumTracks, index)
    else if m.page = "playlists"
        m.playlistIndex = index
        showPlaylist(m.playlists[index])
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
    for index = result.Count() - 1 to 1 step -1
        other = Rnd(index + 1) - 1
        track = result[index]
        result[index] = result[other]
        result[other] = track
    end for
    return result
end function

sub startQueue(tracks as object, index as integer)
    m.queue = tracks
    playTrack(index)
end sub

sub playTrack(index as integer)
    if index < 0 or index >= m.queue.Count() then return
    stopMedia()
    m.current = index
    track = m.queue[index]
    clearLyrics()
    m.player.visible = true
    m.song.text = track.title
    m.credit.text = track.artist
    if track.album <> "" then m.credit.text = track.artist + "  ·  " + track.album
    m.art.uri = "pkg:/images/library.jpg"
    if track.art <> invalid
        if m.top.cloud and Left(track.art, 8) = "https://" then m.art.uri = track.art
        if not m.top.cloud and Left(track.art, 7) = "/media/" then m.art.uri = m.top.serverUrl + track.art
    end if
    m.playback.text = "Loading…"
    updateHelp()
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
        m.menu.SetFocus(true)
    end if
end sub

sub finishTrack()
    if m.current + 1 < m.queue.Count()
        playTrack(m.current + 1)
    else
        stopMedia()
        m.playback.text = "Queue finished"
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
        lyricPositionChanged()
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
    if m.current >= 0
        m.help.text = "OK  Select     ·     Play/Pause     ·     Rewind / Fast Forward  Previous / Next"
    else
        m.help.text = "OK  Select"
    end if
    if m.top.cloud and m.page = "home" then m.help.text = m.help.text + "     ·     *  Account"
    if m.lyricsPanel.visible and not m.lyricsTimed
        if m.lyricsFocused
            m.help.text = "Up / Down  Scroll lyrics     ·     Left  Return to library"
        else
            m.help.text = m.help.text + "     ·     Right  Read lyrics"
        end if
    end if
end sub

function onKeyEvent(key as string, pressed as boolean) as boolean
    if not pressed then return false
    if handleLyricsKey(key) then return true
    if key = "back"
        if m.videoActive
            stopMedia()
            m.playback.text = "Stopped"
        else if m.page = "album"
            showArtist(m.albumIndex)
        else if m.page = "artist"
            showHome(m.artistIndex)
        else if m.page = "account"
            showHome(0)
        else if m.page = "playlist"
            showPlaylists(m.playlistIndex)
        else if m.page = "playlists" or m.page = "playlistsLoading" or m.page = "playlistsRetry" or m.page = "search"
            showHome(m.browseHomeIndex)
        else
            return false
        end if
        return true
    end if

    if key = "options" and m.top.cloud and m.page = "home"
        showCloudAccount(m.libraryName)
        return true
    end if
    if m.current < 0 or m.videoActive then return false
    if key = "play"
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

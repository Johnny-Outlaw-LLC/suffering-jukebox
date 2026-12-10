sub openLibrary()
    if m.top.cloud and m.top.serverUrl <> ""
        session = invalid
        saved = m.sessionRegistry.Read("cloudSession")
        if saved <> "" then session = ParseJson(saved)
        if session <> invalid and session.origin = m.top.serverUrl and session.key <> invalid
            m.top.accessKey = session.key
        else
            legacy = m.sessionRegistry.Read(m.top.serverUrl)
            if legacy <> "" then saveCloudSession(legacy)
        end if
        print "[jukebox] saved sign-in restored: "; m.top.accessKey <> ""
    end if
    loadLibrary()
end sub

sub saveCloudSession(key as string)
    m.top.accessKey = key
    if key = ""
        m.sessionRegistry.Delete("cloudSession")
    else
        if not m.sessionRegistry.Write("cloudSession", FormatJson({ origin: m.top.serverUrl, key: key }))
            print "[jukebox] could not store sign-in"
            return
        end if
    end if
    m.sessionRegistry.Delete(m.top.serverUrl)
    if not m.sessionRegistry.Flush() then print "[jukebox] could not flush sign-in settings"
end sub

sub cloudRequest(action as string, path as string, method as string, body as dynamic)
    if m.cloudTask <> invalid then m.cloudTask.UnobserveField("result")
    m.cloudAction = action
    m.cloudTask = CreateObject("roSGNode", "CatalogTask")
    m.cloudTask.serverUrl = m.top.serverUrl
    m.cloudTask.path = path
    m.cloudTask.method = method
    m.cloudTask.accessKey = m.top.accessKey
    if body <> invalid then m.cloudTask.requestBody = FormatJson(body)
    m.cloudTask.ObserveField("result", "cloudResult")
    m.cloudTask.control = "run"
end sub

sub cloudResult(event as object)
    if m.cloudTask = invalid or not event.GetRoSGNode().IsSameNode(m.cloudTask) then return
    result = m.cloudTask.result
    data = result.data
    action = m.cloudAction
    m.cloudTask = invalid
    if action = "catalog"
        if result.code <> 200 or data = invalid or data.ok <> true
            showRetry("Couldn’t reach your online library.")
        else if data.signedIn <> true
            clearCloudAccount()
            showSignIn("Sign in again to open your audio library.")
        else
            showCloudLibrary(data)
        end if
    else if action = "signout"
        if result.code = 200 and data <> invalid and data.ok = true
            clearCloudAccount()
            showSignIn("Signed out of the online library.")
        else
            showCloudAccount("Couldn’t sign out. Try again in a moment.")
        end if
    else if action = "playlists"
        if m.page <> "playlistsLoading" then return
        if result.code = 401
            clearCloudAccount()
            showSignIn("Sign in again to browse playlists.")
        else if result.code = 200 and data <> invalid and type(data.playlists) = "roArray"
            receivePlaylists(data.playlists)
        else
            m.page = "playlistsRetry"
            showMenu("Playlists", "Couldn’t load playlists.", [{ title: "Try again" }], 0)
        end if
    else
        emailSignInResult(action, result)
    end if
end sub

sub clearCloudAccount()
    stopMedia()
    if m.breakTask <> invalid then m.breakTask.UnobserveField("result")
    m.breakTask = invalid
    cancelBreakRefresh()
    m.breakRefreshTimer.control = "stop"
    m.libraryReady = false
    saveCloudSession("")
    m.signInEmail = ""
    m.tracks = []
    m.artists = []
    m.queue = []
    m.current = -1
    m.player.visible = false
    m.nowPlaying = false
    m.browser.visible = true
    m.albums = []
    m.albumSource = []
    m.tracksById = {}
    m.playbackBreaks = {}
    m.playlists = []
    m.browseTracks = []
    m.searchKeyboard.text = ""
    clearHearts()
    clearLyrics()
end sub

sub showCloudAccount(message as string)
    m.page = "account"
    m.navSection = "account"
    showMenu("Account", message, [{ title: "Refresh library" }, { title: "Sign out" }], 0)
end sub

sub showCloudLibrary(data as object)
    m.tracks = []
    m.tracksById = {}
    m.playbackBreaks = {}
    if type(data.breaks) = "roAssociativeArray" then m.playbackBreaks = data.breaks
    m.breakRefreshTimer.control = "start"
    m.libraryName = "Your music library"
    if data.account <> invalid and data.account.name <> invalid and data.account.name <> ""
        m.libraryName = data.account.name + "’s music library"
    end if
    for each track in data.tracks
        if track.source = "mine"
            album = track.album
            if album = invalid then album = ""
            disc = "0000"
            if track.disc <> invalid then disc = Right("0000" + StrI(track.disc).Trim(), 4)
            number = "0000"
            if track.track <> invalid then number = Right("0000" + StrI(track.track).Trim(), 4)
            sortKey = LCase(track.artist) + Chr(1) + track.artist + Chr(1) + LCase(album) + Chr(1) + album
            sortKey = sortKey + Chr(1) + disc + number + LCase(track.title)
            m.tracks.Push({ id: track.id, title: track.title, artist: track.artist, album: album, art: track["artworkUrl"],
                sortKey: sortKey, favorite: track.favorite = true, addedAt: track.addedAt,
                albumId: track.albumId, artistId: track.artistId, releaseDate: track.releaseDate })
        end if
    end for
    m.tracks.SortBy("sortKey")
    for each track in m.tracks
        m.tracksById[track.id] = track
    end for
    rebuildAlbumIndex()
    if m.tracks.Count() = 0 then m.libraryName = "This account has no uploaded audio yet."
    showHome(0)
end sub

sub resolveCloudStream(track as object, stepSize as integer, manual as boolean)
    m.streamStep = stepSize
    m.streamManual = manual
    m.streamTask = CreateObject("roSGNode", "CatalogTask")
    m.streamTask.serverUrl = m.top.serverUrl
    m.streamTask.path = "/api/sj-carplay-stream?track_id=" + track.id + "&lyrics=1&device=roku"
    if manual then m.streamTask.path = m.streamTask.path + "&manual=1"
    m.streamTask.accessKey = m.top.accessKey
    m.streamTask.ObserveField("result", "streamResolved")
    m.streamTask.control = "run"
end sub

sub streamResolved(event as object)
    if m.streamTask = invalid or m.current < 0 then return
    if not event.GetRoSGNode().IsSameNode(m.streamTask) then return
    result = m.streamTask.result
    data = result.data
    m.streamTask = invalid
    if result.code = 409 and data <> invalid and data.blocked = true
        m.playbackBreaks[m.queue[m.current].id] = data.until
        if m.streamManual
            m.playback.text = "Song is blocked"
        else if m.streamStep = -1
            previous = playableQueueIndex(m.queue, m.current - 1, -1, false)
            if previous >= 0
                playTrack(previous, -1, false)
            else
                m.playback.text = "No earlier song available"
            end if
        else
            finishTrack()
        end if
        updateUpNext()
        return
    end if
    if result.code <> 200 or data = invalid or data.url = invalid
        m.playback.text = "Couldn’t stream this track"
        return
    end if
    if Left(data.url, 8) <> "https://"
        m.playback.text = "Couldn’t stream this track"
        return
    end if

    streamFormat = data["streamFormat"]
    if streamFormat = invalid or streamFormat = ""
        m.playback.text = "This audio format can’t play on Roku"
        return
    end if
    loadLyrics(data.lyrics)
    playUrl(m.queue[m.current].title, data.url, streamFormat)
end sub

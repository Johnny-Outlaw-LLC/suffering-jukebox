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

sub cloudResult()
    result = m.cloudTask.result
    data = result.data
    action = m.cloudAction
    m.cloudTask = invalid
    if action = "catalog"
        if result.code <> 200 or data = invalid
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
    else
        emailSignInResult(action, result)
    end if
end sub

sub clearCloudAccount()
    stopMedia()
    m.top.accessKey = ""
    m.signInEmail = ""
    m.tracks = []
    m.artists = []
    m.queue = []
    m.current = -1
    m.player.visible = false
end sub

sub showCloudAccount(message as string)
    m.page = "account"
    showMenu("Account", message, [{ title: "Refresh library" }, { title: "Sign out" }], 0)
end sub

sub showCloudLibrary(data as object)
    m.tracks = []
    m.artists = []
    m.libraryName = "Your uploaded music"
    if data.account <> invalid and data.account.name <> invalid and data.account.name <> ""
        m.libraryName = data.account.name + "’s uploaded music"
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
            m.tracks.Push({ id: track.id, title: track.title, artist: track.artist, album: album, art: track.artworkUrl, sortKey: sortKey })
        end if
    end for
    m.tracks.SortBy("sortKey")
    for each track in m.tracks
        if m.artists.Count() = 0 or m.artists.Peek() <> track.artist then m.artists.Push(track.artist)
    end for
    if m.tracks.Count() = 0
        showCloudAccount("This account has no uploaded audio yet.")
    else
        showHome(0)
    end if
end sub

sub resolveCloudStream(track as object)
    m.streamTask = CreateObject("roSGNode", "CatalogTask")
    m.streamTask.serverUrl = m.top.serverUrl
    m.streamTask.path = "/api/sj-carplay-stream?track_id=" + track.id
    m.streamTask.accessKey = m.top.accessKey
    m.streamTask.ObserveField("result", "streamResolved")
    m.streamTask.control = "run"
end sub

sub streamResolved()
    if m.streamTask = invalid or m.current < 0 then return
    result = m.streamTask.result
    data = result.data
    m.streamTask = invalid
    if result.code <> 200 or data = invalid or data.url = invalid
        m.playback.text = "Couldn’t stream this track"
        return
    end if
    if Left(data.url, 8) <> "https://"
        m.playback.text = "Couldn’t stream this track"
        return
    end if

    path = LCase(data.url.Split("?")[0])
    streamFormat = ""
    if Right(path, 4) = ".mp3" then streamFormat = "mp3"
    if Right(path, 4) = ".aac" or Right(path, 4) = ".m4a" then streamFormat = "aac"
    if Right(path, 5) = ".flac" then streamFormat = "flac"
    if Right(path, 4) = ".wav" then streamFormat = "wav"
    if streamFormat = ""
        m.playback.text = "This audio format can’t play on Roku"
        return
    end if
    playUrl(m.queue[m.current].title, data.url, streamFormat)
end sub

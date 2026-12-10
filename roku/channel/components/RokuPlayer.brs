sub initPlayer()
    m.loadingScreen = m.top.FindNode("loadingScreen")
    m.playerHelp = m.top.FindNode("playerHelp")
    m.dock = m.top.FindNode("dock")
    m.dockArt = m.top.FindNode("dockArt")
    m.dockTitle = m.top.FindNode("dockTitle")
    m.dockHint = m.top.FindNode("dockHint")
    m.progress = m.top.FindNode("progress")
    m.elapsed = m.top.FindNode("elapsed")
    m.duration = m.top.FindNode("duration")
    m.nextTitle = m.top.FindNode("nextTitle")
    m.skipNext = m.top.FindNode("skipNext")
    m.skipNext.ObserveField("buttonSelected", "skipUpNext")
    m.playbackSettings = m.top.FindNode("playbackSettings")
    m.playbackSettings.ObserveField("buttonSelected", "showPlaybackSettings")
    m.playbackBreaks = {}
    m.breakRefreshTimer = m.top.FindNode("breakRefreshTimer")
    m.breakRefreshTimer.ObserveField("fire", "refreshPlaybackBreaks")
    m.nowPlaying = false
    m.audio.ObserveField("position", "trackPositionChanged")
end sub

function libraryArtworkUrl(art as dynamic) as string
    if art <> invalid
        if m.top.cloud and Left(art, 8) = "https://" then return art
        if not m.top.cloud and Left(art, 7) = "/media/" then return m.top.serverUrl + art
    end if
    return ""
end function

function libraryArt(art as dynamic) as string
    url = libraryArtworkUrl(art)
    if url = "" then return "pkg:/images/library.jpg"
    return url
end function

function activeBrowseControl() as object
    if m.coverGrid.visible then return m.coverGrid
    if m.mosaicGrid.visible then return m.mosaicGrid
    if m.menu.visible and m.rows.Count() > 0 then return m.menu
    return invalid
end function

sub focusBrowser()
    control = activeBrowseControl()
    if control <> invalid
        control.SetFocus(true)
    else if m.page = "search"
        focusSearchKeyboard()
    else if m.libraryNav.visible
        focusLibraryNavigation()
    else
        m.top.SetFocus(true)
    end if
end sub

sub showNowPlaying()
    m.nowPlaying = true
    m.browser.visible = false
    m.player.visible = true
    m.loadingScreen.visible = false
    m.lyricsFocused = false
    if m.playbackDialog = invalid then m.player.SetFocus(true)
    updateUpNext()
    updateHelp()
end sub

sub closeNowPlaying()
    m.nowPlaying = false
    m.lyricsFocused = false
    m.player.visible = false
    m.browser.visible = true
    updateDock()
    focusBrowser()
    updateHelp()
end sub

sub updateDock()
    m.dock.visible = m.current >= 0
    m.dockHint.text = "Right  Now playing"
    if m.coverGrid.visible or m.mosaicGrid.visible then m.dockHint.text = "Up  Navigation"
end sub

sub updateUpNext()
    nextIndex = playableQueueIndex(m.queue, m.current + 1, 1, false)
    hasNext = m.current >= 0 and nextIndex >= 0
    if not hasNext and m.skipNext.HasFocus() then m.playbackSettings.SetFocus(true)
    m.skipNext.visible = hasNext
    m.nextTitle.width = 0
    m.nextTitle.text = "End of queue"
    if hasNext
        track = m.queue[nextIndex]
        m.nextTitle.text = rokuDisplayText(track.title + "  ·  " + track.artist)
        ' Leave space for both controls when the title overflows.
        if m.nextTitle.localBoundingRect().width > 990 then m.nextTitle.width = 990
    end if
end sub

sub skipUpNext()
    if not m.nowPlaying or m.current < 0 then return
    nextIndex = playableQueueIndex(m.queue, m.current + 1, 1, false)
    if nextIndex < 0 then return
    m.queue.Delete(nextIndex)
    m.queuePositions.Delete(nextIndex)
    updateUpNext()
    updateHelp()
end sub

function rokuBreakUntil(track as object) as dynamic
    if track.id = invalid then return invalid
    expires = m.playbackBreaks[track.id]
    if expires = invalid or expires = 0 then return expires
    clock = CreateObject("roDateTime")
    if expires > clock.AsSeconds() then return expires
    return invalid
end function

function playableQueueIndex(queue as object, index as integer, stepSize as integer, manual as boolean) as integer
    while index >= 0 and index < queue.Count()
        expires = rokuBreakUntil(queue[index])
        if expires = invalid then return index
        if manual
            if expires <> 0 then return index
            return -1
        end if
        index = index + stepSize
    end while
    return -1
end function

function handlePlaybackControlKey(key as string) as boolean
    if not m.nowPlaying or m.lyricsFocused or m.playbackDialog <> invalid then return false
    skipFocused = m.skipNext.HasFocus()
    settingsFocused = m.playbackSettings.HasFocus()
    if key = "down" and not skipFocused and not settingsFocused
        if m.skipNext.visible
            m.skipNext.SetFocus(true)
        else
            m.playbackSettings.SetFocus(true)
        end if
    else if key = "up" and (skipFocused or settingsFocused)
        m.player.SetFocus(true)
    else if key = "right" and (skipFocused or settingsFocused)
        m.playbackSettings.SetFocus(true)
    else if key = "left" and settingsFocused and m.skipNext.visible
        m.skipNext.SetFocus(true)
    else
        return false
    end if
    updateHelp()
    return true
end function

sub showPlaybackSettings()
    if not m.nowPlaying or m.playbackDialog <> invalid then return
    label = "Turn Shuffle On"
    status = "Shuffle Playback is off."
    if m.shufflePlayback
        label = "Turn Shuffle Off"
        status = "Shuffle Playback is on."
    end if
    buttons = [label]
    if m.top.cloud and m.current >= 0 then buttons.Push("Take a Break")
    buttons.Push("Close")
    openPlaybackDialog("Now Playing settings", [status], buttons, "settings")
end sub

sub showPlaybackNotice(title as string, message as string)
    openPlaybackDialog(title, [message], ["Close"], "notice")
end sub

sub openPlaybackDialog(title as string, message as object, buttons as object, kind as string)
    previous = m.playbackDialog
    dialog = CreateObject("roSGNode", "StandardMessageDialog")
    dialog.title = title
    dialog.message = message
    dialog.buttons = buttons
    dialog.ObserveField("buttonSelected", "playbackSettingSelected")
    dialog.ObserveField("wasClosed", "playbackSettingsClosed")
    m.playbackDialog = dialog
    m.playbackDialogKind = kind
    if previous <> invalid then previous.close = true
    m.top.dialog = dialog
end sub

sub playbackSettingSelected(event as object)
    dialog = event.GetRoSGNode()
    if m.playbackDialog = invalid or not dialog.IsSameNode(m.playbackDialog) then return
    index = dialog.buttonSelected
    if index < 0 or index >= dialog.buttons.Count() then return
    if m.playbackDialogKind = "settings" and m.nowPlaying and m.current >= 0
        if index = 0
            toggleQueueShuffle()
        else if dialog.buttons[index] = "Take a Break"
            m.breakTarget = m.queue[m.current]
            showBreakScopes()
            return
        end if
    else if m.playbackDialogKind = "breakScope"
        m.breakScope = m.breakScopes[index]
        openPlaybackDialog("How long?", ["Choose how long to skip this music."], ["7 Days", "30 Days", "90 Days", "180 Days"], "breakDuration")
        return
    else if m.playbackDialogKind = "breakDuration"
        days = [7, 30, 90, 180]
        requestPlaybackBreak(days[index])
    end if
    dialog.close = true
end sub

sub playbackSettingsClosed(event as object)
    if m.playbackDialog = invalid or not event.GetRoSGNode().IsSameNode(m.playbackDialog) then return
    m.playbackDialog = invalid
    if m.nowPlaying
        m.playbackSettings.SetFocus(true)
    else
        focusBrowser()
    end if
end sub

sub showBreakScopes()
    m.breakScopes = ["song"]
    buttons = ["Song"]
    if m.breakTarget.albumId <> invalid
        m.breakScopes.Push("album")
        buttons.Push("Album")
    end if
    if m.breakTarget.artistId <> invalid
        m.breakScopes.Push("artist")
        buttons.Push("Artist")
    end if
    openPlaybackDialog("Take a Break", ["Choose which music to skip in the queue."], buttons, "breakScope")
end sub

sub requestPlaybackBreak(days as integer)
    if m.breakTask <> invalid then return
    cancelBreakRefresh()
    m.pendingBreakTarget = m.breakTarget
    m.pendingBreakScope = m.breakScope
    m.breakTask = CreateObject("roSGNode", "CatalogTask")
    m.breakTask.serverUrl = m.top.serverUrl
    m.breakTask.path = "/api/roku/breaks"
    m.breakTask.method = "POST"
    m.breakTask.accessKey = m.top.accessKey
    m.breakTask.requestBody = FormatJson({ trackId: m.pendingBreakTarget.id, scope: m.pendingBreakScope, days: days })
    m.breakTask.ObserveField("result", "playbackBreakSaved")
    m.breakTask.control = "run"
end sub

sub refreshPlaybackBreaks()
    if m.breakTask <> invalid or m.breakRefreshTask <> invalid or m.top.accessKey = "" then return
    m.breakRefreshTask = CreateObject("roSGNode", "CatalogTask")
    m.breakRefreshTask.serverUrl = m.top.serverUrl
    m.breakRefreshTask.path = "/api/roku/breaks"
    m.breakRefreshTask.method = "GET"
    m.breakRefreshTask.accessKey = m.top.accessKey
    m.breakRefreshTask.ObserveField("result", "playbackBreaksRefreshed")
    m.breakRefreshTask.control = "run"
end sub

sub cancelBreakRefresh()
    if m.breakRefreshTask = invalid then return
    m.breakRefreshTask.UnobserveField("result")
    m.breakRefreshTask = invalid
end sub

sub playbackBreaksRefreshed(event as object)
    if m.breakRefreshTask = invalid or not event.GetRoSGNode().IsSameNode(m.breakRefreshTask) then return
    result = m.breakRefreshTask.result
    m.breakRefreshTask = invalid
    if result.code <> 200 or result.data = invalid or type(result.data.breaks) <> "roAssociativeArray" then return
    m.playbackBreaks = result.data.breaks
    if m.current >= 0 then updateUpNext()
end sub

sub playbackBreakSaved(event as object)
    if m.breakTask = invalid or not event.GetRoSGNode().IsSameNode(m.breakTask) then return
    result = m.breakTask.result
    m.breakTask = invalid
    data = result.data
    if result.code <> 200 or data = invalid or data.ok <> true
        message = "Couldn’t save that playback break."
        if data <> invalid and data.error <> invalid then message = data.error
        if m.nowPlaying then showPlaybackNotice("Playback break", message)
        return
    end if
    target = m.pendingBreakTarget
    scope = m.pendingBreakScope
    for each track in m.tracks
        matches = track.id = target.id
        if scope = "album" then matches = track.albumId = target.albumId
        if scope = "artist" then matches = track.artistId = target.artistId
        if matches
            previous = m.playbackBreaks[track.id]
            if previous = invalid or (previous <> 0 and previous < data.until) then m.playbackBreaks[track.id] = data.until
        end if
    end for
    if m.current >= 0 and rokuBreakUntil(m.queue[m.current]) <> invalid
        finishTrack()
    else
        updateUpNext()
    end if
    if m.nowPlaying then showPlaybackNotice("Playback break saved", "The break applies to your Roku and web queues.")
end sub

sub toggleQueueShuffle()
    m.shufflePlayback = not m.shufflePlayback
    first = m.current + 1
    remaining = []
    for index = first to m.queuePositions.Count() - 1
        remaining.Push(m.queuePositions[index])
    end for
    if m.shufflePlayback
        shuffleItems(remaining)
    else
        remaining.Sort()
    end if
    for offset = 0 to remaining.Count() - 1
        position = remaining[offset]
        m.queuePositions[first + offset] = position
        m.queue[first + offset] = m.queueSource[position]
    end for
    updateUpNext()
end sub

sub resetPlaybackProgress()
    m.progress.width = 0
    m.elapsed.text = "0:00"
    m.duration.text = ""
end sub

function playbackTime(seconds as double) as string
    whole = Int(seconds)
    minutes = Int(whole / 60)
    remainder = whole mod 60
    return minutes.ToStr() + ":" + Right("00" + remainder.ToStr(), 2)
end function

sub trackPositionChanged()
    if m.current < 0 or m.audio.position = invalid then return
    if m.audio.state <> "playing" and m.audio.state <> "paused" then return
    position = m.audio.position
    if position < 0 then return
    duration = m.audio.duration
    m.elapsed.text = playbackTime(position)
    if duration <> invalid and duration > 0
        if position > duration then position = duration
        m.progress.width = 1744 * position / duration
        m.duration.text = playbackTime(duration)
    end if
    lyricPositionChanged()
end sub

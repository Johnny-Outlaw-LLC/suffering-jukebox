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
    m.player.SetFocus(true)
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
    nextIndex = m.current + 1
    hasNext = m.current >= 0 and nextIndex < m.queue.Count()
    if not hasNext and m.skipNext.HasFocus() then m.player.SetFocus(true)
    m.skipNext.visible = hasNext
    m.nextTitle.width = 0
    m.nextTitle.text = "End of queue"
    if hasNext
        track = m.queue[nextIndex]
        m.nextTitle.text = rokuDisplayText(track.title + "  ·  " + track.artist)
        ' Leave space for the button and the row's right inset when the title overflows.
        if m.nextTitle.localBoundingRect().width > 1220 then m.nextTitle.width = 1220
    end if
end sub

sub skipUpNext()
    if not m.nowPlaying or m.current < 0 or m.current + 1 >= m.queue.Count() then return
    m.queue.Delete(m.current + 1)
    updateUpNext()
    updateHelp()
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

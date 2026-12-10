' Hearts on Now Playing. Each press is one heart, exactly like the heart button
' on the web player: it lands in the same track_reactions table, so the count
' here, the web counter and the Favorites sort all move together.
sub initHearts()
    m.heartButton = m.top.FindNode("heartButton")
    m.heartButton.ObserveField("buttonSelected", "sendHeart")
    m.heartIcon = m.top.FindNode("heartIcon")
    m.heartCount = m.top.FindNode("heartCount")
    m.heartPulse = m.top.FindNode("heartPulse")
    m.heartCounts = {}
    m.heartQueue = []
    m.heartSendTask = invalid
    m.heartLoadTask = invalid
    m.heartDeviceId = "roku-" + heartDeviceSuffix()
end sub

' GetChannelClientId can be empty on a sideloaded channel, which made every
' heart fail as "Invalid heart". Fall back to a random id kept on this Roku.
function heartDeviceSuffix() as string
    info = CreateObject("roDeviceInfo")
    id = info.GetChannelClientId()
    if id <> invalid and Len(id) >= 8 then return id
    id = m.sessionRegistry.Read("heartDeviceId")
    if Len(id) >= 8 then return id
    id = info.GetRandomUUID()
    m.sessionRegistry.Write("heartDeviceId", id)
    m.sessionRegistry.Flush()
    return id
end function

sub clearHearts()
    if m.heartSendTask <> invalid then m.heartSendTask.UnobserveField("result")
    if m.heartLoadTask <> invalid then m.heartLoadTask.UnobserveField("result")
    m.heartSendTask = invalid
    m.heartLoadTask = invalid
    m.heartCounts = {}
    m.heartQueue = []
end sub

function currentHeartTrack() as dynamic
    if not m.top.cloud or m.current < 0 or m.current >= m.queue.Count() then return invalid
    track = m.queue[m.current]
    if track.id = invalid or track.id = "" then return invalid
    return track
end function

' Presses for this track that the server has not answered yet.
function pendingHearts(trackId as string) as integer
    pending = 0
    for each press in m.heartQueue
        if press.trackId = trackId then pending = pending + 1
    end for
    if m.heartSendTask <> invalid and m.heartSendTrackId = trackId then pending = pending + 1
    return pending
end function

sub paintHearts()
    track = currentHeartTrack()
    visible = track <> invalid
    if not visible and m.heartButton.HasFocus() then m.shuffleButton.SetFocus(true)
    m.heartButton.visible = visible
    m.heartIcon.visible = visible
    m.heartCount.visible = visible
    if not visible then return
    counts = m.heartCounts[track.id]
    if counts = invalid
        m.heartCount.text = "…"
        m.heartIcon.uri = "pkg:/images/heart-outline.png"
        return
    end if
    m.heartCount.text = counts.hearts.ToStr()
    if counts.mine > 0
        m.heartIcon.uri = "pkg:/images/heart-filled.png"
    else
        m.heartIcon.uri = "pkg:/images/heart-outline.png"
    end if
end sub

sub loadHearts()
    paintHearts()
    track = currentHeartTrack()
    if track = invalid or m.top.accessKey = "" then return
    if m.heartLoadTask <> invalid then m.heartLoadTask.UnobserveField("result")
    m.heartLoadTrackId = track.id
    m.heartLoadTask = CreateObject("roSGNode", "CatalogTask")
    m.heartLoadTask.serverUrl = m.top.serverUrl
    m.heartLoadTask.path = "/api/roku/hearts?trackId=" + track.id
    m.heartLoadTask.method = "GET"
    m.heartLoadTask.accessKey = m.top.accessKey
    m.heartLoadTask.ObserveField("result", "heartsLoaded")
    m.heartLoadTask.control = "run"
end sub

sub heartsLoaded(event as object)
    if m.heartLoadTask = invalid or not event.GetRoSGNode().IsSameNode(m.heartLoadTask) then return
    result = m.heartLoadTask.result
    m.heartLoadTask = invalid
    data = result.data
    if result.code <> 200 or data = invalid or data.ok <> true then return
    ' A press still on its way would be undercounted by this answer; its own
    ' reply carries the fresher total.
    if pendingHearts(m.heartLoadTrackId) > 0 then return
    m.heartCounts[m.heartLoadTrackId] = { hearts: data.hearts, mine: data.mine }
    paintHearts()
end sub

sub sendHeart()
    track = currentHeartTrack()
    if track = invalid then return
    counts = m.heartCounts[track.id]
    if counts = invalid then counts = { hearts: 0, mine: 0 }
    counts.hearts = counts.hearts + 1
    counts.mine = counts.mine + 1
    m.heartCounts[track.id] = counts
    track.favorite = true
    m.heartPulse.control = "start"
    paintHearts()

    position = invalid
    if m.audio.position <> invalid and m.audio.position >= 0 then position = Int(m.audio.position * 1000)
    m.heartQueue.Push({ trackId: track.id, positionMs: position })
    sendNextHeart()
end sub

sub sendNextHeart()
    if m.heartSendTask <> invalid or m.heartQueue.Count() = 0 then return
    press = m.heartQueue.Shift()
    m.heartSendTrackId = press.trackId
    m.heartSendTask = CreateObject("roSGNode", "CatalogTask")
    m.heartSendTask.serverUrl = m.top.serverUrl
    m.heartSendTask.path = "/api/roku/hearts"
    m.heartSendTask.method = "POST"
    m.heartSendTask.accessKey = m.top.accessKey
    body = {}
    body.SetModeCaseSensitive()
    body["trackId"] = press.trackId
    body["deviceId"] = m.heartDeviceId
    body["positionMs"] = press.positionMs
    m.heartSendTask.requestBody = FormatJson(body)
    m.heartSendTask.ObserveField("result", "heartSaved")
    m.heartSendTask.control = "run"
end sub

sub heartSaved(event as object)
    if m.heartSendTask = invalid or not event.GetRoSGNode().IsSameNode(m.heartSendTask) then return
    result = m.heartSendTask.result
    m.heartSendTask = invalid
    trackId = m.heartSendTrackId
    data = result.data
    if result.code = 200 and data <> invalid and data.ok = true
        ' The server total, plus any presses for this song still queued.
        pending = pendingHearts(trackId)
        m.heartCounts[trackId] = { hearts: data.hearts + pending, mine: data.mine + pending }
    else
        counts = m.heartCounts[trackId]
        if counts <> invalid
            if counts.hearts > 0 then counts.hearts = counts.hearts - 1
            if counts.mine > 0 then counts.mine = counts.mine - 1
        end if
        message = "Couldn’t save that heart."
        if data <> invalid and data.error <> invalid then message = data.error
        if m.nowPlaying and m.playbackDialog = invalid then openPlaybackDialog("Heart", [message], ["Close"], "heart")
    end if
    paintHearts()
    sendNextHeart()
end sub

sub loadPlaylists()
    m.page = "playlistsLoading"
    showMenu("Playlists", "Loading…", [], 0)
    cloudRequest("playlists", "/api/roku/playlists", "GET", invalid)
end sub

sub receivePlaylists(playlists as object)
    m.playlists = []
    for each playlist in playlists
        tracks = []
        for each id in playlist.track_ids
            track = m.tracksById[id]
            if track <> invalid then tracks.Push(track)
        end for
        m.playlists.Push({ title: playlist.name, owner: playlist.owner, total: playlist.track_ids.Count(), tracks: tracks })
    end for
    showPlaylists(0)
end sub

sub showPlaylists(focusIndex as integer)
    m.page = "playlists"
    rows = []
    for each playlist in m.playlists
        title = playlist.title
        if playlist.owner <> "" then title = title + "  ·  " + playlist.owner
        title = title + "  ·  " + playlist.tracks.Count().ToStr() + " playable"
        rows.Push({ title: title })
    end for
    context = "Your playlists, shared playlists, and public playlists"
    if rows.Count() = 0 then context = "No playlists are available for this account."
    showMenu("Playlists", context, rows, focusIndex)
end sub

sub showPlaylist(playlist as object)
    m.page = "playlist"
    m.browseTracks = playlist.tracks
    count = m.browseTracks.Count()
    context = count.ToStr() + " of " + playlist.total.ToStr() + " tracks playable on Roku"
    rows = []
    if count > 0 then rows.Push({ title: "Play all", trackIndex: 0 })
    for index = 0 to count - 1
        track = m.browseTracks[index]
        rows.Push({ title: track.title + "  ·  " + track.artist, trackIndex: index })
    end for
    if count = 0 then context = "This playlist has no playable audio in your library."
    showMenu(playlist.title, context, rows, 0)
end sub

sub askSearch()
    query = ""
    if m.searchQuery <> invalid then query = m.searchQuery
    m.searchDialog = keyboardDialog("Search music", "generic", query, ["Search by song, artist, or album."], ["Search", "Cancel"])
    m.searchDialog.textEditBox.maxTextLength = 100
    m.searchDialog.ObserveField("buttonSelected", "searchButtonSelected")
    m.searchDialog.ObserveField("wasClosed", "searchDialogClosed")
    m.top.dialog = m.searchDialog
end sub

sub searchDialogClosed(event as object)
    if m.searchDialog = invalid or not event.GetRoSGNode().IsSameNode(m.searchDialog) then return
    m.searchDialog = invalid
    m.menu.SetFocus(true)
end sub

sub searchButtonSelected(event as object)
    dialog = event.GetRoSGNode()
    if m.searchDialog = invalid or not dialog.IsSameNode(m.searchDialog) then return
    query = dialog.text.Trim()
    runSearch = dialog.buttonSelected = 0 and query <> ""
    m.searchDialog = invalid
    dialog.close = true
    if runSearch
        m.searchQuery = query
        showSearchResults()
    else
        m.menu.SetFocus(true)
    end if
end sub

function musicSearch(tracks as object, query as string) as object
    terms = LCase(query).Trim().Split(" ")
    matches = []
    for each track in tracks
        haystack = LCase(track.title + " " + track.artist + " " + track.album)
        matched = true
        for each term in terms
            if term <> "" and Instr(1, haystack, term) = 0
                matched = false
                exit for
            end if
        end for
        if matched then matches.Push(track)
    end for
    return matches
end function

sub showSearchResults()
    m.page = "search"
    m.browseTracks = musicSearch(m.tracks, m.searchQuery)
    rows = [{ title: "Search again", action: "search" }]
    for index = 0 to m.browseTracks.Count() - 1
        track = m.browseTracks[index]
        rows.Push({ title: track.title + "  ·  " + track.artist, trackIndex: index })
    end for
    count = m.browseTracks.Count()
    context = count.ToStr() + " results for “" + m.searchQuery + "”"
    if count = 1 then context = "1 result for “" + m.searchQuery + "”"
    showMenu("Search results", context, rows, 0)
end sub

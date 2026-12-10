sub loadPlaylists()
    m.page = "playlistsLoading"
    showMenu("Playlists", "Loading…", [], 0)
    cloudRequest("playlists", "/api/roku/playlists", "GET", invalid)
end sub

sub initPlaylistViews()
    m.playlistGrid = m.top.FindNode("playlistGrid")
    m.playlistGrid.ObserveField("itemSelected", "selectPlaylistCover")
    m.playlistMode = m.sessionRegistry.Read("playlistView")
    if m.playlistMode <> "covers" then m.playlistMode = "details"
end sub

sub receivePlaylists(playlists as object)
    m.playlists = []
    for each playlist in playlists
        tracks = []
        for each id in playlist.track_ids
            track = m.tracksById[id]
            if track <> invalid then tracks.Push(track)
        end for
        if tracks.Count() > 0 then m.playlists.Push({ title: playlist.name, owner: playlist.owner, tracks: tracks })
    end for
    showPlaylists(0)
end sub

sub showPlaylists(focusIndex as integer)
    m.page = "playlists"
    if m.playlists.Count() = 0
        showMenu("Playlists", "No playlists have audio available on Roku.", [], 0)
        return
    end if
    if m.playlistMode = "covers"
        showMenu("Playlists", "Covers  ·  Use * to change view", [], 0)
        content = CreateObject("roSGNode", "ContentNode")
        for each playlist in m.playlists
            item = content.CreateChild("ContentNode")
            item.title = playlist.title
            item.ShortDescriptionLine2 = songCount(playlist.tracks.Count())
            item.AddFields({ covers: playlistCovers(playlist.tracks) })
        end for
        m.playlistGrid.content = content
        m.playlistGrid.jumpToItem = focusIndex
        m.playlistGrid.visible = true
        m.playlistGrid.SetFocus(true)
        updateDock()
        return
    end if
    rows = []
    for each playlist in m.playlists
        title = playlist.title
        if playlist.owner <> "" then title = title + "  ·  " + playlist.owner
        title = title + "  ·  " + songCount(playlist.tracks.Count())
        rows.Push({ title: title })
    end for
    showMenu("Playlists", "Details  ·  Use * to change view", rows, focusIndex)
end sub

function playlistCovers(tracks as object) as object
    covers = []
    seen = {}
    seen.SetModeCaseSensitive()
    for each track in tracks
        art = track.art
        if art <> invalid and Left(art, 8) = "https://" and not seen.DoesExist(art)
            covers.Push(art)
            seen[art] = true
            if covers.Count() = 9 then exit for
        end if
    end for
    ' Match the web playlist's layout tiers in playlist order.
    for each tier in [9, 8, 6, 4, 2, 1, 0]
        if covers.Count() >= tier
            while covers.Count() > tier
                covers.Pop()
            end while
            exit for
        end if
    end for
    return covers
end function

sub selectPlaylistCover()
    if m.page = "playlists" and m.playlistGrid.visible then choosePlaylist(m.playlistGrid.itemSelected)
end sub

sub choosePlaylist(index as integer)
    if index < 0 or index >= m.playlists.Count() then return
    m.playlistIndex = index
    showPlaylist(m.playlists[index])
end sub

sub showPlaylistViewOptions()
    m.playlistIndex = m.menu.itemFocused
    if m.playlistGrid.visible then m.playlistIndex = m.playlistGrid.itemFocused
    if m.playlistIndex < 0 then m.playlistIndex = 0
    m.page = "playlistView"
    rows = [{title: "Covers", action: "covers"}, {title: "Details", action: "details"}]
    if m.current >= 0 then rows.Push({title: "Now Playing", action: "nowPlaying"})
    selectedTitle = "Details"
    if m.playlistMode = "covers" then selectedTitle = "Covers"
    showMenu("Playlist view", "Current view  ·  " + selectedTitle, rows, 0)
end sub

sub savePlaylistMode(mode as string)
    m.playlistMode = mode
    m.sessionRegistry.Write("playlistView", mode)
    m.sessionRegistry.Flush()
end sub

sub showPlaylist(playlist as object)
    m.page = "playlist"
    m.browseTracks = playlist.tracks
    count = m.browseTracks.Count()
    context = songCount(count)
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
    restoreSearchFocus()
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
        restoreSearchFocus()
    end if
end sub

sub restoreSearchFocus()
    if m.homeNav.visible
        focusHomeShortcuts()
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
sub buildHomeShortcuts()
    m.homeActions = []
    if m.tracks.Count() > 0 then m.homeActions.Push({ title: "Shuffle all", action: "shuffle" })
    if m.top.cloud then m.homeActions.Push({ title: "Playlists", action: "playlists" })
    m.homeActions.Push({ title: "Search", action: "search" })
    if m.albums.Count() > 0 then m.homeActions.Push({ title: "Albums", action: "albums" })
    if m.top.cloud then m.homeActions.Push({ title: "Account", action: "account" })
    if m.current >= 0 then m.homeActions.Push({ title: "Now Playing", action: "nowPlaying" })
    labels = []
    for each action in m.homeActions
        labels.Push(action.title)
    end for
    m.homeNav.buttons = labels
end sub

sub showHome(focusIndex as integer, focusActions = false as boolean)
    m.page = "home"
    buildHomeShortcuts()
    if m.artists.Count() = 0
        showMenu("Music library", m.libraryName, m.homeActions, m.homeActionIndex)
        return
    end if
    m.homeArtistIndex = 0
    if focusIndex >= 0 and focusIndex < m.artists.Count() then m.homeArtistIndex = focusIndex
    showMenu("Artists", "", [], 0)
    cards = []
    for each artist in m.artists
        cards.Push({ title: artist.title, art: artist.art, subtitle: songCount(artist.count) })
    end for
    showCoverGrid(cards, m.homeArtistIndex, 303)
    m.homeNav.visible = true
    if focusActions then focusHomeShortcuts()
    updateDock()
    updateHelp()
end sub

sub focusHomeShortcuts()
    m.homeNav.SetFocus(true)
    m.homeNav.focusButton = m.homeActionIndex
end sub

function handleHomeNavigation(key as string) as boolean
    if m.homeNav.IsInFocusChain()
        if key = "down" or key = "back" or key = "options"
            m.coverGrid.SetFocus(true)
            return true
        end if
        if key = "left" or key = "right"
            index = m.homeNav.buttonFocused
            if key = "left" and index > 0 then m.homeNav.focusButton = index - 1
            if key = "right" and index + 1 < m.homeActions.Count() then m.homeNav.focusButton = index + 1
            return true
        end if
    else if key = "options" or (key = "up" and m.coverGrid.itemFocused < m.coverGrid.numColumns)
        focusHomeShortcuts()
        return true
    end if
    return false
end function

sub selectHomeShortcut()
    if m.page <> "home" or not m.homeNav.visible then return
    m.homeArtistIndex = m.coverGrid.itemFocused
    runHomeShortcut(m.homeNav.buttonSelected)
end sub

sub runHomeShortcut(index as integer)
    if index < 0 or index >= m.homeActions.Count() then return
    m.homeActionIndex = index
    action = m.homeActions[index].action
    if action = "shuffle"
        startQueue(shuffledTracks(), 0)
    else if action = "playlists"
        loadPlaylists()
    else if action = "search"
        askSearch()
    else if action = "albums"
        showAlbums(0)
    else if action = "account"
        showCloudAccount(m.libraryName)
    else if action = "nowPlaying"
        showNowPlaying()
    end if
end sub

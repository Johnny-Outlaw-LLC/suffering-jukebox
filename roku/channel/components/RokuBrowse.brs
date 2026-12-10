sub loadPlaylists()
    m.page = "playlistsLoading"
    m.navSection = "playlists"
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
    browsingHeader = m.libraryNav.IsInFocusChain() and m.navActions[m.navIndex].action <> "playlists"
    focusedTab = m.navIndex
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
    if browsingHeader
        m.navIndex = focusedTab
        m.navButtons[m.navIndex].SetFocus(true)
    end if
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
    m.searchFromNav = m.libraryNav.IsInFocusChain()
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
    if m.searchFromNav
        m.navButtons[m.navIndex].SetFocus(true)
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
    m.navSection = "search"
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
sub showHome(focusIndex as integer)
    m.page = "home"
    m.navSection = "artists"
    if not m.libraryReady
        m.libraryReady = true
        buildLibraryNavigation()
    end if
    if m.artists.Count() = 0
        showMenu("Artists", m.libraryName, [], 0)
        return
    end if
    m.homeArtistIndex = 0
    if focusIndex >= 0 and focusIndex < m.artists.Count() then m.homeArtistIndex = focusIndex
    showMenu("Artists", "", [], 0)
    cards = []
    for each artist in m.artists
        cards.Push({ title: artist.title, art: artist.art, subtitle: songCount(artist.count) })
    end for
    showCoverGrid(cards, m.homeArtistIndex)
end sub

sub buildLibraryNavigation()
    m.navActions = [{ title: "Artists", action: "artists" }]
    if m.albums.Count() > 0 then m.navActions.Push({ title: "Albums", action: "albums" })
    if m.top.cloud then m.navActions.Push({ title: "Playlists", action: "playlists" })
    m.navActions.Push({ title: "Search", action: "search" })
    if m.tracks.Count() > 0 then m.navActions.Push({ title: "Shuffle all", action: "shuffle" })
    if m.top.cloud then m.navActions.Push({ title: "Account", action: "account" })
    if m.current >= 0 then m.navActions.Push({ title: "Now Playing", action: "nowPlaying" })
    childCount = m.libraryNav.GetChildCount()
    if childCount > 0 then m.libraryNav.RemoveChildrenIndex(childCount, 0)
    m.navButtons = []
    for index = 0 to m.navActions.Count() - 1
        button = m.libraryNav.CreateChild("Button")
        button.text = m.navActions[index].title
        button.translation = [index * 248, 0]
        button.minWidth = 236
        button.maxWidth = 236
        button.height = 48
        button.iconUri = ""
        button.focusedIconUri = ""
        button.textFont = m.skipNext.textFont
        button.focusedTextFont = m.skipNext.focusedTextFont
        button.ObserveField("buttonSelected", "selectNavigationTab")
        m.navButtons.Push(button)
    end for
    updateNavigationTab()
end sub

sub updateNavigationTab()
    for index = 0 to m.navActions.Count() - 1
        active = m.navActions[index].action = m.navSection
        button = m.navButtons[index]
        button.showFocusFootprint = active
        button.textColor = "0xF7DCEBFF"
        if active then button.textColor = "0xF0AFCDFF"
    end for
end sub

sub focusLibraryNavigation()
    if m.page = "home" and m.coverGrid.HasFocus() then m.homeArtistIndex = m.coverGrid.itemFocused
    for index = 0 to m.navActions.Count() - 1
        if m.navActions[index].action = m.navSection
            m.navIndex = index
            exit for
        end if
    end for
    m.navButtons[m.navIndex].SetFocus(true)
end sub

function handleLibraryNavigation(key as string) as boolean
    control = activeBrowseControl()
    if m.libraryNav.IsInFocusChain()
        if key = "left" or key = "right"
            if key = "left" and m.navIndex > 0 then m.navIndex = m.navIndex - 1
            if key = "right" and m.navIndex + 1 < m.navActions.Count() then m.navIndex = m.navIndex + 1
            m.navButtons[m.navIndex].SetFocus(true)
            return true
        end if
        if key = "down" and control <> invalid
            control.SetFocus(true)
            return true
        end if
    else if key = "up"
        ' Non-wrapping native lists and grids pass Up through at their first row.
        columns = 1
        if m.coverGrid.visible then columns = m.coverGrid.numColumns
        if m.playlistGrid.visible then columns = m.playlistGrid.numColumns
        if control = invalid or control.itemFocused < columns
            focusLibraryNavigation()
            return true
        end if
    else if key = "options" and m.page = "home"
        focusLibraryNavigation()
        return true
    end if
    return false
end function

sub selectNavigationTab(event as object)
    if m.nowPlaying or not m.libraryNav.visible or not m.libraryNav.IsInFocusChain() then return
    if not event.GetRoSGNode().IsSameNode(m.navButtons[m.navIndex]) then return
    action = m.navActions[m.navIndex].action
    if action = "artists"
        showHome(m.homeArtistIndex)
    else if action = "albums"
        showAlbums(0)
    else if action = "playlists"
        loadPlaylists()
    else if action = "search"
        askSearch()
    else if action = "shuffle"
        startQueue(shuffledTracks(), 0)
    else if action = "account"
        showCloudAccount(m.libraryName)
    else if action = "nowPlaying"
        showNowPlaying()
    end if
end sub

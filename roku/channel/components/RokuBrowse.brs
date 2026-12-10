sub loadPlaylists()
    m.page = "playlistsLoading"
    m.navSection = "playlists"
    showMenu("Playlists", "Loading…", [], 0)
    cloudRequest("playlists", "/api/roku/playlists", "GET", invalid)
end sub

sub initMosaicGrid()
    m.mosaicGrid = m.top.FindNode("mosaicGrid")
    m.mosaicGrid.ObserveField("itemSelected", "selectMosaicCover")
    m.playlistMode = m.sessionRegistry.Read("playlistView")
    if m.playlistMode <> "covers" then m.playlistMode = "details"
    m.artistSort = m.sessionRegistry.Read("artistSort")
    m.playlistSort = m.sessionRegistry.Read("playlistSort")
end sub

sub receivePlaylists(playlists as object)
    browsingHeader = m.libraryNav.IsInFocusChain() and m.navActions[m.navIndex].action <> "playlists"
    focusedTab = m.navIndex
    m.playlistSource = []
    for each playlist in playlists
        tracks = []
        favoriteTracks = {}
        for each id in playlist.track_ids
            track = m.tracksById[id]
            if track <> invalid
                tracks.Push(track)
                if track.favorite = true then favoriteTracks[id] = true
            end if
        end for
        if tracks.Count() > 0
            addedAt = playlist.added_at
            if addedAt = invalid then addedAt = ""
            m.playlistSource.Push({ title: playlist.name, owner: playlist.owner, tracks: tracks, count: tracks.Count(), favorites: favoriteTracks.Count(), addedAt: addedAt })
        end if
    end for
    m.playlists = sortBrowseItems(m.playlistSource, m.playlistSort)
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
        showMenu("Playlists", "Covers  ·  " + browseSortTitle(m.playlistSort), [], 0)
        cards = []
        for each playlist in m.playlists
            cards.Push({ title: playlist.title, subtitle: songCount(playlist.tracks.Count()), covers: mosaicCovers(playlist.tracks) })
        end for
        showMosaicGrid(cards, focusIndex)
        return
    end if
    rows = []
    for each playlist in m.playlists
        title = playlist.title
        if playlist.owner <> "" then title = title + "  ·  " + playlist.owner
        title = title + "  ·  " + songCount(playlist.tracks.Count())
        rows.Push({ title: title })
    end for
    showMenu("Playlists", "Details  ·  " + browseSortTitle(m.playlistSort), rows, focusIndex)
end sub

function mosaicCovers(entries as object) as object
    covers = []
    seen = {}
    seen.SetModeCaseSensitive()
    for each entry in entries
        art = libraryArtworkUrl(entry.art)
        if art <> "" and not seen.DoesExist(art)
            covers.Push(art)
            seen[art] = true
            if covers.Count() = 9 then exit for
        end if
    end for
    ' Match the web playlist's layout tiers while keeping the source order.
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

sub showMosaicGrid(cards as object, focusIndex as integer)
    content = CreateObject("roSGNode", "ContentNode")
    for each card in cards
        item = content.CreateChild("ContentNode")
        item.title = rokuDisplayText(card.title)
        item.ShortDescriptionLine2 = rokuDisplayText(card.subtitle)
        item.AddFields({ covers: card.covers })
    end for
    m.mosaicGrid.content = content
    m.mosaicGrid.jumpToItem = focusIndex
    m.mosaicGrid.visible = true
    m.mosaicGrid.SetFocus(true)
    updateDock()
end sub

sub selectMosaicCover()
    if not m.mosaicGrid.visible then return
    if m.page = "playlists" then choosePlaylist(m.mosaicGrid.itemSelected)
    if m.page = "artist" then chooseAlbum(m.mosaicGrid.itemSelected)
end sub

sub choosePlaylist(index as integer)
    if index < 0 or index >= m.playlists.Count() then return
    m.playlistIndex = index
    showPlaylist(m.playlists[index])
end sub

sub showPlaylistViewOptions()
    m.playlistIndex = activeBrowseControl().itemFocused
    if m.playlistIndex < 0 then m.playlistIndex = 0
    m.page = "playlistView"
    rows = [{title: "Covers", action: "covers"}, {title: "Details", action: "details"}]
    rows.Append(browseSortChoices())
    if m.current >= 0 then rows.Push({title: "Now Playing", action: "nowPlaying"})
    selectedTitle = "Details"
    if m.playlistMode = "covers" then selectedTitle = "Covers"
    showMenu("Playlist view", selectedTitle + "  ·  " + browseSortTitle(m.playlistSort), rows, 0)
end sub

function browseSortChoices() as object
    return [
        { title: "Default Order", action: "sort:default" }
        { title: "Most Tracks", action: "sort:tracks" }
        { title: "Favorites", action: "sort:favorites" }
        { title: "Most Recently Added", action: "sort:recent" }
    ]
end function

function browseSortTitle(mode as string) as string
    for each choice in browseSortChoices()
        if choice.action = "sort:" + mode then return choice.title
    end for
    return "Default Order"
end function

function sortBrowseItems(items as object, mode as string) as object
    if mode <> "tracks" and mode <> "favorites" and mode <> "recent" then return items
    ranked = []
    byKey = {}
    for index = 0 to items.Count() - 1
        item = items[index]
        if mode = "recent"
            value = item.addedAt
        else
            count = item.count
            if mode = "favorites" then count = item.favorites
            value = Right("0000000000" + StrI(count).Trim(), 10)
        end if
        ' Keep the existing order when two cards have the same count or date.
        tie = Right("00000000" + StrI(items.Count() - index).Trim(), 8)
        key = value + Chr(1) + tie
        ranked.Push(key)
        byKey[key] = item
    end for
    ranked.Sort()
    ordered = []
    for index = ranked.Count() - 1 to 0 step -1
        ordered.Push(byKey[ranked[index]])
    end for
    return ordered
end function

sub showArtistSortOptions()
    if m.coverGrid.HasFocus() and m.coverGrid.itemFocused >= 0 then m.homeArtistIndex = m.coverGrid.itemFocused
    m.page = "artistSort"
    choices = browseSortChoices()
    selected = 0
    for index = 0 to choices.Count() - 1
        if choices[index].action = "sort:" + m.artistSort then selected = index
    end for
    showMenu("Sort Artists", browseSortTitle(m.artistSort), choices, selected)
end sub

sub selectBrowseSort(kind as string, action as string)
    mode = Mid(action, 6)
    if kind = "artist"
        m.artistSort = mode
        m.artists = sortBrowseItems(m.artistSource, mode)
        showHome(0)
    else
        m.playlistSort = mode
        m.playlists = sortBrowseItems(m.playlistSource, mode)
        m.playlistIndex = 0
        showPlaylists(0)
    end if
    m.sessionRegistry.Write(kind + "Sort", mode)
    m.sessionRegistry.Flush()
end sub

sub savePlaylistMode(mode as string)
    m.playlistMode = mode
    m.sessionRegistry.Write("playlistView", mode)
    m.sessionRegistry.Flush()
end sub

function queueStartRows() as object
    return [
        { title: "Shuffle All", action: "shuffle", trackIndex: 0 }
        { title: "Play All", action: "play", trackIndex: 0 }
    ]
end function

sub showPlaylist(playlist as object)
    m.page = "playlist"
    m.browseTracks = playlist.tracks
    count = m.browseTracks.Count()
    context = songCount(count)
    rows = []
    if count > 0 then rows.Append(queueStartRows())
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
    terms = LCase(rokuDisplayText(query)).Trim().Split(" ")
    matches = []
    for each track in tracks
        haystack = LCase(rokuDisplayText(track.title + " " + track.artist + " " + track.album))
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
    showMenu("Artists", browseSortTitle(m.artistSort), [], 0)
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
    m.navLabels = []
    for index = 0 to m.navActions.Count() - 1
        left = index * 248
        button = m.libraryNav.CreateChild("Button")
        button.text = m.navActions[index].title
        button.translation = [left, 0]
        button.minWidth = 236
        button.maxWidth = 236
        button.height = 56
        button.iconUri = ""
        button.focusedIconUri = ""
        button.textColor = "0x00000000"
        button.focusedTextColor = "0x00000000"
        button.focusBitmapUri = "pkg:/images/navigation-focus.png"
        button.ObserveField("buttonSelected", "selectNavigationTab")
        m.navButtons.Push(button)

        label = m.libraryNav.CreateChild("Label")
        label.text = button.text
        label.translation = [left + 18, 5]
        label.width = 200
        label.height = 46
        label.horizAlign = "center"
        label.vertAlign = "center"
        label.font = m.skipNext.textFont
        m.navLabels.Push(label)
    end for
    updateNavigationTab()
end sub

sub updateNavigationTab()
    for index = 0 to m.navActions.Count() - 1
        active = m.navActions[index].action = m.navSection
        m.navButtons[index].showFocusFootprint = active
        label = m.navLabels[index]
        label.color = "0xF7DCEBFF"
        if active then label.color = "0xF0AFCDFF"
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
        if m.mosaicGrid.visible then columns = m.mosaicGrid.numColumns
        if control = invalid or control.itemFocused < columns
            focusLibraryNavigation()
            return true
        end if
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
        startQueue(m.tracks, 0, true, false)
    else if action = "account"
        showCloudAccount(m.libraryName)
    else if action = "nowPlaying"
        showNowPlaying()
    end if
end sub

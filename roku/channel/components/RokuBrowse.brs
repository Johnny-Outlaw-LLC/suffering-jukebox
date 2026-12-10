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
    m.artistBrowseView = m.sessionRegistry.Read("artistBrowseView")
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
    updateHelp()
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

function browseSortChoices(defaultTitle = "Default Order" as string) as object
    return [
        { title: defaultTitle, action: "sort:default" }
        { title: "Most Tracks", action: "sort:tracks" }
        { title: "Favorites", action: "sort:favorites" }
        { title: "Most Recently Added", action: "sort:recent" }
    ]
end function

function browseSortTitle(mode as string, defaultTitle = "Default Order" as string) as string
    for each choice in browseSortChoices(defaultTitle)
        if choice.action = "sort:" + mode then return choice.title
    end for
    return defaultTitle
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

sub showBrowseSortOptions(title as string, mode as string, defaultTitle = "Default Order" as string)
    choices = browseSortChoices(defaultTitle)
    selected = 0
    for index = 0 to choices.Count() - 1
        if choices[index].action = "sort:" + mode then selected = index
    end for
    showMenu(title, browseSortTitle(mode, defaultTitle), choices, selected)
end sub

sub updateBrowseOptions()
    title = ""
    viewTitle = ""
    if m.libraryReady
        if m.page = "playlists" and m.playlists.Count() > 0
            title = "Sort"
            viewTitle = "View Thumbnails"
            if m.playlistMode = "covers" then viewTitle = "View List"
        else if m.page = "home" and m.artists.Count() > 0
            title = "Sort"
            viewTitle = "View List"
            if m.artistBrowseView = "details" then viewTitle = "View Thumbnails"
        else if m.page = "albums" and m.albums.Count() > 0
            title = "Sort"
            viewTitle = "View List"
            if m.albumBrowseView = "details" then viewTitle = "View Thumbnails"
        else if m.page = "artist"
            title = "View Options"
        end if
    end if
    left = 1600
    if viewTitle <> "" then left = 1310
    m.browseOptions.translation = [left, 266]
    m.browseOptionsLabel.translation = m.browseOptions.translation
    m.browseOptions.text = title
    m.browseOptionsLabel.text = title
    m.browseOptions.visible = title <> ""
    m.browseOptionsLabel.visible = m.browseOptions.visible
    m.browseView.text = viewTitle
    m.browseViewLabel.text = viewTitle
    m.browseView.visible = viewTitle <> ""
    m.browseViewLabel.visible = m.browseView.visible
end sub

sub selectBrowseOptions()
    if m.nowPlaying or not m.browseOptions.visible or not m.browseOptions.HasFocus() then return
    if m.page = "playlists"
        m.playlistIndex = activeBrowseIndex()
        m.page = "playlistSort"
        showBrowseSortOptions("Sort Playlists", m.playlistSort)
    else if m.page = "home"
        m.homeArtistIndex = activeBrowseIndex()
        m.page = "artistSort"
        showBrowseSortOptions("Sort Artists", m.artistSort)
    else if m.page = "albums"
        m.albumIndex = activeBrowseIndex()
        m.page = "albumSort"
        showBrowseSortOptions("Sort Albums", m.albumSort, "Release Date")
    else
        showAlbumViewOptions()
    end if
end sub

function activeBrowseIndex() as integer
    control = activeBrowseControl()
    if control = invalid or control.itemFocused < 0 then return 0
    return control.itemFocused
end function

sub toggleBrowseView()
    if m.nowPlaying or not m.browseView.visible or not m.browseView.HasFocus() then return
    index = activeBrowseIndex()
    if m.page = "home"
        mode = "details"
        if m.artistBrowseView = "details" then mode = "covers"
        m.artistBrowseView = mode
        m.sessionRegistry.Write("artistBrowseView", mode)
        m.sessionRegistry.Flush()
        showHome(index)
    else if m.page = "albums"
        mode = "details"
        if m.albumBrowseView = "details" then mode = "covers"
        m.albumBrowseView = mode
        m.sessionRegistry.Write("albumBrowseView", mode)
        m.sessionRegistry.Flush()
        showAlbums(index)
    else if m.page = "playlists"
        mode = "details"
        if m.playlistMode = "details" then mode = "covers"
        savePlaylistMode(mode)
        showPlaylists(index)
    end if
    m.browseView.SetFocus(true)
    updateHelp()
end sub

sub selectBrowseSort(kind as string, action as string)
    mode = Mid(action, 6)
    if kind = "artist"
        m.artistSort = mode
        m.artists = sortBrowseItems(m.artistSource, mode)
        showHome(0)
    else if kind = "album"
        m.albumSort = mode
        m.albums = sortBrowseItems(m.albumSource, mode)
        m.albumIndex = 0
        showAlbums(0)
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

sub initSearch()
    m.searchPanel = m.top.FindNode("searchPanel")
    m.searchKeyboard = m.top.FindNode("searchKeyboard")
    m.searchTimer = m.top.FindNode("searchTimer")
    m.searchStatus = m.top.FindNode("searchStatus")
    m.searchKeyboard.textEditBox.maxTextLength = 100
    m.searchKeyboard.keyGrid.horizWrap = false
    m.searchKeyboard.keyGrid.vertWrap = false
    m.searchKeyboard.ObserveField("text", "searchTextChanged")
    m.searchTimer.ObserveField("fire", "updateSearchResults")
end sub

sub showSearch()
    m.page = "search"
    m.navSection = "search"
    showMenu("Search", "Search by song, artist, or album", [], 0)
    updateSearchResults()
    focusSearchKeyboard()
end sub

sub focusSearchKeyboard()
    m.searchKeyboard.keyGrid.SetFocus(true)
    updateHelp()
end sub

sub searchTextChanged()
    if m.page <> "search" then return
    m.searchTimer.control = "stop"
    m.searchTimer.control = "start"
end sub

function musicSearch(tracks as object, query as string) as object
    matches = []
    query = LCase(rokuDisplayText(query)).Trim()
    if query = "" then return matches
    terms = query.Split(" ")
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

sub updateSearchResults()
    if m.page <> "search" then return
    query = m.searchKeyboard.text.Trim()
    m.browseTracks = musicSearch(m.tracks, query)
    rows = []
    for index = 0 to m.browseTracks.Count() - 1
        track = m.browseTracks[index]
        rows.Push({ title: track.title + "  ·  " + track.artist, trackIndex: index })
    end for
    count = m.browseTracks.Count()
    m.searchStatus.text = count.ToStr() + " results"
    if count = 1 then m.searchStatus.text = "1 result"
    if query = "" then m.searchStatus.text = ""
    if query <> "" and count = 0 then m.searchStatus.text = "No songs found"
    setMenuRows(rows, 0)
    if count = 0 and m.menu.HasFocus() then focusSearchKeyboard()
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
    if m.artistBrowseView = "details"
        rows = []
        for each artist in m.artists
            rows.Push({ title: artist.title + "  ·  " + songCount(artist.count) })
        end for
        showMenu("Artists", browseSortTitle(m.artistSort), rows, m.homeArtistIndex)
        return
    end if
    showMenu("Artists", browseSortTitle(m.artistSort), [], 0)
    cards = []
    for each artist in m.artists
        cards.Push({ title: artist.title, art: artist.art, subtitle: songCount(artist.count) })
    end for
    showCoverGrid(cards, m.homeArtistIndex)
end sub

sub chooseArtist(index as integer)
    if index < 0 or index >= m.artists.Count() then return
    m.homeArtistIndex = index
    m.artist = m.artists[index].title
    showArtist(0)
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
    control = activeBrowseControl()
    if m.page = "home" and control <> invalid and control.HasFocus() then m.homeArtistIndex = activeBrowseIndex()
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
    if m.page = "search"
        if key = "down" and m.libraryNav.IsInFocusChain()
            focusSearchKeyboard()
            return true
        else if m.searchKeyboard.IsInFocusChain()
            if key = "right" and control <> invalid
                control.SetFocus(true)
                updateHelp()
            else if key = "up"
                focusLibraryNavigation()
                updateHelp()
            else if key <> "right"
                return false
            end if
            return true
        else if key = "left" and m.menu.HasFocus()
            focusSearchKeyboard()
            return true
        end if
    end if
    if m.libraryNav.IsInFocusChain()
        if key = "left" or key = "right"
            if key = "left" and m.navIndex > 0 then m.navIndex = m.navIndex - 1
            if key = "right" and m.navIndex + 1 < m.navActions.Count() then m.navIndex = m.navIndex + 1
            m.navButtons[m.navIndex].SetFocus(true)
            return true
        end if
        if key = "down" and control <> invalid
            if m.browseOptions.visible
                m.browseOptions.SetFocus(true)
            else
                control.SetFocus(true)
            end if
            updateHelp()
            return true
        end if
    else if m.browseOptions.HasFocus() or m.browseView.HasFocus()
        if key = "up"
            focusLibraryNavigation()
            updateHelp()
            return true
        else if key = "down" and control <> invalid
            control.SetFocus(true)
            updateHelp()
            return true
        else if key = "right" and m.browseOptions.HasFocus() and m.browseView.visible
            m.browseView.SetFocus(true)
            updateHelp()
            return true
        else if key = "left" and m.browseView.HasFocus()
            m.browseOptions.SetFocus(true)
            updateHelp()
            return true
        end if
    else if key = "up"
        ' Non-wrapping native lists and grids pass Up through at their first row.
        columns = 1
        if m.coverGrid.visible then columns = m.coverGrid.numColumns
        if m.mosaicGrid.visible then columns = m.mosaicGrid.numColumns
        if control = invalid or control.itemFocused < columns
            if m.browseOptions.visible
                m.browseOptions.SetFocus(true)
            else
                focusLibraryNavigation()
            end if
            updateHelp()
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
        showSearch()
    else if action = "shuffle"
        startQueue(m.tracks, 0, true, false)
    else if action = "account"
        showCloudAccount(m.libraryName)
    else if action = "nowPlaying"
        showNowPlaying()
    end if
end sub

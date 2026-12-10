sub initAlbums()
    m.coverGrid = m.top.FindNode("coverGrid")
    m.coverGrid.ObserveField("itemSelected", "selectCover")
    m.albumMode = m.sessionRegistry.Read("albumView")
    if m.albumMode <> "details" then m.albumMode = "art"
    m.artistMode = m.sessionRegistry.Read("artistView")
    if m.artistMode <> "tracks" then m.artistMode = "albums"
    ' The Albums tab sorts and switches views like Artists does.
    m.albumSort = m.sessionRegistry.Read("albumSort")
    m.albumBrowseView = m.sessionRegistry.Read("albumBrowseView")
    m.albums = []
    m.albumSource = []
end sub

function songCount(count as integer) as string
    if count = 1 then return "1 track"
    return count.ToStr() + " tracks"
end function

function albumIndex(tracks as object) as object
    albums = []
    byName = {}
    byName.SetModeCaseSensitive()
    for each track in tracks
        key = track.artist + Chr(1) + track.album
        if track.albumId <> invalid and track.albumId <> "" then key = track.albumId
        album = byName[key]
        if album = invalid
            title = track.album
            if title = "" then title = "Singles and other tracks"
            album = { title: title, artist: track.artist, art: track.art, count: 0, favorites: 0, addedAt: "",
                releaseDate: "", tracks: [], key: key }
            byName[key] = album
            albums.Push(album)
        end if
        album.count = album.count + 1
        album.tracks.Push(track)
        if track.releaseDate <> invalid and track.releaseDate <> ""
            if album.releaseDate = "" or track.releaseDate < album.releaseDate then album.releaseDate = track.releaseDate
        end if
        if track.favorite = true then album.favorites = album.favorites + 1
        if track.addedAt <> invalid and track.addedAt > album.addedAt then album.addedAt = track.addedAt
        if (album.art = invalid or album.art = "") and track.art <> invalid then album.art = track.art
    end for
    return albums
end function

function albumsByRelease(albums as object) as object
    keys = []
    byKey = {}
    byKey.SetModeCaseSensitive()
    separator = Chr(1)
    for each album in albums
        date = album.releaseDate
        if date = "" then date = "9999-99-99"
        key = date + separator + LCase(album.title) + separator + LCase(album.artist) + separator + album.key
        keys.Push(key)
        byKey[key] = album
    end for
    keys.Sort()
    sorted = []
    for each key in keys
        sorted.Push(byKey[key])
    end for
    return sorted
end function

sub rebuildAlbumIndex()
    albums = albumIndex(m.tracks)
    m.artistSource = artistIndex(albums)
    m.artists = sortBrowseItems(m.artistSource, m.artistSort)
    ' albumSource keeps release order for artist pages; albums is the Albums tab's sort.
    m.albumSource = albumsByRelease(albums)
    m.albums = sortBrowseItems(m.albumSource, m.albumSort)
end sub

function artistIndex(albums as object) as object
    artists = []
    byName = {}
    byName.SetModeCaseSensitive()
    for each album in albums
        artist = byName[album.artist]
        if artist = invalid
            artist = { title: album.artist, art: album.art, count: 0, favorites: 0, addedAt: "" }
            byName[album.artist] = artist
            artists.Push(artist)
        end if
        artist.count = artist.count + album.count
        if album.favorites <> invalid then artist.favorites = artist.favorites + album.favorites
        if album.addedAt <> invalid and album.addedAt > artist.addedAt then artist.addedAt = album.addedAt
        if (artist.art = invalid or artist.art = "") and album.art <> invalid then artist.art = album.art
    end for
    return artists
end function

sub showAlbums(focusIndex as integer)
    m.page = "albums"
    m.navSection = "albums"
    m.albumRows = m.albums
    if focusIndex < 0 or focusIndex >= m.albums.Count() then focusIndex = 0
    sortTitle = browseSortTitle(m.albumSort, "Release Date")
    if m.albumBrowseView = "details"
        rows = []
        for each album in m.albums
            rows.Push({ title: album.title + "  ·  " + album.artist + "  ·  " + songCount(album.count) })
        end for
        showMenu("Albums", sortTitle, rows, focusIndex)
        return
    end if
    showMenu("Albums", sortTitle, [], 0)
    cards = []
    for each album in m.albums
        cards.Push({ title: album.title, art: album.art, subtitle: album.artist })
    end for
    showCoverGrid(cards, focusIndex)
end sub

function tracksForArtist(albums as object, artist as string) as object
    matches = []
    for each album in albums
        if album.artist = artist then matches.Append(album.tracks)
    end for
    return matches
end function

sub showArtistTracks(focusIndex as integer)
    m.browseTracks = tracksForArtist(m.albumSource, m.artist)
    rows = []
    if m.browseTracks.Count() > 0 then rows.Append(queueStartRows())
    for index = 0 to m.browseTracks.Count() - 1
        track = m.browseTracks[index]
        label = track.title
        if track.album <> "" then label = label + "  ·  " + track.album
        rows.Push({ title: label, trackIndex: index })
    end for
    context = "All Tracks  ·  " + songCount(m.browseTracks.Count())
    showMenu(m.artist, context, rows, focusIndex)
end sub

sub showAlbumCollection(title as string, albums as object, focusIndex as integer)
    m.albumRows = albums
    mode = "Album Art"
    if m.albumMode = "details" then mode = "Details"
    context = mode
    if m.page = "artist" then context = "Albums  ·  " + context
    if m.albumMode = "details"
        rows = []
        for each album in albums
            label = album.title
            if album.action = invalid then label = label + "  ·  " + album.artist + "  ·  " + songCount(album.count)
            rows.Push({ title: label })
        end for
        showMenu(title, context, rows, focusIndex)
    else if m.page = "artist"
        showMenu(title, context, [], 0)
        showMosaicGrid(artistAlbumCards(albums), focusIndex)
    else
        showMenu(title, context, [], 0)
        cards = []
        for each album in albums
            cards.Push({ title: album.title, art: album.art, subtitle: album.artist })
        end for
        showCoverGrid(cards, focusIndex)
    end if
end sub

function artistAlbumCards(albums as object) as object
    ' Collect the collage before iterating again because Roku arrays share an enumeration cursor.
    covers = mosaicCovers(albums)
    if covers.Count() = 0 then covers = ["pkg:/images/shuffle.png"]
    cards = []
    for each album in albums
        if album.action = "shuffleArtist"
            cards.Push({ title: album.title, subtitle: "", covers: ["pkg:/images/shuffle.png"] })
        else if album.action = "playArtist"
            cards.Push({ title: album.title, subtitle: "", covers: covers })
        else
            cards.Push({ title: album.title, subtitle: songCount(album.count), covers: [libraryArt(album.art)] })
        end if
    end for
    return cards
end function

sub showCoverGrid(cards as object, focusIndex as integer)
    content = CreateObject("roSGNode", "ContentNode")
    for each card in cards
        item = content.CreateChild("ContentNode")
        item.HDPosterUrl = libraryArt(card.art)
        item.SDPosterUrl = item.HDPosterUrl
        item.ShortDescriptionLine1 = rokuDisplayText(card.title)
        item.ShortDescriptionLine2 = rokuDisplayText(card.subtitle)
    end for
    m.coverGrid.content = content
    m.coverGrid.jumpToItem = focusIndex
    m.coverGrid.visible = true
    m.coverGrid.SetFocus(true)
    updateDock()
    updateHelp()
end sub

sub selectCover()
    if not m.coverGrid.visible then return
    index = m.coverGrid.itemSelected
    if m.page = "home"
        chooseArtist(index)
    else if m.page = "albums"
        chooseAlbum(index)
    end if
end sub

sub chooseAlbum(index as integer)
    if index < 0 or index >= m.albumRows.Count() then return
    selected = m.albumRows[index]
    if selected.action = "playArtist" or selected.action = "shuffleArtist"
        startQueue(tracksForArtist(m.albumSource, m.artist), 0, selected.action = "shuffleArtist", false)
    else
        m.albumReturn = m.page
        m.albumIndex = index
        m.artist = selected.artist
        showAlbum(selected)
    end if
end sub

sub showAlbumViewOptions()
    m.albumReturn = m.page
    m.albumIndex = activeBrowseControl().itemFocused
    if m.albumIndex < 0 then m.albumIndex = 0
    m.page = "albumView"
    rows = []
    focusIndex = 0
    if m.albumMode = "details" then focusIndex = 1
    selectedTitle = "Album Art"
    if focusIndex = 1 then selectedTitle = "Details"
    if m.albumReturn = "artist"
        rows.Push({ title: "Albums", action: "albums" })
        rows.Push({ title: "All Tracks", action: "tracks" })
        focusIndex = 0
        selectedTitle = "Albums  ·  " + selectedTitle
        if m.artistMode = "tracks"
            focusIndex = 1
            selectedTitle = "All Tracks"
        end if
    end if
    rows.Push({ title: "Album Art", action: "art" })
    rows.Push({ title: "Details", action: "details" })
    if m.current >= 0 then rows.Push({ title: "Now playing", action: "nowPlaying" })
    showMenu("View options", "Current view  ·  " + selectedTitle, rows, focusIndex)
end sub

sub selectAlbumViewOption(action as string)
    if action = "nowPlaying"
        returnToAlbums()
        showNowPlaying()
        return
    end if
    if m.albumReturn = "artist"
        mode = "albums"
        if action = "tracks" then mode = "tracks"
        if mode <> m.artistMode
            m.artistMode = mode
            m.albumIndex = 0
            m.sessionRegistry.Write("artistView", mode)
            m.sessionRegistry.Flush()
        end if
    end if
    if action = "art" or action = "details" then saveAlbumMode(action)
    returnToAlbums()
end sub

sub saveAlbumMode(mode as string)
    m.albumMode = mode
    m.sessionRegistry.Write("albumView", mode)
    m.sessionRegistry.Flush()
end sub

sub returnToAlbums()
    if m.albumReturn = "albums"
        showAlbums(m.albumIndex)
    else
        showArtist(m.albumIndex)
    end if
end sub

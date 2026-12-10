sub initAlbums()
    m.albumGrid = m.top.FindNode("albumGrid")
    m.albumGrid.ObserveField("itemSelected", "selectAlbumCover")
    m.albumMode = m.sessionRegistry.Read("albumView")
    if m.albumMode <> "details" then m.albumMode = "art"
    m.albums = []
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
        album = byName[key]
        if album = invalid
            title = track.album
            if title = "" then title = "Singles and other tracks"
            album = { title: title, album: track.album, artist: track.artist, art: track.art, count: 0 }
            byName[key] = album
            albums.Push(album)
        end if
        album.count = album.count + 1
        if (album.art = invalid or album.art = "") and track.art <> invalid then album.art = track.art
    end for
    return albums
end function

sub rebuildAlbumIndex()
    m.albums = albumIndex(m.tracks)
end sub

sub showAlbums(focusIndex as integer)
    m.page = "albums"
    showAlbumCollection("Albums", m.albums, focusIndex)
end sub

sub showAlbumCollection(title as string, albums as object, focusIndex as integer)
    m.albumRows = albums
    mode = "Album Art"
    if m.albumMode = "details" then mode = "Details"
    context = mode + "  ·  Use * to change view"
    if m.albumMode = "details"
        rows = []
        for each album in albums
            label = album.title
            if album.action <> "playArtist" then label = label + "  ·  " + album.artist + "  ·  " + songCount(album.count)
            rows.Push({ title: label })
        end for
        showMenu(title, context, rows, focusIndex)
    else
        showMenu(title, context, [], 0)
        content = CreateObject("roSGNode", "ContentNode")
        for each album in albums
            item = content.CreateChild("ContentNode")
            item.HDPosterUrl = libraryArt(album.art)
            item.SDPosterUrl = item.HDPosterUrl
            item.ShortDescriptionLine1 = album.title
            item.ShortDescriptionLine2 = album.artist
            if album.action <> "playArtist" and m.page = "artist" then item.ShortDescriptionLine2 = songCount(album.count)
        end for
        m.albumGrid.content = content
        m.albumGrid.jumpToItem = focusIndex
        m.albumGrid.visible = true
        m.albumGrid.SetFocus(true)
        updateDock()
    end if
end sub

sub selectAlbumCover()
    if m.albumGrid.visible then chooseAlbum(m.albumGrid.itemSelected)
end sub

sub chooseAlbum(index as integer)
    if index < 0 or index >= m.albumRows.Count() then return
    selected = m.albumRows[index]
    if selected.action = "playArtist"
        tracks = []
        for each track in m.tracks
            if track.artist = m.artist then tracks.Push(track)
        end for
        startQueue(tracks, 0)
    else
        m.albumReturn = m.page
        m.albumIndex = index
        m.artist = selected.artist
        m.album = selected.album
        m.albumTitle = selected.title
        showAlbum()
    end if
end sub

sub showAlbumViewOptions()
    m.albumReturn = m.page
    if m.albumGrid.visible
        m.albumIndex = m.albumGrid.itemFocused
    else
        m.albumIndex = m.menu.itemFocused
    end if
    if m.albumIndex < 0 then m.albumIndex = 0
    m.page = "albumView"
    selectedTitle = "Album Art"
    if m.albumMode = "details" then selectedTitle = "Details"
    rows = [{ title: "Album Art", action: "art" }, { title: "Details", action: "details" }]
    if m.current >= 0 then rows.Push({ title: "Now playing", action: "nowPlaying" })
    showMenu("Album view", "Current view  ·  " + selectedTitle, rows, 0)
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

sub init()
    m.ring = m.top.FindNode("focusRing")
    m.title = m.top.FindNode("title")
    m.subtitle = m.top.FindNode("subtitle")
    m.tiles = m.top.FindNode("tiles")
    m.posters = []
end sub

sub renderCover()
    item = m.top.itemContent
    if item = invalid then return
    m.title.text = item.title
    m.subtitle.text = item.ShortDescriptionLine2
    covers = item.covers
    if covers = invalid or covers.Count() = 0 then covers = ["pkg:/images/library.jpg"]
    count = covers.Count()
    columns = 1
    if count = 2 or count = 4 then columns = 2
    if count = 6 or count = 9 then columns = 3
    if count = 8 then columns = 4
    rows = count / columns
    columnWidth = 220 / columns
    rowHeight = 220 / rows
    while m.posters.Count() < count
        poster = m.tiles.CreateChild("Poster")
        poster.loadDisplayMode = "scaleToZoom"
        poster.failedBitmapUri = "pkg:/images/library.jpg"
        m.posters.Push(poster)
    end while
    for index = 0 to m.posters.Count() - 1
        poster = m.posters[index]
        poster.visible = index < count
        if poster.visible
            poster.translation = [columnWidth * (index mod columns), rowHeight * Int(index / columns)]
            poster.width = columnWidth - 2
            poster.height = rowHeight - 2
            poster.loadWidth = Int(columnWidth)
            poster.loadHeight = Int(rowHeight)
            poster.uri = covers[index]
        else
            poster.uri = ""
        end if
    end for
end sub

sub updateFocus()
    m.ring.opacity = m.top.focusPercent
end sub

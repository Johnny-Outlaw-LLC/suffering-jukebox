sub init()
    m.ring = m.top.FindNode("focusRing")
    m.title = m.top.FindNode("title")
    m.subtitle = m.top.FindNode("subtitle")
    tiles = m.top.FindNode("tiles")
    m.posters = []
    for index = 0 to 8
        poster = tiles.CreateChild("Poster")
        poster.loadDisplayMode = "scaleToZoom"
        poster.failedBitmapUri = "pkg:/images/library.jpg"
        poster.visible = false
        m.posters.Push(poster)
    end for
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
    columnWidth = 234 / columns
    rowHeight = 234 / rows
    for index = 0 to 8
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

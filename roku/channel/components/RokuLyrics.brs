' Lyric text sizes in pixels, smallest to largest. Index 1 is the original size.
function lyricSizes() as object
    return [
        { name: "Small", px: 30 },
        { name: "Default", px: 36 },
        { name: "Large", px: 44 },
        { name: "Larger", px: 54 },
        { name: "Largest", px: 66 }
    ]
end function

' Each row holds up to two wrapped lines inside the lyrics area.
function lyricRowLayout(px as integer, areaHeight as integer) as object
    height = px * 2 + 1
    pitch = height + 2
    rows = Int((areaHeight + 2) / pitch)
    if rows < 1 then rows = 1
    return { height: height, pitch: pitch, rows: rows }
end function

function lyricFont(uri as string, px as integer) as object
    holder = CreateObject("roSGNode", "Label")
    holder.font = uri
    font = holder.font
    font.size = px
    return font
end function

sub initLyrics()
    m.lyricsPanel = m.top.FindNode("lyricsPanel")
    m.lyricsTitle = m.top.FindNode("lyricsTitle")
    m.lyricsBadge = m.top.FindNode("lyricsBadge")
    m.lyricsScrollbar = m.top.FindNode("lyricsScrollbar")
    m.lyricsScrollRail = m.top.FindNode("lyricsScrollRail")
    m.lyricsScrollThumb = m.top.FindNode("lyricsScrollThumb")
    m.lyricLabels = []
    m.lyricSize = 1
    saved = m.sessionRegistry.Read("lyricsSize")
    if saved <> ""
        index = saved.ToInt()
        if index >= 0 and index < lyricSizes().Count() then m.lyricSize = index
    end if
    m.lyricsFocused = false
    layoutLyrics()
    clearLyrics()
end sub

' Rebuild the lyric rows for the current text size.
sub layoutLyrics()
    size = lyricSizes()[m.lyricSize]
    layout = lyricRowLayout(size.px, 373)
    m.lyricFont = lyricFont("font:SmallSystemFont", size.px)
    m.lyricActiveFont = lyricFont("font:SmallBoldSystemFont", size.px)
    for each label in m.lyricLabels
        m.lyricsPanel.RemoveChild(label)
    end for
    m.lyricLabels = []
    for index = 0 to layout.rows - 1
        label = CreateObject("roSGNode", "Label")
        label.translation = [0, 56 + index * layout.pitch]
        label.width = 995
        label.height = layout.height
        label.wrap = true
        label.maxLines = 2
        label.font = m.lyricFont
        m.lyricsPanel.AppendChild(label)
        m.lyricLabels.Push(label)
    end for
end sub

' Keep the sung line a little above the middle of the visible rows.
function lyricLeadRows() as integer
    return Int((m.lyricLabels.Count() - 1) / 2)
end function

sub changeLyricSize(stepSize as integer)
    index = m.lyricSize + stepSize
    if index < 0 or index >= lyricSizes().Count() then return
    m.lyricSize = index
    m.sessionRegistry.Write("lyricsSize", index.ToStr())
    m.sessionRegistry.Flush()
    layoutLyrics()
    if m.lyricsTimed and m.activeLyric >= 0
        m.lyricOffset = m.activeLyric - lyricLeadRows()
    end if
    m.lyricOffset = boundedLyricOffset(m.lyricOffset, m.lyrics.Count(), m.lyricLabels.Count())
    paintLyrics()
end sub

sub paintLyricsTitle()
    m.lyricsTitle.text = "Lyrics"
    if m.lyricsFocused then m.lyricsTitle.text = "Lyrics  ·  Text size: " + lyricSizes()[m.lyricSize].name
end sub

sub clearLyrics()
    if m.lyricsFocused = true then m.player.SetFocus(true)
    m.lyricsFocused = false
    m.lyricsPanel.visible = false
    m.lyrics = []
    m.lyricsTimed = false
    m.lyricOffset = 0
    m.activeLyric = -1
    paintLyricsTitle()
end sub

sub loadLyrics(data as dynamic)
    if data = invalid or type(data.lines) <> "roArray" then return
    if data.lines.Count() = 0 then return
    m.lyrics = data.lines
    m.lyricsTimed = data.timed = true
    m.lyricsPanel.visible = true
    m.lyricsBadge.visible = not m.lyricsTimed
    paintLyrics()
    updateHelp()
end sub

function currentLyricIndex(lines as object, position as double) as integer
    active = -1
    for index = 0 to lines.Count() - 1
        if lines[index].t > position then exit for
        active = index
    end for
    return active
end function

function boundedLyricOffset(offset as integer, total as integer, rows as integer) as integer
    if offset > total - rows then offset = total - rows
    if offset < 0 then offset = 0
    return offset
end function

sub lyricPositionChanged()
    if not m.lyricsTimed or not m.lyricsPanel.visible or m.audio.position = invalid then return
    if m.audio.state <> "playing" and m.audio.state <> "paused" then return
    active = currentLyricIndex(m.lyrics, m.audio.position)
    if active = m.activeLyric then return
    m.activeLyric = active
    if m.lyricsFocused then return
    m.lyricOffset = boundedLyricOffset(active - lyricLeadRows(), m.lyrics.Count(), m.lyricLabels.Count())
    paintLyrics()
end sub

function lyricScrollbar(offset as integer, total as integer, rows as integer, railHeight as float) as object
    if total <= rows then return invalid
    height = railHeight * rows / total
    if height < 36 then height = 36
    offset = boundedLyricOffset(offset, total, rows)
    return { height: height, top: (railHeight - height) * offset / (total - rows) }
end function

sub paintLyricScrollbar()
    thumb = lyricScrollbar(m.lyricOffset, m.lyrics.Count(), m.lyricLabels.Count(), m.lyricsScrollRail.height)
    m.lyricsScrollbar.visible = thumb <> invalid
    if thumb = invalid then return
    m.lyricsScrollThumb.height = thumb.height
    m.lyricsScrollThumb.translation = [0, thumb.top]
    m.lyricsScrollThumb.color = "0xC18AAEFF"
    if m.lyricsFocused then m.lyricsScrollThumb.color = "0xF0AFCDFF"
end sub

sub paintLyrics()
    for index = 0 to m.lyricLabels.Count() - 1
        label = m.lyricLabels[index]
        lineIndex = m.lyricOffset + index
        label.text = ""
        if lineIndex < m.lyrics.Count() then label.text = m.lyrics[lineIndex].text
        label.color = "0xF6EEF7FF"
        label.font = m.lyricFont
        if m.lyricsTimed
            label.color = "0xC6B6CAFF"
            if lineIndex = m.activeLyric
                label.color = "0xF6EEF7FF"
                label.font = m.lyricActiveFont
            end if
        end if
    end for
    paintLyricScrollbar()
    paintLyricsTitle()
end sub

' Right focuses the lyrics. There, Up / Down scroll and Rewind / Fast Forward
' change the text size; Left returns to the playback controls.
function handleLyricsKey(key as string) as boolean
    if not m.nowPlaying or not m.lyricsPanel.visible then return false
    if key = "right" and not m.lyricsFocused
        m.lyricsFocused = true
        m.lyricsPanel.SetFocus(true)
        paintLyricScrollbar()
        paintLyricsTitle()
        updateHelp()
        return true
    end if
    if not m.lyricsFocused then return false
    if key = "left"
        m.lyricsFocused = false
        m.player.SetFocus(true)
        if m.lyricsTimed then m.lyricOffset = boundedLyricOffset(m.activeLyric - lyricLeadRows(), m.lyrics.Count(), m.lyricLabels.Count())
        paintLyrics()
        updateHelp()
        return true
    else if key = "up" or key = "down"
        stepSize = 1
        if key = "up" then stepSize = -1
        m.lyricOffset = boundedLyricOffset(m.lyricOffset + stepSize, m.lyrics.Count(), m.lyricLabels.Count())
        paintLyrics()
        return true
    else if key = "rewind" or key = "fastforward"
        stepSize = 1
        if key = "rewind" then stepSize = -1
        changeLyricSize(stepSize)
        return true
    end if
    return false
end function

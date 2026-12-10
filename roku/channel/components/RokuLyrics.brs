sub initLyrics()
    m.lyricsPanel = m.top.FindNode("lyricsPanel")
    m.lyricsTitle = m.top.FindNode("lyricsTitle")
    m.lyricsBadge = m.top.FindNode("lyricsBadge")
    m.lyricsScrollbar = m.top.FindNode("lyricsScrollbar")
    m.lyricsScrollRail = m.top.FindNode("lyricsScrollRail")
    m.lyricsScrollThumb = m.top.FindNode("lyricsScrollThumb")
    m.lyricLabels = []
    for index = 0 to 4
        label = m.top.FindNode("lyric" + index.ToStr())
        label.font = m.context.font
        m.lyricLabels.Push(label)
    end for
    clearLyrics()
end sub

sub clearLyrics()
    if m.lyricsFocused = true then m.player.SetFocus(true)
    m.lyricsFocused = false
    m.lyricsPanel.visible = false
    m.lyrics = []
    m.lyricsTimed = false
    m.lyricOffset = 0
    m.activeLyric = -1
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
    m.lyricOffset = boundedLyricOffset(active - 2, m.lyrics.Count(), m.lyricLabels.Count())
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
        label.font = m.context.font
        if m.lyricsTimed
            label.color = "0xC6B6CAFF"
            if lineIndex = m.activeLyric
                label.color = "0xF6EEF7FF"
                label.font = m.lyricsTitle.font
            end if
        end if
    end for
    paintLyricScrollbar()
end sub

function handleLyricsKey(key as string) as boolean
    if not m.nowPlaying or not m.lyricsPanel.visible or not m.lyricsScrollbar.visible then return false
    if key = "right" and not m.lyricsFocused
        m.lyricsFocused = true
        m.lyricsPanel.SetFocus(true)
        paintLyricScrollbar()
        updateHelp()
        return true
    end if
    if not m.lyricsFocused then return false
    if key = "left"
        m.lyricsFocused = false
        m.player.SetFocus(true)
        if m.lyricsTimed then m.lyricOffset = boundedLyricOffset(m.activeLyric - 2, m.lyrics.Count(), m.lyricLabels.Count())
        paintLyrics()
        updateHelp()
        return true
    else if key = "up" or key = "down"
        stepSize = 1
        if key = "up" then stepSize = -1
        m.lyricOffset = boundedLyricOffset(m.lyricOffset + stepSize, m.lyrics.Count(), m.lyricLabels.Count())
        paintLyrics()
        return true
    end if
    return false
end function

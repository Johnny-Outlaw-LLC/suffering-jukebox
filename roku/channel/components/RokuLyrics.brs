sub initLyrics()
    m.lyricsPanel = m.top.FindNode("lyricsPanel")
    m.lyricsTitle = m.top.FindNode("lyricsTitle")
    m.lyricLabels = []
    for index = 0 to 4
        label = m.top.FindNode("lyric" + index.ToStr())
        label.font = m.context.font
        m.lyricLabels.Push(label)
    end for
    m.audio.ObserveField("position", "lyricPositionChanged")
    clearLyrics()
end sub

sub clearLyrics()
    if m.lyricsFocused = true then m.menu.SetFocus(true)
    m.lyricsFocused = false
    m.lyricsPanel.visible = false
    m.art.visible = true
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
    m.art.visible = false
    m.lyricsPanel.visible = true
    if m.lyricsTimed
        m.lyricsTitle.text = "Lyrics"
    else
        m.lyricsTitle.text = "Lyrics · no timing available"
    end if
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
    m.lyricOffset = boundedLyricOffset(active - 2, m.lyrics.Count(), m.lyricLabels.Count())
    paintLyrics()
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
end sub

function handleLyricsKey(key as string) as boolean
    if not m.lyricsPanel.visible or m.lyricsTimed then return false
    if key = "right" and not m.lyricsFocused
        m.lyricsFocused = true
        m.lyricsPanel.SetFocus(true)
        updateHelp()
        return true
    end if
    if not m.lyricsFocused then return false
    if key = "left" or key = "back"
        m.lyricsFocused = false
        m.menu.SetFocus(true)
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

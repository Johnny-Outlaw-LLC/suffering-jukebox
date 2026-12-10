sub Main()
    port = CreateObject("roMessagePort")
    screen = CreateObject("roSGScreen")
    screen.SetMessagePort(port)
    scene = screen.CreateScene("Jukebox")
    config = ParseJson(ReadAsciiFile("pkg:/config.json"))
    if config <> invalid and config.server <> invalid
        scene.cloud = config.cloud = true
        scene.serverUrl = config.server
    end if
    screen.Show()

    while true
        message = Wait(0, port)
        if type(message) = "roSGScreenEvent" and message.IsScreenClosed() then return
    end while
end sub

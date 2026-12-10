sub Main()
    port = CreateObject("roMessagePort")
    screen = CreateObject("roSGScreen")
    screen.SetMessagePort(port)
    scene = screen.CreateScene("Jukebox")
    config = ParseJson(ReadAsciiFile("pkg:/config.json"))
    registry = CreateObject("roRegistrySection", "SufferingJukebox")
    if config <> invalid and config.server <> invalid
        if config.cloud = true
            scene.cloud = true
            scene.accessKey = registry.Read(config.server)
            scene.ObserveField("accessKey", port)
        end if
        scene.serverUrl = config.server
    end if
    screen.Show()

    while true
        message = Wait(0, port)
        if type(message) = "roSGScreenEvent" and message.IsScreenClosed() then return
        if type(message) = "roSGNodeEvent" and message.GetField() = "accessKey"
            key = message.GetData()
            if key = ""
                registry.Delete(config.server)
            else
                registry.Write(config.server, key)
            end if
            registry.Flush()
        end if
    end while
end sub

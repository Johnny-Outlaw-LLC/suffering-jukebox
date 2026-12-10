sub init()
    m.top.functionName = "fetchCatalog"
end sub

sub fetchCatalog()
    port = CreateObject("roMessagePort")
    transfer = CreateObject("roUrlTransfer")
    transfer.SetMessagePort(port)
    transfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    transfer.SetUrl(m.top.serverUrl + m.top.path)
    if m.top.accessKey <> "" then transfer.AddHeader("Authorization", "Bearer " + m.top.accessKey)
    if m.top.method = "POST"
        transfer.AddHeader("Content-Type", "application/json")
        sent = transfer.AsyncPostFromString(FormatJson(m.top.requestBody))
    else
        transfer.SetRequest(m.top.method)
        sent = transfer.AsyncGetToString()
    end if
    if sent
        message = Wait(12000, port)
        if type(message) = "roUrlEvent"
            m.top.result = { code: message.GetResponseCode(), data: ParseJson(message.GetString()) }
            return
        end if
        transfer.AsyncCancel()
    end if
    m.top.result = { code: 0 }
end sub

sub showSignIn(message as string)
    m.page = "signin"
    showMenu("Sign in", message, [{ title: "Sign in with email" }, { title: "Enter an emailed code" }], 0)
end sub

sub beginEmailSignIn()
    if m.signInBusy = true then return
    m.signInBusy = true
    m.useExistingCode = false
    if m.store <> invalid then m.store.UnobserveField("userData")
    m.store = CreateObject("roSGNode", "ChannelStore")
    m.store.ObserveField("userData", "rokuEmailReceived")
    info = CreateObject("roSGNode", "ContentNode")
    info.AddFields({ context: "signin" })
    m.store.requestedUserData = "email"
    m.store.requestedUserDataInfo = info
    m.store.command = "getUserData"
end sub

sub rokuEmailReceived()
    m.signInBusy = false
    if m.store.userData <> invalid and m.store.userData.email <> invalid
        m.signInEmail = m.store.userData.email
    end if
    if m.signInEmail = ""
        askEmail("")
    else
        sendEmailCode()
    end if
end sub

sub askEmail(note as string)
    message = "We’ll email you a code to sign in."
    if m.useExistingCode then message = "Enter the email address that received the code."
    messages = [message]
    if note <> "" then messages.Unshift(note)
    dialog = keyboardDialog("Your email", "email", m.signInEmail, messages, ["Continue", "Cancel"])
    showAuthDialog(dialog, "email")
end sub

sub askCode(note as string)
    messages = ["Enter the code emailed to " + m.signInEmail + ". It works for 15 minutes."]
    if note <> "" then messages.Unshift(note)
    dialog = CreateObject("roSGNode", "StandardPinPadDialog")
    dialog.title = "Enter the code"
    dialog.message = messages
    dialog.buttons = ["Sign in", "Email a new code", "Use a different email", "Use my password"]
    dialog.textEditBox.maxTextLength = m.signInDigits
    showAuthDialog(dialog, "code")
end sub

sub askPassword(note as string)
    messages = ["For " + m.signInEmail]
    if note <> "" then messages.Unshift(note)
    dialog = keyboardDialog("Enter your password", "password", "", messages, ["Sign in", "Email me a code instead", "Cancel"])
    showAuthDialog(dialog, "password")
end sub

function keyboardDialog(title as string, domain as string, value as string, messages as object, buttons as object) as object
    dialog = CreateObject("roSGNode", "StandardKeyboardDialog")
    dialog.title = title
    dialog.message = messages
    dialog.keyboardDomain = domain
    dialog.text = value
    dialog.buttons = buttons
    if domain = "password" then dialog.textEditBox.secureMode = true
    return dialog
end function

sub showAuthDialog(dialog as object, kind as string)
    closeAuthDialog()
    m.authDialog = dialog
    m.authDialogKind = kind
    dialog.ObserveField("buttonSelected", "authButtonSelected")
    dialog.ObserveField("wasClosed", "authDialogClosed")
    m.top.dialog = dialog
end sub

sub closeAuthDialog()
    dialog = m.authDialog
    m.authDialog = invalid
    if dialog <> invalid then dialog.close = true
    m.menu.SetFocus(true)
end sub

sub authDialogClosed(event as object)
    if m.authDialog = invalid or not event.GetRoSGNode().IsSameNode(m.authDialog) then return
    m.authDialog = invalid
    m.menu.SetFocus(true)
end sub

sub authButtonSelected(event as object)
    dialog = event.GetRoSGNode()
    if m.authDialog = invalid or not dialog.IsSameNode(m.authDialog) then return
    label = dialog.buttons[dialog.buttonSelected]
    kind = m.authDialogKind
    if label = "Continue" and kind = "email"
        m.signInEmail = dialog.text.Trim()
        if Instr(1, m.signInEmail, "@") < 2 or Instr(1, m.signInEmail, ".") = 0
            askEmail("Enter the email address on your account.")
        else if m.useExistingCode
            askCode("")
        else
            sendEmailCode()
        end if
    else if label = "Sign in" and kind = "code"
        submitEmailSignIn("verify", { action: "verify", email: m.signInEmail, code: dialog.pin }, "Checking the code…")
    else if label = "Sign in" and kind = "password"
        submitEmailSignIn("password", { action: "password", email: m.signInEmail, password: dialog.text }, "Signing in…")
    else if label = "Email a new code" or label = "Email me a code instead"
        sendEmailCode()
    else if label = "Use my password"
        askPassword("")
    else if label = "Use a different email"
        m.signInEmail = ""
        askEmail("")
    else
        closeAuthDialog()
    end if
end sub

sub sendEmailCode()
    if Instr(1, m.signInEmail, "@") < 2 or Instr(1, m.signInEmail, ".") = 0
        askEmail("Enter the email address on your account.")
    else
        submitEmailSignIn("send", { action: "send", email: m.signInEmail }, "Sending your sign-in code…")
    end if
end sub

sub submitEmailSignIn(action as string, body as object, message as string)
    closeAuthDialog()
    m.signInBusy = true
    m.context.text = message
    cloudRequest(action, "/api/roku/sign-in", "POST", body)
end sub

sub emailSignInResult(action as string, result as object)
    m.signInBusy = false
    m.context.text = "Sign in with your email to stream your uploaded music."
    status = "error"
    if result.code = 200 and result.data <> invalid and result.data.status <> invalid then status = result.data.status
    if status = "approved" and result.data.key <> invalid
        m.top.accessKey = result.data.key
        m.signInEmail = ""
        loadLibrary()
    else if status = "sent"
        m.signInDigits = result.data.code_length
        askCode("")
    else if status = "invalid_email"
        askEmail("Enter the email address on your account.")
    else if status = "slow_down" or status = "locked" or status = "too_many" or status = "expired"
        buttons = ["Email a new code", "Use a different email", "Use my password", "Cancel"]
        note = "That code expired or has no attempts left."
        if status = "slow_down" or status = "locked" then note = "Too many tries. Wait a few minutes or use your password."
        if action = "password" then note = "Too many password attempts. Wait a few minutes or use an emailed code."
        authMessage("Try another sign-in option", note, buttons)
    else if action = "password"
        if status = "wrong_password"
            askPassword("That password did not work. Use the emailed code if you sign in with Google.")
        else
            askPassword("Couldn’t sign in. Try again.")
        end if
    else if action = "verify"
        note = "Couldn’t check the code. Try again."
        if status = "wrong_code" or status = "invalid_code" then note = "That code did not match."
        askCode(note)
    else
        authMessage("Couldn’t send the code", "Try again in a moment.", ["Email a new code", "Use a different email", "Use my password", "Cancel"])
    end if
end sub

sub authMessage(title as string, message as string, buttons as object)
    dialog = CreateObject("roSGNode", "StandardMessageDialog")
    dialog.title = title
    dialog.message = [message]
    dialog.buttons = buttons
    showAuthDialog(dialog, "message")
end sub

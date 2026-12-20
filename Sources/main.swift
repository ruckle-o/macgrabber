import AppKit

let app = NSApplication.shared
let appDelegate = AppDelegate()
app.delegate = appDelegate
app.setActivationPolicy(.accessory)
Theme.applyAppearance()   // always dark, whatever the Mac is set to
app.run()

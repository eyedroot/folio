import AppKit

if CommandLine.arguments.dropFirst().elementsEqual(["--mermaid-worker"]) {
  MermaidWorker.run()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

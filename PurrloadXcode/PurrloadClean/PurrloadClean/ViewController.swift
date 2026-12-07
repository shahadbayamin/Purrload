//
//  ViewController.swift
//  PurrloadClean
//
//  Created by shahad bayamin on ١١ ربيع١، ١٤٤٨ هـ.
//

import Cocoa
import SafariServices
import WebKit

let extensionBundleIdentifier = "com.yourCompany.PurrloadClean.Extension"

class ViewController: NSViewController, WKNavigationDelegate, WKScriptMessageHandler {

    @IBOutlet var webView: WKWebView!

    override func viewDidLoad() {
        super.viewDidLoad()

        self.webView.navigationDelegate = self

        self.webView.configuration.userContentController.add(self, name: "controller")

        self.webView.loadFileURL(Bundle.main.url(forResource: "Main", withExtension: "html")!, allowingReadAccessTo: Bundle.main.resourceURL!)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: extensionBundleIdentifier) { (state, error) in
            guard let state = state, error == nil else {
                // Insert code to inform the user that something went wrong.
                return
            }

            DispatchQueue.main.async {
                if #available(macOS 13, *) {
                    webView.evaluateJavaScript("show(\(state.isEnabled), true)")
                } else {
                    webView.evaluateJavaScript("show(\(state.isEnabled), false)")
                }
            }
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? String else { return }

        if body == "open-chrome" {
            // Find Google Chrome by bundle id (robust to its install location).
            if let chromeURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") {
                // Open the extensions page directly in Chrome via LaunchServices
                // (passing a URL, not raw arguments, so the App Sandbox allows it).
                let cfg = NSWorkspace.OpenConfiguration()
                cfg.activates = true
                if let ext = URL(string: "chrome://extensions") {
                    NSWorkspace.shared.open([ext], withApplicationAt: chromeURL, configuration: cfg) { _, _ in }
                } else {
                    NSWorkspace.shared.open(chromeURL)
                }
            } else {
                // Chrome not installed — open its download page in the default browser.
                if let dl = URL(string: "https://www.google.com/chrome/") {
                    NSWorkspace.shared.open(dl)
                }
            }
            return
        }

        if body == "open-preferences" {
            SFSafariApplication.showPreferencesForExtension(withIdentifier: extensionBundleIdentifier) { error in
                DispatchQueue.main.async {
                    NSApplication.shared.terminate(nil)
                }
            }
            return
        }
    }

}

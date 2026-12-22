import AppKit
import AVFoundation
import CoreImage
import KeepAlive
import MediaPlayer
import os
import ServiceManagement
import Sparkle

// Plays a bundled one-second keep-alive tone on a timer so Bluetooth audio devices don't go to sleep.
// The tone is 25 Hz at -50 dB: too low and quiet to hear, but a real signal (soundbars such as the
// JBL BAR 1000 ignore pure digital silence and go to standby after about 10 minutes).
// While the tone plays, Specter is briefly the Mac's Now Playing app with state "playing", so the
// speaker gets a Bluetooth (AVRCP) "playing" status. Some speakers, the JBL BAR 1000 among them,
// start a 10-minute standby timer when they're told "paused", and quiet audio doesn't stop it.
// Left-click the menu bar item for the menu, right-click to pause/resume.
// Updates come through Sparkle (feed and key in Info.plist, written by build.sh).

private let log = Logger(subsystem: "works.wolfbyte.Specter", category: "play")
private let intervalKey = "intervalMinutes"
private let iconStyleKey = "menuBarIconStyle"
private let oldWhiteIconKey = "whiteMenuBarIcon"

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, SPUUpdaterDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var player: AVAudioPlayer?
    private var toneURL: URL?
    private var timer: Timer?
    private var nowPlayingReset: Task<Void, Never>?
    private var playingSignal = PlayingSignal()
    private var installUpdate: (() -> Void)?  // a downloaded update waiting for Specter to resume
    private var aboutWindow: AboutWindow?
    private lazy var updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self,
                                                            userDriverDelegate: nil)

    /// The Specter logo in color, trimmed to its edges and drawn at 22 pt in its own colors:
    /// aqua tile (MenuBarIcon.png) or black tile (MenuBarIconBlack.png), both with a thicker,
    /// flat orange logo made for this size (no saturation boost, which would push orange to red).
    private static func colorIcon(_ name: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.size = NSSize(width: 22, height: 22)
        return image
    }

    private static func pausedIcon(of icon: NSImage?) -> NSImage? {
        guard let tiff = icon?.tiffRepresentation, let logo = CIImage(data: tiff) else { return nil }
        let rep = NSCIImageRep(ciImage: logo.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0]))
        let grey = NSImage(size: rep.size)
        grey.addRepresentation(rep)
        return NSImage(size: NSSize(width: 22, height: 22), flipped: false) { rect in
            grey.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 0.5)
            return true
        }
    }

    private let colorIcon = AppDelegate.colorIcon("MenuBarIcon")
    private let blackIcon = AppDelegate.colorIcon("MenuBarIconBlack")
    private lazy var colorPausedIcon = AppDelegate.pausedIcon(of: colorIcon)
    private lazy var blackPausedIcon = AppDelegate.pausedIcon(of: blackIcon)

    /// The logo shape alone as a template image, so macOS draws it white (or black) like other
    /// menu bar icons.
    private let whiteIcon: NSImage? = {
        let image = Bundle.main.image(forResource: "MenuBarTemplate")
        image?.isTemplate = true
        return image
    }()

    private enum IconStyle: String, CaseIterable {
        case color, black, white
        var title: String {
            switch self {
            case .color: return "GhostDragon"  // aqua with the orange logo
            case .black: return "Ember"        // black with the orange logo
            case .white: return "Snow"         // plain white template icon
            }
        }
    }

    private var iconStyle: IconStyle {
        get {
            if let stored = UserDefaults.standard.string(forKey: iconStyleKey), let style = IconStyle(rawValue: stored) {
                return style
            }
            return UserDefaults.standard.bool(forKey: oldWhiteIconKey) ? .white : .color  // 01.04.00 setting
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: iconStyleKey) }
    }

    private var intervalMinutes: Int {
        get { Interval.from(saved: UserDefaults.standard.integer(forKey: intervalKey)) }
        set { UserDefaults.standard.set(newValue, forKey: intervalKey) }
    }

    private var isRunning: Bool { timer != nil }

    func applicationDidFinishLaunching(_ notification: Notification) {
        toneURL = Bundle.main.url(forResource: "keep-alive-tone", withExtension: "mp3")
        if toneURL == nil { log.error("Could not load keep-alive-tone.mp3") }

        // Fixed text on purpose: macOS can pop a status item's tooltip up away from the menu bar
        // when it changes while the pointer isn't on the icon. The live state is in the menu.
        statusItem.button?.toolTip = "Specter"
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusItemClicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        // macOS only lists an app as Now Playing if it handles play/pause. Specter has nothing to
        // play or pause, so a press during its few seconds as Now Playing does nothing.
        let commands = MPRemoteCommandCenter.shared()
        for command in [commands.playCommand, commands.pauseCommand, commands.togglePlayPauseCommand] {
            command.addTarget { _ in .noActionableNowPlayingItem }
        }
        start()
        _ = updater  // starts the update checks
    }

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            toggle()
            return
        }
        statusItem.menu = buildMenu()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil  // so the next click comes back to statusItemClicked
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: isRunning ? "Running – every \(intervalMinutes) min" : "Paused", action: nil, keyEquivalent: "")
        let toggle = menu.addItem(withTitle: isRunning ? "Pause" : "Start", action: #selector(toggle), keyEquivalent: "")
        toggle.target = self
        menu.addItem(.separator())
        for minutes in Interval.choices {
            let item = menu.addItem(withTitle: minutes == 1 ? "Every 1 minute" : "Every \(minutes) minutes",
                                    action: #selector(chooseInterval(_:)), keyEquivalent: "")
            item.target = self
            item.tag = minutes
            item.state = minutes == intervalMinutes ? .on : .off
        }
        menu.addItem(.separator())
        let styles = NSMenu()
        for style in IconStyle.allCases {
            let item = styles.addItem(withTitle: style.title, action: #selector(chooseIconStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style.rawValue
            item.state = style == iconStyle ? .on : .off
        }
        menu.addItem(withTitle: "Menu Bar Icon", action: nil, keyEquivalent: "").submenu = styles
        let login = menu.addItem(withTitle: "Start at Login", action: #selector(toggleStartAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "About Specter", action: #selector(showAbout), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit Specter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    @objc private func showAbout() {
        if aboutWindow == nil { aboutWindow = AboutWindow() }
        NSApp.activate(ignoringOtherApps: true)
        aboutWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        updater.checkForUpdates(nil)
    }

    /// Sparkle downloaded an update by itself. It would wait for Specter to quit, which a menu bar app
    /// rarely does, so install it now and reopen. While paused it waits for the next start, because
    /// reopening starts the tone again.
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        log.notice("Update \(item.displayVersionString, privacy: .public) is ready (installing now: \(self.isRunning))")
        if isRunning { immediateInstallHandler() } else { installUpdate = immediateInstallHandler }
        return true
    }

    @objc private func toggle() { isRunning ? pause() : start() }

    /// Adds or removes Specter as a login item (shown in System Settings > General > Login Items).
    @objc private func toggleStartAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            log.error("Start at Login change failed: \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert()
            alert.messageText = "Couldn't change Start at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nYou can add Specter in System Settings > General > Login Items."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func chooseIconStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let style = IconStyle(rawValue: raw) else { return }
        iconStyle = style
        updateIcon()
    }

    @objc private func chooseInterval(_ sender: NSMenuItem) {
        intervalMinutes = sender.tag
        if isRunning { start() }
    }

    private func start() {
        timer?.invalidate()
        playingSignal.reset()
        play()
        timer = Timer.scheduledTimer(timeInterval: TimeInterval(intervalMinutes * 60), target: self,
                                     selector: #selector(play), userInfo: nil, repeats: true)
        updateIcon()
        installUpdate?()
    }

    private func pause() {
        timer?.invalidate()
        timer = nil
        log.notice("Paused")
        updateIcon()
    }

    @objc private func play() {
        // A new player each time: a player keeps the output device it was made on, so one made
        // at login, before the speaker connects, would keep playing to the built-in speakers.
        player = nil
        if let toneURL {
            do {
                player = try AVAudioPlayer(contentsOf: toneURL)
            } catch {
                log.error("Could not open keep-alive tone: \(error.localizedDescription, privacy: .public)")
            }
        }
        let ok = player?.play() ?? false
        // Some speakers sleep 10 minutes after the Mac tells them "paused", and quiet audio doesn't
        // reset that. Taking Now Playing does, but each time macOS shows its volume pop-up, so skip it
        // when no Bluetooth device is there to hear it, and otherwise do it only when it's due.
        let signal = ok && bluetoothAudioConnected() && playingSignal.isDue(at: .now)
        // Notice level, so macOS keeps it: info messages are gone within minutes.
        log.notice("Played keep-alive tone (ok: \(ok), interval: \(self.intervalMinutes) min, told speaker \"playing\": \(signal))")
        guard signal, let duration = player?.duration else { return }

        // Tell the speaker "playing" while the tone plays plus 2 seconds, then hand Now Playing back
        // to whichever app had it, so the media keys go to that app again. A new tone cancels the
        // previous hand-back, so it can't end the new tone's "playing" early.
        let nowPlaying = MPNowPlayingInfoCenter.default()
        nowPlaying.nowPlayingInfo = [MPMediaItemPropertyTitle: "Specter"]
        nowPlaying.playbackState = .playing
        nowPlayingReset?.cancel()
        nowPlayingReset = Task {
            do { try await Task.sleep(for: .seconds(duration + 2)) } catch { return }
            nowPlaying.playbackState = .stopped
            nowPlaying.nowPlayingInfo = nil
        }
    }

    private func updateIcon() {
        switch iconStyle {
        case .white:
            statusItem.button?.image = whiteIcon
            statusItem.button?.appearsDisabled = !isRunning
        case .color:
            statusItem.button?.image = isRunning ? colorIcon : colorPausedIcon
            statusItem.button?.appearsDisabled = false
        case .black:
            statusItem.button?.image = isRunning ? blackIcon : blackPausedIcon
            statusItem.button?.appearsDisabled = false
        }
        statusItem.button?.setAccessibilityLabel(isRunning ? "Specter, running" : "Specter, paused")
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

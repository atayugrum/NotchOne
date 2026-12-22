import AppKit
import SwiftUI

/// Picking Pasha up, dropping files on him, and his menu.
extension RoamingPet {
    // MARK: - Mouse and files

    func grab() {
        grabs += 1
        isHeld = true
        look.isHeld = true
        look.show(.held)
    }

    func release(dragged: Bool) {
        isHeld = false
        look.isHeld = false
        // Dropped half off a display's edge: onto that display, not sent back out of the notch.
        origin.x = clampX(origin.x)
        // Dropped on the Dock: back up onto the floor, not walking behind it.
        refreshLedges()
        if origin.y < floorY { origin.y = floorY }
        isAirborne = origin.y > ground + 0.5
        if !isAirborne {
            // Caught in mid-leap and put down here: his shadow is back under him.
            look.grounded = true
            noteFooting()
            look.show(.idle, loops: true, playing: false)
        }
        // A click without a drag is a pat.
        if !dragged, !isAirborne { ask(.petted) }
    }

    func filesHover(_ hovering: Bool) {
        filesHovering = hovering
        look.show(hovering ? .playBow : .idle, loops: hovering, playing: hovering)
    }

    func takeToShelf(_ urls: [URL]) {
        activity.shelf.add(urls)
        let text = urls.count == 1
            ? String(localized: "Pasha took the file to the Shelf")
            : String(localized: "Pasha took the files to the Shelf")
        activity.live.handle(.say(text: text))
        request = .files
    }

    func showMenu(event: NSEvent, in view: NSView) {
        let menu = NSMenu()
        let title = NSMenuItem(title: Self.name, action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(PetMenuItem(String(localized: "Give a treat")) { [weak self] in self?.ask(.treat) })
        menu.addItem(PetMenuItem(String(localized: "Throw the ball")) { [weak self] in self?.ask(.fetch(.ball)) })
        let toys = NSMenuItem(title: String(localized: "Play with"), action: nil, keyEquivalent: "")
        toys.submenu = NSMenu()
        for toy in PetPlaything.allCases {
            toys.submenu?.addItem(PetMenuItem(toy.title) { [weak self] in self?.ask(.fetch(toy)) })
        }
        menu.addItem(toys)
        let tricks = NSMenuItem(title: String(localized: "Tricks"), action: nil, keyEquivalent: "")
        tricks.submenu = NSMenu()
        for trick in PetAnimation.tricks {
            tricks.submenu?.addItem(PetMenuItem(trick.trickTitle) { [weak self] in self?.ask(.trick(trick)) })
        }
        menu.addItem(tricks)
        menu.addItem(PetMenuItem(String(localized: "Come here")) { [weak self] in self?.ask(.comeHere) })
        menu.addItem(.separator())
        menu.addItem(PetMenuItem(String(localized: "Send to the notch")) { [weak self] in self?.ask(.goHome(visit: false)) })
        menu.addItem(PetMenuItem(String(localized: "Hide Pasha")) {
            UserDefaults.standard.set(false, forKey: SettingsKey.petEnabled)
        })
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }
}

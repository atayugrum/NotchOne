import Foundation
import SwiftUI
import Testing
@testable import NotchOne

struct NotchCommandTests {

    @Test func unknownOrIncompleteInputIsIgnored() {
        #expect(NotchCommand(fields: ["cmd": "rm -rf"]) == nil)
        #expect(NotchCommand(fields: ["cmd": "progress"]) == nil)            // no id
        #expect(NotchCommand(fields: ["cmd": "say", "text": "   "]) == nil)
        #expect(NotchCommand(fields: ["cmd": "claude", "event": "boom", "session": "a"]) == nil)
    }

    @Test func inputIsCleanedAndCapped() {
        let long = String(repeating: "a", count: 500)
        guard case .say(let text)? = NotchCommand(fields: ["cmd": "say", "text": "hi\u{7}\n" + long]) else {
            Issue.record("not decoded")
            return
        }
        #expect(text.count == NotchCommand.maxText)
        #expect(!text.contains("\n") && !text.contains("\u{7}"))

        guard case .progress(_, _, let fraction)? = NotchCommand(fields: ["cmd": "progress", "id": "a", "fraction": "7"]) else {
            Issue.record("not decoded")
            return
        }
        #expect(fraction == 1)
        #expect(NotchCommand(fields: ["cmd": "progress", "id": "a", "fraction": "nan"]) == .progress(id: "a", label: "", fraction: nil))
    }

    @Test func urlsDecode() throws {
        let url = try #require(URL(string: "notchone://progress?id=up&label=Uploading%20files&fraction=0.25"))
        #expect(NotchCommand(url: url) == .progress(id: "up", label: "Uploading files", fraction: 0.25))
        #expect(NotchCommand(url: try #require(URL(string: "https://say?text=hi"))) == nil)
        // The query can't override the command chosen by the host.
        #expect(NotchCommand(url: try #require(URL(string: "notchone://say?cmd=progress&text=hi"))) == .say(text: "hi"))
    }
}

struct LiveActivityLogicTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    @Test func jobRunsThenFinishesWithDurationAndExpires() {
        var list = LiveActivityLogic.apply(.progress(id: "b", label: "make", fraction: nil), to: [], now: t0)
        list = LiveActivityLogic.apply(.progress(id: "b", label: "", fraction: 0.5), to: list, now: t0 + 2)
        #expect(list.count == 1)
        #expect(list[0].title == "make")
        #expect(list[0].status == .running(fraction: 0.5))

        list = LiveActivityLogic.apply(.finish(id: "b", label: "", success: true, seconds: nil), to: list, now: t0 + 5)
        #expect(list[0].status == .succeeded)
        #expect(list[0].title == "make")
        #expect(list[0].duration == 5)
        #expect(LiveActivityLogic.prune(list, now: t0 + 5 + LiveActivityLogic.finishedLifetime + 1).isEmpty)
    }

    @Test func finishUsesReportedSeconds() {
        let list = LiveActivityLogic.apply(.finish(id: "r", label: "sleep 5", success: false, seconds: 5), to: [], now: t0)
        #expect(list[0].status == .failed)
        #expect(list[0].duration == 5)
    }

    @Test func listIsCapped() {
        var list: [LiveActivity] = []
        for index in 0..<20 {
            list = LiveActivityLogic.apply(.progress(id: "\(index)", label: "j", fraction: nil), to: list, now: t0 + Double(index))
        }
        #expect(list.count == LiveActivityLogic.maxCount)
        #expect(list.contains { $0.id == "job:19" })
        #expect(!list.contains { $0.id == "job:0" })
    }
}

struct LiveStyleTests {
    @Test func durationFormatting() {
        #expect(LiveStyle.duration(5) == "5s")
        #expect(LiveStyle.duration(64) == "1m 4s")
    }
}

struct CommandLineToolTests {
    @Test func relinksOnlyToolsWhoseAppIsGone() {
        let other = "/Users/me/build/NotchOne.app/Contents/Helpers/notch"
        #expect(CommandLineTool.needsRelink(destination: other, destinationExists: false))
        #expect(!CommandLineTool.needsRelink(destination: other, destinationExists: true))
        // Someone else's tool that happens to be called notch.
        #expect(!CommandLineTool.needsRelink(destination: "/opt/homebrew/bin/notch", destinationExists: false))
    }

    @Test func onlyTheNotchOneSchemeIsAccepted() throws {
        #expect(NotchCommand(url: try #require(URL(string: "notchone://say?text=hi"))) == .say(text: "hi"))
        #expect(NotchCommand(url: try #require(URL(string: "notchy://say?text=hi"))) == nil)
    }
}

struct NotificationBannerTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func readsTheAppFromTheDescription() {
        let banner = NotificationBannerLogic.banner(id: "A", description: "Mail, Ada, Lunch?, See you at one", title: "Ada", subtitle: "Lunch?", body: "See you at one")
        #expect(banner == NotificationBanner(id: "A", app: "Mail", title: "Ada: Lunch?", body: "See you at one"))
    }

    @Test func keepsANotificationWithOnlyABody() {
        let banner = NotificationBannerLogic.banner(id: "B", description: "Reminders, Call back", title: nil, subtitle: nil, body: "Call back")
        #expect(banner?.title == "Reminders")
        #expect(NotificationBannerLogic.banner(id: "C", description: "Mail", title: "", subtitle: nil, body: nil) == nil)
        #expect(NotificationBannerLogic.banner(id: "", description: "Mail", title: "Hi", subtitle: nil, body: nil) == nil)
    }

    @Test func closeIsTheLastNamedAction() {
        let actions = ["AXPress", "Name:Show Details\nTarget:0x0", "Name:Show\nTarget:0x0", "Name:Close\nTarget:0x0"]
        #expect(NotificationBannerLogic.closeAction(in: actions) == actions[3])
        #expect(NotificationBannerLogic.closeAction(in: ["AXPress"]) == nil)
    }

    @Test func showsBrieflyAndOpensItsApp() throws {
        let banner = NotificationBanner(id: "A", app: "Mail", title: "Ada", body: "")
        let list = LiveActivityLogic.apply(banner, appPID: 42, appBundleID: "com.apple.mail", to: [], now: now)
        let item = try #require(list.first)
        #expect(item.source == .notification)
        #expect(item.detail == "Mail")
        #expect(item.appPID == 42)
        #expect(item.expiresAt == now + NotificationBannerLogic.lifetime)
    }
}


struct NotificationHistoryTests {
    private func record(_ id: String) -> NotificationRecord {
        NotificationRecord(id: id, banner: NotificationBanner(id: id, app: "Mail", title: "T", body: ""), date: .now, appPID: nil, appBundleID: nil)
    }

    @Test func newestComesFirstAndRepeatsDont() {
        let history = NotificationBannerLogic.adding(record("b"), to: [record("a")])
        #expect(history.map(\.id) == ["b", "a"])
        #expect(NotificationBannerLogic.adding(record("a"), to: history).map(\.id) == ["a", "b"])
    }

    @Test func keepsALimit() {
        let full = (0..<NotificationBannerLogic.historyLimit).map { record("\($0)") }
        let history = NotificationBannerLogic.adding(record("new"), to: full)
        #expect(history.count == NotificationBannerLogic.historyLimit)
        #expect(history.first?.id == "new")
    }

    @Test func aLongNotificationReachesFurtherDown() {
        func drop(_ title: String, _ detail: String?, width: CGFloat = 188, scale: CGFloat = 1) -> CGFloat {
            let note = LiveActivity(id: "n", source: .notification, title: title, detail: detail, status: .info, startedAt: .now)
            return EarLayout.drop(for: .live(note), width: width, scale: scale)
        }
        let long = "Ada: Shall we have lunch tomorrow?"
        let short = drop("Ada", "Lunch?")
        #expect(drop(long, "Lunch?") > short)
        #expect(drop(long, long + long) > drop(long, "Lunch?"))
        // Two lines each at most.
        #expect(drop(long + long + long, long + long + long) == drop(long, long + long))
        // Larger text and a narrower notch need more of it.
        #expect(drop(long, long + long, scale: 1.15) > drop(long, long + long))
        #expect(drop("Ada: Lunch tomorrow", nil, width: 160) > drop("Ada: Lunch tomorrow", nil, width: 260))
    }

    /// Measured without the view, so it has to agree with it.
    @MainActor @Test func theDropFitsTheNotificationAsDrawn() {
        let titles = ["Ada", "Lunch tomorrow", "Ada: Lunch tomorrow?", "Yarın öğle yemeği var mı?", "Besprechung verschoben", "Your parcel is out for delivery today"]
        let details: [String?] = [nil, "See you there", "There's a new place near the office. One o'clock works for me."]
        defer { TypeScale.shared.size = .regular }
        for size in TextSize.allCases {
            TypeScale.shared.size = size
            for width in stride(from: CGFloat(150), through: 220, by: 5) {
                for title in titles {
                    for detail in details {
                        for pid in [nil, pid_t(1)] {
                            let note = LiveActivity(id: "n", source: .notification, title: title, detail: detail, status: .info, startedAt: .now, appPID: pid)
                            let drawn = NSHostingView(rootView: NotificationText(item: note).frame(width: width)).fittingSize.height
                            let drop = EarLayout.notificationDrop(note, width: width, scale: size.scale)
                            #expect(drop >= drawn + 10, "\(title) / \(detail ?? "-") at \(width), \(size)")
                        }
                    }
                }
            }
        }
    }

    @Test func aNotificationReachesFurthestBelowTheNotch() {
        let note = LiveActivity(id: "n", source: .notification, title: "t", status: .info, startedAt: .now)
        #expect(EarLayout.drop(for: .live(note)) == EarLayout.notificationIcon + EarLayout.notificationBottom)
        #expect(EarLayout.drop(for: nil) == 0)
        #expect(ScreenGeometry.hoverRect(notchRect: .init(x: 0, y: 100, width: 100, height: 32), isOpen: false, panelFrame: .zero, earDrop: 60).minY == 34)
    }
}

struct BannerHidingTests {
    @Test func onlyAFreshClickOnTheMenuBarKeepsTheBanner() {
        #expect(NotificationBannerLogic.openedNotificationCenter(secondsSinceClick: 0.3, pointerBelowTop: 10))
        #expect(!NotificationBannerLogic.openedNotificationCenter(secondsSinceClick: 0.3, pointerBelowTop: 300))
        #expect(!NotificationBannerLogic.openedNotificationCenter(secondsSinceClick: 5, pointerBelowTop: 10))
    }
}

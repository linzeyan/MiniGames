import SwiftUI

/// Settings → Sources & Licenses: where the word lists and art come from,
/// with the notices their licenses ask to travel with every copy, shown in
/// full — some licenses forbid trimming them.
struct CreditsView: View {
    // Debug/automation hook: `-showCredits YES -showNotice idioms` opens
    // that source's notice (`gallery`: the paintings' list) for screenshot
    // verification.
    private static let pinnedNotice = Credit.all.first { $0.id == UserDefaults.standard.string(forKey: "showNotice") }
    @State private var isShowingNotice = pinnedNotice?.notice != nil || pinnedNotice?.id == "gallery"

    var body: some View {
        List(Credit.all) { credit in
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(credit.title).font(.headline)
                    Text(credit.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                if let notice = credit.notice {
                    NavigationLink("credits.notice") {
                        NoticeView(title: credit.title, file: notice)
                    }
                }
                if credit.id == "gallery" {
                    NavigationLink("credits.gallery.list") { GalleryCreditsView() }
                }
            }
        }
        .navigationTitle("settings.credits")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $isShowingNotice) {
            if let credit = Self.pinnedNotice, let notice = credit.notice {
                NoticeView(title: credit.title, file: notice)
            } else if Self.pinnedNotice?.id == "gallery" {
                GalleryCreditsView()
            }
        }
    }
}

/// One source: what it is and what of it the app uses. A long notice ships
/// as its own text file, verbatim, and opens on a page of its own.
struct Credit: Identifiable {
    let id: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    /// A bundled `.txt` with the full notice, or nil when there is none to carry.
    let notice: String?

    static let all: [Credit] = [
        // The MOE's licenses ask for the attribution in their own wording,
        // version included, and for the usage notes in full.
        Credit(id: "idioms", title: "credits.idioms", detail: "credits.idioms.detail", notice: "credits_idioms"),
        Credit(id: "revised", title: "credits.revised", detail: "credits.revised.detail", notice: "credits_revised"),
        Credit(id: "scowl", title: "credits.scowl", detail: "credits.scowl.detail", notice: "credits_scowl"),
        Credit(id: "curriculum", title: "credits.curriculum", detail: "credits.curriculum.detail", notice: nil),
        Credit(id: "gallery", title: "credits.gallery", detail: "credits.gallery.detail", notice: nil),
        Credit(id: "kenney", title: "credits.kenney", detail: "credits.kenney.detail", notice: nil)
    ]
}

/// A notice as it was published — line breaks and indentation kept, in a
/// monospaced face because plain-text notices are laid out for one.
private struct NoticeView: View {
    let title: LocalizedStringKey
    let file: String

    var body: some View {
        ScrollView {
            Text(text)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var text: String {
        Bundle.main.url(forResource: file, withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }
}

#Preview {
    NavigationStack {
        CreditsView()
    }
}

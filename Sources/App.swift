import SwiftUI

let vault = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
  .appendingPathComponent("Pagecraft/Reviews")
struct Editor: View {
  @State private var base: Snapshot
  @State private var draft: Pages
  @State private var art = Artwork()
  @State private var page = 1
  @State private var selected: Address?
  @State private var history = [Pages]()
  @State private var live = false
  @State private var busy = false
  @State private var review: Review?
  @State private var status =
    "Sample data • Try selecting two tiles in Draft, even on different pages."
  init(sample: Snapshot) {
    _base = State(initialValue: sample)
    _draft = State(initialValue: sample.pages)
  }
  func choose(_ a: Address) {
    if let old = selected {
      selected = nil
      guard old != a else { return }
      do {
        let next = try swapped(draft, old, a)
        history.append(draft)
        draft = next
      } catch { status = error.localizedDescription }
    } else {
      selected = a
    }
  }
  #if DEVICE
    func connect() {
      busy = true
      live = false
      selected = nil
      status = "Reading layout and icons…"
      DispatchQueue.global().async {
        do {
          let usb = USB()
          let snapshot = try usb.read()
          let icons = try usb.icons(snapshot)
          DispatchQueue.main.async {
            base = snapshot
            draft = snapshot.pages
            art = icons
            page = 1
            history = []
            live = true
            busy = false
            status =
              "USB • " + snapshot.identity.model + " • ending "
              + String(snapshot.identity.id.suffix(6))
          }
        } catch {
          DispatchQueue.main.async {
            busy = false
            status = "Read failed. Previous view disconnected. " + error.localizedDescription
          }
        }
      }
    }
  #endif
  func submit(_ plan: Review, _ confirmation: String) {
    #if DEVICE
      guard live && !busy && plan.base.identity == base.identity && exact(plan.target, draft) else {
        return
      }
      live = false
      busy = true
      status = "Checking, backing up and verifying. Keep the phone connected."
      DispatchQueue.global().async {
        do {
          _ = try apply(plan, confirmation: confirmation, via: USB(), root: vault)
          DispatchQueue.main.async {
            base = plan.base
            history = []
            busy = false
            status = "Verified twice. This is the previous comparison. Read again to edit."
          }
        } catch {
          DispatchQueue.main.async {
            busy = false
            status =
              "Stopped. Inspect the phone. No retry or restore. " + error.localizedDescription
          }
        }
      }
    #endif
  }
  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Label("Pagecraft", systemImage: "square.grid.2x2.fill").font(.title.bold())
        Spacer()
        if busy { ProgressView().controlSize(.small) }
        #if DEVICE
          Button("Read iPhone") { connect() }.disabled(!history.isEmpty && live)
          Button("Backups") {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: vault.path)
          }
        #else
          Text("Offline demo").foregroundStyle(.secondary)
        #endif
        Button("Undo") {
          if let old = history.popLast() {
            draft = old
            selected = nil
          }
        }.disabled(history.isEmpty).keyboardShortcut("z")
        Button("Reset draft") {
          history = []
          draft = base.pages
          selected = nil
        }
        Button("Review…") {
          do { review = try Review(base, draft) } catch { status = error.localizedDescription }
        }.buttonStyle(.borderedProminent).disabled(history.isEmpty)
      }
      Text(status).foregroundStyle(.secondary).textSelection(.enabled)
      Divider()
      HStack {
        Button {
          page -= 1
        } label: {
          Image(systemName: "chevron.left")
        }.disabled(page <= 1).keyboardShortcut(.leftArrow, modifiers: [])
        Picker("Page", selection: $page) {
          ForEach(1..<draft.count, id: \.self) { n in Text("\(n) of \(draft.count-1)").tag(n) }
        }.frame(width: 150)
        Button {
          page += 1
        } label: {
          Image(systemName: "chevron.right")
        }.disabled(page >= draft.count - 1).keyboardShortcut(.rightArrow, modifiers: [])
        Spacer()
        if let s = selected {
          Text(title(draft[s.page][s.slot]) + " • " + s.label + " • Choose destination").lineLimit(
            1)
          Button("Cancel") { selected = nil }
        } else {
          Text("Select two draft tiles to swap. Dock and widgets are locked.")
        }
      }
      GeometryReader { geo in
        let scale = min((geo.size.height - 32) / 734, geo.size.width / 760, 1.25)
        HStack(spacing: 32) {
          ForEach([false, true], id: \.self) { edit in
            VStack {
              Text(edit ? "Draft" : "Baseline").font(.headline)
              Phone(
                pages: edit ? draft : base.pages, page: page, art: art,
                selection: edit ? selected : nil, tap: edit ? choose : nil
              )
              .id(page).scaleEffect(scale).frame(width: 352 * scale, height: 734 * scale)
            }
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      Text(
        "Open folders on the left. Hover for details. Widget artwork and spacing are approximate."
      ).font(.callout)
    }.padding(20).frame(minWidth: 790, minHeight: 610).disabled(busy)
      .sheet(item: $review) { r in ReviewSheet(plan: r, live: live, submit: submit) }
  }
}
struct ReviewSheet: View {
  let plan: Review, live: Bool, submit: (Review, String) -> Void
  @Environment(\.dismiss) var dismiss
  @State private var confirmation = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Review \(plan.rows.count) changed positions").font(.title.bold())
      Text(
        "Entire layout • \(plan.ignored.count) excluded inventory entries • Dock, folder contents and widgets locked"
      )
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          ForEach(plan.rows.indices, id: \.self) { i in
            Text(plan.rows[i])
            Divider()
          }
          DisclosureGroup("Excluded IDs") { Text(plan.ignored.joined(separator: "\n")) }
        }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
      }
      Text("SHA-256  " + digest(plan.request)).font(.caption.monospaced()).textSelection(.enabled)
      if live {
        Text(
          "Experimental full rewrite. iOS can reset gaps, widgets or hidden pages. A local layout backup cannot guarantee recovery. No automatic rollback."
        ).foregroundStyle(.orange)
        Text("Confirm device suffix and review code by typing " + plan.phrase).bold()
        TextField("Confirmation", text: $confirmation)
      } else {
        Text("Preview only. No connected editing session.")
      }
      HStack {
        Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        if live {
          Button("Back up and send once", role: .destructive) {
            dismiss()
            submit(plan, confirmation)
          }.disabled(confirmation != plan.phrase)
        }
      }
    }.padding(24).frame(width: 680, height: 560)
  }
}
#if !TESTING
  @main struct Pagecraft: App {
    private let fixture = try? demo()
    var body: some Scene {
      Window("Pagecraft", id: "editor") {
        if let fixture { Editor(sample: fixture) } else { Text("Sample layout unavailable.") }
      }.defaultSize(width: 900, height: 890)
    }
  }
#endif

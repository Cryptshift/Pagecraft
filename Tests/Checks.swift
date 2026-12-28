import SwiftUI

private final class Fake: Transport {
  var reads: [Snapshot], final: Data
  var sends = [Data]()
  var short = false
  var identity: Identity
  init(_ original: Snapshot, _ result: Snapshot) {
    reads = [original, result, result]
    final = original.raw
    identity = original.identity
  }
  func read() throws -> Snapshot {
    guard !reads.isEmpty else { throw Failure("Unexpected read") }
    return reads.removeFirst()
  }
  func withConnection(_ base: Snapshot, _ body: (Data, (Data) throws -> Void) throws -> Void) throws
  {
    try require(base.identity == identity, "Device changed")
    try body(final) { data in
      sends.append(data)
      if short { throw Failure("Simulated short send") }
    }
  }
}
func reject(_ reason: String, _ block: () throws -> Void) throws {
  do { try block() } catch { return }
  throw Failure("Unexpected acceptance: " + reason)
}
@main struct Checks {
  @MainActor static func main() throws {
    try require(!exact(true, 1), "Flag type changed")
    let date = Date(timeIntervalSinceReferenceDate: 12345.123456789)
    let dates: Item = try unpack(pack(["date": date]))
    try require(
      (dates["date"] as? Date)?.timeIntervalSinceReferenceDate.bitPattern
        == date.timeIntervalSinceReferenceDate.bitPattern, "Date rounded")
    let base = try demo()
    let pages = base.pages
    let records: [Item] = base.inventory.map {
      ["ApplicationType": $0.value, "CFBundleIdentifier": $0.key]
    }
    func snapshot(_ pages: Pages) throws -> Snapshot {
      try Snapshot(base.identity, pack(pages), records)
    }
    let a = Address(page: 1, slot: 2)
    let b = Address(page: 3, slot: 0)
    let target = try swapped(pages, a, b)
    let plan = try Review(base, target)
    let post = try snapshot(target)
    try require(plan.rows.count == 2 && plan.ignored.count == 1, "Review")
    try require(exact(try swapped(target, a, b), pages), "Undo")
    try reject("Dock selection") { _ = try swapped(pages, a, .init(page: 0, slot: 0)) }
    try reject("stack selection") { _ = try swapped(pages, a, .init(page: 1, slot: 0)) }
    try reject("no-op") { _ = try Review(base, pages) }
    try reject("inventory") { _ = try Snapshot(base.identity, base.raw, []) }
    try reject("malformed") { _ = try Snapshot(base.identity, Data(), records) }
    var corrupt: Item = try unpack(plan.request)
    var state = corrupt["iconState"] as? Item ?? [:]
    state["ignored"] = [String]()
    corrupt["iconState"] = state
    try reject("exclusions") { try audit(pack(corrupt), base, target) }
    let mutations: [(inout Pages) -> Void] = [
      { $0[0].reverse() },
      { $0[0][1]["iconLists"] = [[pages[1][2]]] },
      { $0[1][0]["elements"] = [["containerBundleIdentifier": "other"]] },
      { $0[1][0]["extra"] = true },
      { $0[1][2]["displayName"] = "Changed folder" },
      { $0[2][0] = $0[2][1] },
      { $0[2][0]["iconModDate"] = Date() },
      { _ = $0[2].popLast() },
    ]
    for mutate in mutations {
      var changed = target
      mutate(&changed)
      try reject("layout mutation") { _ = try Review(base, changed) }
    }
    for n in 1..<pages.count {
      let grid = slots(pages[n])
      try require(grid.count == pages[n].count, "Grid")
      let view = Phone(pages: target, page: n, art: [:], selection: a, tap: { _ in })
      try require(ImageRenderer(content: view).cgImage != nil, "Render")
    }
    try require(slots(pages[1])[2].y == 2, "Widget spacing")
    print("PASS synthetic editor, rendering, invariants and malformed input")
    let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
      .appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    func run(_ f: Fake, _ name: String, _ review: Review? = nil, _ phrase: String? = nil) throws
      -> URL
    {
      let r = review ?? plan
      return try apply(
        r, confirmation: phrase ?? r.phrase, via: f, root: root.appendingPathComponent(name),
        pause: {})
    }
    let good = Fake(base, post)
    let dir = try run(good, "success")
    let backed = try Data(contentsOf: dir.appendingPathComponent("before.plist"))
    try require(
      backed == base.raw && good.sends == [plan.request] && good.reads.isEmpty, "Success path")
    try reject("replay") { _ = try run(good, "success") }
    let blocked = Fake(base, post)
    try reject("cancel") { _ = try run(blocked, "cancel", nil, "") }
    try reject("expired") {
      _ = try run(blocked, "expired", Review(base, target, now: Date.distantPast))
    }
    let invalid = root.appendingPathComponent("blocked")
    try Data().write(to: invalid)
    try reject("failed backup") { _ = try run(blocked, "blocked") }
    blocked.reads.insert(post, at: 0)
    try reject("baseline") { _ = try run(blocked, "stale") }
    blocked.identity = Identity(id: "different", model: "Test", version: "1", build: "test")
    try reject("connection changed") { _ = try run(blocked, "identity") }
    blocked.identity = base.identity
    blocked.reads = [base]
    blocked.final = post.raw
    try reject("last-moment change") { _ = try run(blocked, "final") }
    try require(blocked.sends.isEmpty, "Preflight sent")
    let drift = Fake(base, post)
    drift.reads[0] = try Snapshot(
      base.identity, base.raw,
      records + [["ApplicationType": "User", "CFBundleIdentifier": "example.invalid.more"]])
    try reject("inventory drift") { _ = try run(drift, "inventory") }
    try require(drift.sends.isEmpty, "Inventory change sent")
    for n in 0...2 {
      let f = Fake(base, post)
      if n == 0 { f.short = true } else { f.reads[n] = base }
      let name = "failure-\(n)"
      try reject("uncertain outcome") { _ = try run(f, name) }
      try require(
        f.sends == [plan.request] && f.reads.count == 2 - n, "Unexpected retry or further read")
      let next = Fake(base, post)
      try reject("unresolved lock") { _ = try run(next, name, Review(base, target)) }
      try require(next.sends.isEmpty, "Lock bypass")
    }
    print(
      "PASS verified backup, confirmation, expiry, inventory, identity, freshness, one send, two readbacks and stop conditions"
    )
  }
}

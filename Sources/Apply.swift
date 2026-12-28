import CryptoKit
import Foundation

protocol Transport {
  func read() throws -> Snapshot
  // The connection supplies a single send callback after a new identity and inventory check.
  func withConnection(_ base: Snapshot, _ body: (Data, (Data) throws -> Void) throws -> Void)
    throws
}
func digest(_ data: Data) -> String {
  SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
struct Review: Identifiable {
  let id = UUID()
  let base: Snapshot, target: Pages, request: Data, created: Date, rows: [String], ignored: [String]
  var phrase: String {
    "APPLY " + String(base.identity.id.suffix(6)) + " " + String(digest(request).prefix(6))
  }
  init(_ snapshot: Snapshot, _ pages: Pages, now: Date = Date()) throws {
    base = snapshot
    target = pages
    created = now
    ignored = try exclusions(base, target)
    rows = changes(base.pages, target)
    try require(!rows.isEmpty, "No changes.")
    let state: Item = [
      "buttonBar": target[0], "iconLists": Array(target.dropFirst()), "ignored": ignored,
    ]
    request = try pack(["command": "setIconState", "iconState": state] as Item)
    try audit(request, base, target)
  }
}
func save(_ bytes: Data, to url: URL) throws {
  try bytes.write(to: url, options: .withoutOverwriting)
  let handle = try FileHandle(forWritingTo: url)
  defer { try? handle.close() }
  try handle.synchronize()
  let stored = try Data(contentsOf: url)
  try require(stored == bytes, "Backup verification failed.")
}
func apply(
  _ review: Review, confirmation: String, via device: Transport, root: URL,
  pause: () -> Void = { Thread.sleep(forTimeInterval: 3) }
) throws -> URL {
  let fm = FileManager.default
  let base = review.base
  let dir = root.appendingPathComponent(review.id.uuidString)
  let lock = root.appendingPathComponent("pending")
  func fresh() throws {
    try require((0...600).contains(Date().timeIntervalSince(review.created)), "Review expired.")
  }
  try fresh()
  try require(confirmation == review.phrase, "Confirmation did not match.")
  try audit(review.request, base, review.target)
  let permissions: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
  try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: permissions)
  try require(
    !fm.fileExists(atPath: lock.path),
    "An earlier attempt is unresolved. Inspect the phone and backup.")
  try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: permissions)
  let before = try device.read()
  let start = ProcessInfo.processInfo.systemUptime
  try base.check(before, against: base.pages)
  let backup = dir.appendingPathComponent("before.plist")
  try save(before.raw, to: backup)
  try save(pack(before.identity.record), to: dir.appendingPathComponent("device.plist"))
  try save(pack(before.inventory), to: dir.appendingPathComponent("inventory.plist"))
  try save(review.request, to: dir.appendingPathComponent("request.plist"))
  try save(pack(review.target), to: dir.appendingPathComponent("expected.plist"))
  var attempted = false
  try device.withConnection(base) { raw, send in
    let final: Pages = try unpack(raw)
    try require(!attempted && exact(base.pages, final), "Last read mismatch or repeated attempt.")
    try save(raw, to: dir.appendingPathComponent("final.plist"))
    let stored = try Data(contentsOf: backup)
    try require(stored == before.raw, "Backup changed.")
    try audit(review.request, base, review.target)
    try fresh()
    try require(ProcessInfo.processInfo.systemUptime - start < 10, "Freshness window elapsed.")
    // Atomic exclusion across processes. Leave this marker after any uncertainty.
    try save(Data(review.id.uuidString.utf8), to: lock)
    attempted = true
    try send(review.request)
  }
  try require(attempted, "Transport did not send.")
  for n in 1...2 {
    pause()
    let post = try device.read()
    try save(post.raw, to: dir.appendingPathComponent("post-\(n).plist"))
    try save(pack(post.inventory), to: dir.appendingPathComponent("inventory-\(n).plist"))
    try base.check(post, against: review.target)
    try audit(review.request, base, post.pages)
    let native = try PropertyListSerialization.propertyList(from: post.raw, format: nil) as? NSArray
    try require(
      native?.isEqual(review.target as NSArray) == true, "Native readback comparison failed.")
  }
  try save(Data(digest(review.request).utf8), to: dir.appendingPathComponent("verified"))
  try fm.removeItem(at: lock)
  return dir
}

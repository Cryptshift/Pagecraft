import Foundation

typealias Item = [String: Any]
typealias Pages = [[Item]]
struct Failure: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}
func require(_ condition: Bool, _ reason: String) throws {
  if !condition { throw Failure(reason) }
}
func pack(_ object: Any) throws -> Data {
  try PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
}
func unpack<T>(_ data: Data) throws -> T {
  guard let value = try PropertyListSerialization.propertyList(from: data, format: nil) as? T else {
    throw Failure("Unsupported property list.")
  }
  return value
}
// Avoid NSNumber's cross-type equality for metadata such as boolean flags.
func exact(_ a: Any, _ b: Any) -> Bool {
  if let x = a as? Item, let y = b as? Item {
    return x.keys == y.keys && x.allSatisfy { k, v in y[k].map { exact(v, $0) } ?? false }
  }
  if let x = a as? [Any], let y = b as? [Any] {
    return x.count == y.count && zip(x, y).allSatisfy { exact($0, $1) }
  }
  guard let x = try? pack(a), let y = try? pack(b) else { return false }
  return x == y
}
func key(_ i: Item) -> String { i["displayIdentifier"] as? String ?? "" }
func title(_ i: Item) -> String { i["displayName"] as? String ?? "Widget" }
func widget(_ i: Item) -> Bool { i["gridSize"] != nil }
func summary(_ i: Item) -> String {
  if let pages = i["iconLists"] as? Pages, !widget(i) {
    return title(i) + " — "
      + pages.flatMap { $0 }.map { title($0) + " (" + key($0) + ")" }.joined(separator: ", ")
  }
  return title(i) + " (" + key(i) + ")"
}
struct Slot {
  let index: Int, x: Int, y: Int, w: Int, h: Int
}
func slots(_ page: [Item]) -> [Slot] {
  var occupied = Set<Int>()
  var result = [Slot]()
  for (index, i) in page.enumerated() {
    let size = i["gridSize"] as? String
    let w = size == nil ? 1 : size == "small" ? 2 : 4
    let h = size == nil ? 1 : size == "large" ? 4 : 2
    for start in 0..<24 where start % 4 + w <= 4 && start / 4 + h <= 6 {
      let cells = (0..<h).flatMap { row in (0..<w).map { start + row * 4 + $0 } }
      if occupied.isDisjoint(with: cells) {
        occupied.formUnion(cells)
        result.append(Slot(index: index, x: start % 4, y: start / 4, w: w, h: h))
        break
      }
    }
  }
  return result
}
struct Address: Equatable {
  let page: Int, slot: Int
  var label: String { "Page \(page), item \(slot+1)" }
}
func swapped(_ pages: Pages, _ a: Address, _ b: Address) throws -> Pages {
  for i in [a, b] {
    try require(
      i.page > 0 && pages.indices.contains(i.page) && pages[i.page].indices.contains(i.slot)
        && !widget(pages[i.page][i.slot]), "Locked or invalid slot.")
  }
  var draft = pages
  draft[a.page][a.slot] = pages[b.page][b.slot]
  draft[b.page][b.slot] = pages[a.page][a.slot]
  return draft
}
func changes(_ original: Pages, _ draft: Pages) -> [String] {
  var rows = [String]()
  for (p, pair) in zip(original, draft).enumerated() {
    for (i, items) in zip(pair.0, pair.1).enumerated() where !exact(items.0, items.1) {
      rows.append(
        Address(page: p, slot: i).label + "\n" + summary(items.0) + " → " + summary(items.1))
    }
  }
  return rows
}
struct Identity: Equatable {
  let id, model, version, build: String
  var record: [String: String] {
    ["device": id, "model": model, "version": version, "build": build]
  }
}
struct Snapshot {
  let identity: Identity, raw: Data, inventory: [String: String], pages: Pages
  init(_ identity: Identity, _ raw: Data, _ records: [Item]) throws {
    self.identity = identity
    self.raw = raw
    pages = try unpack(raw)
    var apps = [String: String]()
    for item in records {
      guard let type = item["ApplicationType"] as? String else {
        throw Failure("Incomplete inventory.")
      }
      if !["User", "System"].contains(type) { continue }
      guard let id = item["CFBundleIdentifier"] as? String, !id.isEmpty, apps[id] == nil else {
        throw Failure("Missing or duplicate inventory ID.")
      }
      apps[id] = type
    }
    try require(
      Set(apps.values) == ["User", "System"], "Both user and system inventories are required.")
    inventory = apps
    _ = try visible(pages, apps)
  }
  func check(_ fresh: Snapshot, against expected: Pages) throws {
    try require(
      identity == fresh.identity && inventory == fresh.inventory, "Device, OS or inventory changed."
    )
    try require(exact(expected, fresh.pages), "Layout or metadata mismatch.")
  }
}
func visible(_ pages: Pages, _ inventory: [String: String]) throws -> Set<String> {
  try require(pages.count > 1 && pages[0].count <= 4, "Unsupported Dock or page count.")
  var seen = Set<String>()
  func app(_ i: Item) throws {
    let id = key(i)
    try require(
      !id.isEmpty && inventory[id] != nil && i["bundleIdentifier"] as? String == id
        && i["displayName"] is String
        && ["gridSize", "elements", "iconLists", "listType", "iconType"].allSatisfy { i[$0] == nil }
        && seen.insert(id).inserted, "Unknown, duplicate or missing app.")
  }
  for (n, page) in pages.enumerated() {
    try require(
      page.count <= 24 && slots(page).count == page.count,
      "Page does not fit a standard four-column grid.")
    for item in page {
      if widget(item) {
        guard n > 0, let size = item["gridSize"] as? String,
          ["small", "medium", "large"].contains(size),
          item["iconType"] as? String == "custom", let elements = item["elements"] as? [Item],
          !elements.isEmpty,
          elements.allSatisfy({ $0["containerBundleIdentifier"] is String })
        else { throw Failure("Unsupported widget.") }
      } else if item["listType"] as? String == "folder" {
        guard let lists = item["iconLists"] as? Pages, !lists.isEmpty,
          item["displayName"] is String,
          Set(item.keys) == ["listType", "iconLists", "displayName"]
        else { throw Failure("Unsupported folder.") }
        for list in lists {
          try require((1...9).contains(list.count), "Unsupported folder page.")
          try list.forEach(app)
        }
      } else {
        try app(item)
      }
    }
  }
  try require(!seen.isEmpty, "Empty layout.")
  return seen
}
func exclusions(_ base: Snapshot, _ target: Pages) throws -> [String] {
  let old = base.pages
  try require(
    old.map(\.count) == target.map(\.count) && exact(old[0], target[0]),
    "Dock or page shape changed.")
  let all = try visible(old, base.inventory)
  let next = try visible(target, base.inventory)
  try require(all == next, "App inventory changed.")
  var pool = old.dropFirst().flatMap { $0 }.filter { !widget($0) }
  for p in 1..<old.count {
    for (a, b) in zip(old[p], target[p]) {
      if widget(a) {
        try require(exact(a, b), "Widget moved or modified.")
      } else {
        guard let i = pool.firstIndex(where: { exact($0, b) }) else {
          throw Failure("App or folder modified.")
        }
        pool.remove(at: i)
      }
    }
  }
  try require(pool.isEmpty, "Incomplete layout.")
  return Set(base.inventory.keys).subtracting(all).sorted()
}
func audit(_ request: Data, _ base: Snapshot, _ target: Pages) throws {
  let msg: Item = try unpack(request)
  let ignored = try exclusions(base, target)
  guard Set(msg.keys) == ["command", "iconState"], msg["command"] as? String == "setIconState",
    let state = msg["iconState"] as? Item,
    Set(state.keys) == ["buttonBar", "iconLists", "ignored"],
    let dock = state["buttonBar"] as? [Item], let lists = state["iconLists"] as? Pages,
    exact([dock] + lists, target), state["ignored"] as? [String] == ignored
  else { throw Failure("Serialized payload mismatch.") }
}

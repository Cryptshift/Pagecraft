import Foundation

// Every record is invented. The demo never instantiates the USB transport.
func demo() throws -> Snapshot {
  var inventory = [Item]()
  func app(_ name: String) -> Item {
    let id = "example.invalid." + name.lowercased()
    inventory.append([
      "ApplicationType": inventory.isEmpty ? "System" : "User", "CFBundleIdentifier": id,
    ])
    return [
      "displayName": name, "bundleIdentifier": id, "displayIdentifier": id,
      "iconModDate": Date(timeIntervalSinceReferenceDate: 1234.125),
    ]
  }
  func folder(_ name: String, _ names: [String]) -> Item {
    ["listType": "folder", "displayName": name, "iconLists": [names.map(app)]]
  }
  func stack(_ name: String) -> Item {
    [
      "gridSize": "small", "iconType": "custom",
      "elements": [
        ["containerBundleIdentifier": "example.invalid." + name, "settings": Data([1, 2, 3])]
      ], "iconLists": [],
    ]
  }
  let dock = [app("Pine"), folder("Circle", ["Wren", "Moss"]), app("Ripple"), app("Beam")]
  var first = [stack("Sky"), stack("Tide")]
  first += [
    "Field", "Atlas", "North", "Halo", "Sage", "Nest", "Loom", "Orbit", "Chime", "Slate", "Fern",
    "Tonic",
  ].map(app)
  first.append(folder("Outdoors", ["Creek", "Trail", "Peak"]))
  let second = [
    "Spark", "Tempo", "Muse", "Dash", "Cliff", "Reed", "Drift", "Ink", "Lark", "Cloud", "Kite",
    "Breeze",
  ].map(app)
  let third =
    [folder("Studio", ["Frame", "Palette", "Scene"])]
    + ["Rose", "Bay", "Bloom", "Cedar", "Marble", "Ivy", "Stone"].map(app)
  _ = app("Unlisted")
  return try Snapshot(
    Identity(id: "fixture", model: "Sample", version: "0", build: "demo"),
    pack([dock, first, second, third]), inventory)
}

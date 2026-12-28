#if DEVICE
  import AppKit

  private final class Session {
    let handle: OpaquePointer
    let identity: Identity
    init() throws {
      guard let h = pc_open() else {
        throw Failure("Connect exactly one unlocked, trusted USB iPhone.")
      }
      handle = h
      let values = (0..<4).map { String(cString: pc_identity(h, Int32($0))) }
      identity = Identity(id: values[0], model: values[1], version: values[2], build: values[3])
    }
    deinit { pc_close(handle) }
    func read(_ inventory: Bool = false) throws -> Data {
      var bytes: UnsafeMutablePointer<CChar>?
      var size: UInt32 = 0
      defer { free(bytes) }
      let status = inventory ? pc_inventory(handle, &bytes, &size) : pc_read(handle, &bytes, &size)
      guard status == 0, let bytes, size > 0 else { throw Failure("USB read failed.") }
      return Data(bytes: bytes, count: Int(size))
    }
  }
  struct USB: Transport {
    func read() throws -> Snapshot {
      let session = try Session()
      let records: [Item] = try unpack(session.read(true))
      return try Snapshot(session.identity, session.read(), records)
    }
    func withConnection(_ base: Snapshot, _ body: (Data, (Data) throws -> Void) throws -> Void)
      throws
    {
      let session = try Session()
      try require(session.identity == base.identity, "Device changed.")
      let records: [Item] = try unpack(session.read(true))
      let last = try Snapshot(session.identity, session.read(), records)
      try base.check(last, against: base.pages)
      try body(last.raw) { data in
        try require(data.count <= 32 * 1024 * 1024, "Invalid payload size.")
        let result = data.withUnsafeBytes {
          pc_send(session.handle, $0.bindMemory(to: CChar.self).baseAddress, UInt32(data.count))
        }
        try require(result == 0, "Send failed or incomplete. Outcome unknown.")
      }
    }
    func icons(_ snapshot: Snapshot) throws -> Artwork {
      let session = try Session()
      try require(snapshot.identity == session.identity, "Device changed.")
      var art = Artwork()
      for id in try visible(snapshot.pages, snapshot.inventory) {
        var size: UInt64 = 0
        guard let p = pc_icon(session.handle, id, &size) else { continue }
        defer { free(p) }
        if size > 0 && size < 8_000_000 {
          art[id] = NSImage(data: Data(bytes: p, count: Int(size)))
        }
      }
      return art
    }
  }
#endif

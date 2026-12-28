import SwiftUI

typealias Artwork = [String: NSImage]
struct Badge: View {
  let id: String, name: String, art: Artwork, size: CGFloat
  var body: some View {
    Group {
      if let image = art[id] {
        Image(nsImage: image).resizable()
      } else {
        LinearGradient(
          colors: [
            Color(
              hue: Double(id.utf8.reduce(0) { ($0 * 31 + Int($1)) % 360 }) / 360, saturation: 0.7,
              brightness: 0.9), .indigo,
          ], startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .overlay(
          Text(String(name.prefix(1))).font(.system(size: size * 0.5, weight: .medium))
            .foregroundStyle(.white))
      }
    }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.23))
  }
}
struct FolderFace: View {
  let pages: Pages, art: Artwork
  var body: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.fixed(14), spacing: 2), count: 3), spacing: 2) {
      ForEach(0..<9, id: \.self) { n in
        if let first = pages.first, n < first.count {
          Badge(id: key(first[n]), name: title(first[n]), art: art, size: 14)
        } else {
          Color.clear.frame(width: 14, height: 14)
        }
      }
    }.frame(width: 56, height: 56).background(
      .white.opacity(0.28), in: RoundedRectangle(cornerRadius: 14))
  }
}
struct Tile: View {
  let item: Item, art: Artwork
  @State private var expanded = false
  var body: some View {
    if let pages = item["iconLists"] as? Pages {
      Button {
        expanded.toggle()
      } label: {
        FolderFace(pages: pages, art: art)
      }.buttonStyle(.plain).popover(isPresented: $expanded) {
        ScrollView {
          VStack(spacing: 16) {
            Text(title(item)).font(.headline)
            ForEach(pages.indices, id: \.self) { p in
              if p > 0 { Divider() }
              LazyVGrid(columns: Array(repeating: GridItem(.fixed(84)), count: 3), spacing: 14) {
                ForEach(pages[p].indices, id: \.self) { j in
                  let child = pages[p][j]
                  VStack {
                    Badge(id: key(child), name: title(child), art: art, size: 46)
                    Text(title(child)).font(.caption).lineLimit(1)
                  }.help(title(child))
                }
              }
            }
          }.padding()
        }.frame(
          width: 310,
          height: min(430, 80 + CGFloat(pages.reduce(0) { $0 + ($1.count + 2) / 3 }) * 86))
      }
    } else {
      Badge(id: key(item), name: title(item), art: art, size: 56)
    }
  }
}
struct StackTile: View {
  let item: Item, art: Artwork, width: CGFloat, height: CGFloat
  @State private var position: Int?
  var body: some View {
    let elements = item["elements"] as? [Item] ?? []
    let selected = 0
    let index = (position ?? selected) % max(1, elements.count)
    let id = elements.isEmpty ? "" : elements[index]["containerBundleIdentifier"] as? String ?? ""
    let name = id.split(separator: ".").last.map(String.init) ?? "Widget"
    let tone: Color = id.utf8.count.isMultiple(of: 2) ? .teal : .indigo
    Button {
      position = (index + 1) % max(1, elements.count)
    } label: {
      VStack(spacing: 9) {
        Badge(id: id, name: name, art: art, size: 44)
        Text(name).font(.headline)
        if elements.count > 1 {
          HStack(spacing: 4) {
            ForEach(elements.indices, id: \.self) { n in
              Circle().fill(.white.opacity(index == n ? 1 : 0.4)).frame(width: 5, height: 5)
            }
          }
        }
      }.frame(width: width, height: height)
        .background(
          LinearGradient(
            colors: [tone, tone.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing),
          in: RoundedRectangle(cornerRadius: 21))
    }.buttonStyle(.plain).help(elements.count > 1 ? "Click to cycle through this stack" : name)
  }
}
struct Phone: View {
  let pages: Pages, page: Int, art: Artwork, selection: Address?, tap: ((Address) -> Void)?
  var body: some View {
    let grid = slots(pages[page])
    ZStack(alignment: .topLeading) {
      LinearGradient(
        colors: [
          Color(red: 0.08, green: 0.15, blue: 0.32), .indigo,
          Color(red: 0.09, green: 0.42, blue: 0.53),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
      HStack {
        Text("9:41").font(.system(size: 14, weight: .semibold))
        Spacer()
        Image(systemName: "wifi")
        Image(systemName: "battery.100percent")
      }.padding(.horizontal, 28).padding(.top, 16)
      Capsule().fill(.black).frame(width: 102, height: 28).offset(x: 125, y: 10)
      ForEach(grid, id: \.index) { slot in
        let item = pages[page][slot.index]
        let w = CGFloat(slot.w) * 82
        let h = CGFloat(slot.h) * 88
        VStack(spacing: 4) {
          if slot.w > 1 {
            StackTile(item: item, art: art, width: w - 22, height: h - 25)
          } else if let tap {
            let address = Address(page: page, slot: slot.index)
            Button {
              tap(address)
            } label: {
              Group {
                if let lists = item["iconLists"] as? Pages {
                  FolderFace(pages: lists, art: art)
                } else {
                  Badge(id: key(item), name: title(item), art: art, size: 56)
                }
              }
              .overlay(
                RoundedRectangle(cornerRadius: 15).stroke(
                  .yellow, lineWidth: selection == address ? 4 : 0))
            }.buttonStyle(.plain).accessibilityLabel(title(item))
          } else {
            Tile(item: item, art: art)
          }
          Text(
            slot.w > 1
              ? ((item["elements"] as? [Item] ?? []).count > 1 ? "Smart Stack" : "Widget")
              : title(item)
          )
          .font(.system(size: 11, weight: .medium)).lineLimit(1).shadow(color: .black, radius: 2)
          .frame(width: w - 3)
        }.frame(width: w, height: h, alignment: .top)
          .offset(x: 12 + CGFloat(slot.x) * 82, y: 62 + CGFloat(slot.y) * 88)
          .help(summary(item))
      }
      HStack(spacing: 6) {
        ForEach(1..<pages.count, id: \.self) { n in
          Circle().fill(.white.opacity(page == n ? 1 : 0.38)).frame(width: 6, height: 6)
        }
      }.padding(9).background(.black.opacity(0.18), in: Capsule()).frame(width: 352).offset(y: 592)
      HStack(spacing: 26) {
        ForEach(pages[0].indices, id: \.self) { j in
          Tile(item: pages[0][j], art: art).help(title(pages[0][j]))
        }
      }.frame(width: 332, height: 82).background(
        .white.opacity(0.23), in: RoundedRectangle(cornerRadius: 31)
      ).offset(x: 10, y: 632)
      Capsule().fill(.white).frame(width: 110, height: 4).offset(x: 121, y: 722)
      if grid.count != pages[page].count {
        Text("Layout exceeds this grid. Review the list.").padding().background(.black).offset(
          y: 310)
      }
    }.frame(width: 352, height: 734).foregroundStyle(.white)
      .clipShape(RoundedRectangle(cornerRadius: 47))
      .overlay(RoundedRectangle(cornerRadius: 47).strokeBorder(.black, lineWidth: 5))
  }
}

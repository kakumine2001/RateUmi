import Network
import SwiftUI

@MainActor @Observable
final class Store {
  private let monitor = NWPathMonitor()
  let currencies: [Currency]
  var wallet: Wallet {
    didSet { UserDefaults.standard.set(try? JSONEncoder().encode(wallet), forKey: "wallet") }
  }
  private var history: Table
  var table: Table { history.selecting(wallet.cards) }
  var status = "bundled"
  var failed = false
  var busy = false
  private let cache = FileManager.default.urls(
    for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Rates.json")
  var locale: Locale { Locale(identifier: wallet.language) }
  var direction: LayoutDirection {
    locale.language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
  }

  init() {
    let bundle = Bundle.main
    let list = try! JSONDecoder().decode(
      [Currency].self,
      from: Data(contentsOf: bundle.url(forResource: "Currencies", withExtension: "json")!))
    currencies = list
    let codes = list.map(\.code)
    history = try! Table(
      Data(contentsOf: bundle.url(forResource: "Rates", withExtension: "json")!), codes: codes)
    if let data = UserDefaults.standard.data(forKey: "wallet"),
      let saved = try? JSONDecoder().decode(Wallet.self, from: data),
      saved.cards.contains(saved.base), Set(saved.cards).isSubset(of: codes),
      Set(saved.cards).count == saved.cards.count,
      saved.target == saved.cards.first(where: { $0 == saved.target && $0 != saved.base }),
      saved.cards.count == 1 || saved.target != nil
    {
      wallet = saved
      wallet.language = AppLanguage.resolve(saved.language)
    } else {
      wallet = Wallet(pair: Currency.pair(list))
    }
    if let cached = try? Table(Data(contentsOf: cache), codes: codes),
      cached.days.last!.key >= history.days.last!.key, cached.latest.key >= history.latest.key
    {
      history = cached
      status = "cached"
    }
  }

  func watchNetwork() {
    monitor.pathUpdateHandler = { [weak self] path in
      guard path.status == .satisfied else { return }
      Task { @MainActor in
        if self?.failed == true { await self?.refresh() }
      }
    }
    monitor.start(queue: DispatchQueue(label: "RateUmi.connectivity"))
  }

  func t(_ key: String) -> String {
    let path = Bundle.main.path(forResource: wallet.language, ofType: "lproj")
    return (path.flatMap { Bundle(path: $0) } ?? Bundle.main).localizedString(
      forKey: key, value: key, table: nil)
  }
  func currency(_ code: String) -> Currency { currencies.first { $0.code == code }! }

  func refresh(force: Bool = false) async {
    guard !busy else { return }
    let defaults = UserDefaults.standard
    if !force, status != "bundled",
      let checked = defaults.object(forKey: "checked") as? Date,
      (0..<3600).contains(Date().timeIntervalSince(checked))
    {
      return
    }
    busy = true
    defer { busy = false }
    do {
      let now = Date()
      let url = Table.url(now: now)
      let (data, response) = try await URLSession.shared.data(
        for: URLRequest(url: url, timeoutInterval: 15))
      guard (response as? HTTPURLResponse)?.statusCode == 200 else {
        throw URLError(.badServerResponse)
      }
      let codes = Set(currencies.map(\.code))
      let previous = history
      let file = cache
      history = try await Task.detached(priority: .utility) {
        let next = try previous.updating(data, codes: codes, now: now)
        try FileManager.default.createDirectory(
          at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try next.encoded().write(to: file, options: .atomic)
        return next
      }.value
      defaults.set(Date(), forKey: "checked")
      status = "synced"
      failed = false
    } catch { failed = true }
  }
}

@main
struct RateUmiApp: App {
  @State private var store = Store()
  @State private var monitoring = false
  @Environment(\.scenePhase) private var scene
  var body: some Scene {
    WindowGroup {
      Home(store: store)
        .preferredColorScheme(.dark)
        .environment(\.locale, store.locale)
        .environment(\.layoutDirection, store.direction)
        .tint(.rateUmi)
        .task(id: scene) {
          if !monitoring {
            monitoring = true
            store.watchNetwork()
          }
          if scene == .active { await store.refresh() }
        }
    }
  }
}

extension Color {
  static let rateUmi = Color(red: 1, green: 0.4, blue: 0.08)
  static let ink = Color(red: 0.047, green: 0.047, blue: 0.059)
  static let panel = Color(red: 0.125, green: 0.125, blue: 0.142)
}

enum Page: String, Identifiable {
  case add, choose, history, settings, trend
  var id: String { rawValue }
}

struct Home: View {
  @Bindable var store: Store
  @State private var page: Page?
  @State private var replacing: String?
  @State private var editing: String?
  @State private var draft = ""
  @State private var dirty = false
  @State private var copied = false
  @FocusState private var focus: String?
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.scenePhase) private var scene

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        HStack(spacing: 10) {
          Path { mark in
            for offset in [CGPoint.zero, CGPoint(x: -4, y: 12)] {
              mark.move(to: CGPoint(x: 11 + offset.x, y: 4 + offset.y))
              mark.addLine(to: CGPoint(x: 36 + offset.x, y: 4 + offset.y))
              mark.addLine(to: CGPoint(x: 29 + offset.x, y: 13 + offset.y))
              mark.addLine(to: CGPoint(x: 4 + offset.x, y: 13 + offset.y))
              mark.closeSubpath()
            }
          }.fill(Color.rateUmi).frame(width: 36, height: 30).accessibilityHidden(true)
          Text(verbatim: Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "RateUmi")
            .font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.6)
          Spacer()
          headerButton(.history, "clock.arrow.circlepath")
          headerButton(.settings, "slider.horizontal.3")
        }.padding(.horizontal, 18).padding(.vertical, 10)
        ScrollViewReader { proxy in
          List {
            ForEach(store.wallet.cards, id: \.self) { code in
              card(code).id(code)
            }
            .onMove { indices, destination in
              finish()
              store.wallet.cards.move(fromOffsets: indices, toOffset: destination)
            }
            .listRowInsets(EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            if store.wallet.cards.count < store.currencies.count {
              Button {
                finish()
                replacing = nil
                page = .add
              } label: {
                Label(store.t("add"), systemImage: "plus").font(.headline)
                  .frame(maxWidth: .infinity, minHeight: 50)
                  .background(Color.panel.opacity(0.7), in: RoundedRectangle(cornerRadius: 17))
              }.buttonStyle(.plain).foregroundStyle(Color.rateUmi)
                .listRowSeparator(.hidden).listRowBackground(Color.clear)
            }
            if let target = store.wallet.target {
              Trend(store: store, target: target, detail: false) {
                finish()
                page = .trend
              }
              .listRowSeparator(.hidden).listRowBackground(Color.clear)
            }
          }
          .listStyle(.plain).scrollContentBackground(.hidden)
          .scrollDismissesKeyboard(.immediately)
          .onAppear { proxy.scrollTo(store.wallet.base) }
          .onChange(of: store.wallet.cards.count) { old, new in
            if new > old, let code = store.wallet.cards.last { proxy.scrollTo(code) }
          }
        }
      }
      .frame(maxWidth: 620)
      .frame(maxWidth: .infinity).background(Color.ink.ignoresSafeArea())
      .onChange(of: scene) { _, phase in if phase != .active { finish() } }
      .onChange(of: focus) { _, code in
        if code != editing { finish(clearFocus: false) }
        if let code {
          store.wallet.activate(code, table: store.table)
          editing = code
          draft = store.wallet.display(code, table: store.table).replacingOccurrences(
            of: ",", with: "")
          DispatchQueue.main.async {
            UIApplication.shared.sendAction(
              #selector(UIResponderStandardEditActions.selectAll(_:)), to: nil, from: nil, for: nil)
          }
        }
      }
      .toolbar {
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button(store.t("done")) { finish() }
        }
      }
      .toolbar(.hidden, for: .navigationBar)
    }
    .overlay(alignment: .bottom) {
      if copied { Text(store.t("copied")).padding().background(.regularMaterial, in: Capsule()) }
    }
    .task(id: copied) {
      if copied {
        try? await Task.sleep(for: .seconds(1.3))
        copied = false
      }
    }
    .sheet(item: $page) { item in
      Panel(store: store, page: item, replacing: replacing)
        .id(store.direction)
        .environment(\.locale, store.locale)
        .environment(\.layoutDirection, store.direction)
    }
  }

  func finish(clearFocus: Bool = true) {
    if dirty { store.wallet.record(store.table) }
    dirty = false
    editing = nil
    if clearFocus { focus = nil }
  }

  func headerButton(_ item: Page, _ symbol: String) -> some View {
    Button {
      finish()
      page = item
    } label: {
      Image(systemName: symbol).font(.title3).frame(width: 44, height: 44)
        .background(Color.panel, in: Circle())
    }.foregroundStyle(.white).accessibilityLabel(store.t(item.rawValue))
  }

  func card(_ code: String) -> some View {
    let currency = store.currency(code)
    let active = code == store.wallet.base
    let value = store.wallet.display(code, table: store.table)
    let height: CGFloat = store.wallet.cards.count > 2 ? 148 : 176
    return ZStack(alignment: .trailing) {
      Rectangle().fill(
        active
          ? LinearGradient(
            colors: [Color(red: 1, green: 0.56, blue: 0.18), .rateUmi], startPoint: .topLeading,
            endPoint: .bottomTrailing)
          : LinearGradient(colors: [.panel], startPoint: .top, endPoint: .bottom)
      )
      .onTapGesture {
        finish()
        store.wallet.activate(code, table: store.table)
      }
      .accessibilityLabel(code).accessibilityAddTraits(.isButton)
      Landmark(code: code, active: active, moving: !reduced)
        .frame(width: height * 1.22, height: height).offset(x: 12)
        .opacity(value.count > 8 ? 0.32 : 1).allowsHitTesting(false)
      VStack(spacing: 4) {
        HStack(spacing: 8) {
          Button {
            finish()
            replacing = code
            page = .choose
          } label: {
            HStack {
              Text(currency.flag).font(.title)
              Text(code).font(.title2.bold())
              Image(systemName: "chevron.down").font(.subheadline.bold())
            }.frame(minHeight: 44)
          }
          Spacer()
          if store.wallet.cards.count > 1 {
            Button {
              finish()
              store.wallet.remove(code, table: store.table)
            } label: {
              icon("trash")
            }.accessibilityLabel(store.t("remove") + " " + code)
          }
          Button {
            finish()
            UIPasteboard.general.string = value.replacingOccurrences(of: ",", with: "")
            copied = true
          } label: {
            icon("doc.on.doc")
          }.accessibilityLabel(store.t("copy") + " " + code)
        }
        Spacer(minLength: 0)
        HStack(spacing: 6) {
          Text(currency.symbol).font(.system(size: 32, weight: .medium)).opacity(0.7)
            .lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: 64, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
            .onTapGesture {
              finish()
              store.wallet.activate(code, table: store.table)
            }
          TextField(
            "0",
            text: Binding(
              get: { editing == code ? draft : value },
              set: { raw in
                guard editing == code else { return }
                draft = Money.clean(raw)
                store.wallet.amount =
                  Decimal(string: draft, locale: Locale(identifier: "en_US_POSIX")) ?? 0
                store.wallet.converted = false
                dirty = true
              })
          )
          .font(.system(size: height * 0.35, weight: .semibold)).monospacedDigit()
          .minimumScaleFactor(0.29).keyboardType(.decimalPad).focused($focus, equals: code)
          .tint(active ? .black : .rateUmi).accessibilityLabel(code + " " + store.t("amount"))
        }
      }.padding(.horizontal, 19).padding(.vertical, 15)
    }.environment(\.layoutDirection, .leftToRight)
      .frame(height: height).clipShape(RoundedRectangle(cornerRadius: 26))
      .foregroundStyle(active ? Color.ink : .white).buttonStyle(.plain)
      .accessibilityHint(store.t("move"))
      .accessibilityAction(named: Text(store.t("up"))) { reorder(code, by: -1) }
      .accessibilityAction(named: Text(store.t("down"))) { reorder(code, by: 1) }
  }

  func reorder(_ code: String, by offset: Int) {
    guard let index = store.wallet.cards.firstIndex(of: code),
      store.wallet.cards.indices.contains(index + offset)
    else { return }
    finish()
    store.wallet.cards.swapAt(index, index + offset)
  }

  func icon(_ name: String) -> some View {
    Image(systemName: name).font(.body.weight(.medium))
      .frame(width: 38, height: 38).background(.white.opacity(0.2), in: Circle())
      .frame(width: 44, height: 44).contentShape(Rectangle())
  }
}

struct Landmark: View {
  let code: String
  let active, moving: Bool
  var body: some View {
    GeometryReader { g in
      let h = g.size.height
      let ink = active ? Color.brown.opacity(0.72) : Color.white.opacity(0.24)
      Circle().fill(.white.opacity(0.05)).stroke(ink.opacity(0.45))
        .frame(width: h, height: h).offset(x: h * 0.19, y: h * 0.05)
      Group {
        if let image = UIImage(named: code) {
          Image(uiImage: image).renderingMode(.template).resizable()
        } else {
          Image(systemName: "globe").resizable().scaledToFit()
        }
      }.foregroundStyle(ink)
        .frame(width: h * 0.97, height: h * 0.75).offset(x: h * 0.13, y: h * 0.23)
      if active {
        Ellipse().stroke(.white.opacity(0.8), lineWidth: 1.2)
          .frame(width: h * 1.43, height: h * 0.4).rotationEffect(.degrees(-35))
          .offset(x: -h * 0.06, y: h * 0.35)
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { time in
          let p =
            moving
            ? CGFloat(
              time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 7) / 7)
            : 0.35
          Image(systemName: "airplane").font(.system(size: h * 0.155))
            .rotationEffect(.degrees(-56 + 26 * Double(p)))
            .opacity(Double(min(1, p * 7, (1 - p) * 5)))
            .position(x: h * (0.09 + 0.2 * p + 0.48 * p * p), y: h * (0.9 - 0.61 * p))
        }
      }
    }.accessibilityHidden(true)
  }
}

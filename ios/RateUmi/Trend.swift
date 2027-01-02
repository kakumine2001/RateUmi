import Charts
import SwiftUI

struct Trend: View {
  @Bindable var store: Store
  let target: String
  let detail: Bool
  var open: () -> Void
  @State private var selected: Date?

  var body: some View {
    let base = store.wallet.base
    let period = store.wallet.period
    let points = store.table.series(from: base, to: target, period: period)
    let first = points[0]
    let last = points[points.count - 1]
    let low = points.min { $0.value < $1.value }!
    let high = points.max { $0.value < $1.value }!
    let change = (last.value / first.value - 1) * 100
    let point = nearest(selected, in: points) ?? last
    let pad = max((high.value - low.value) * 0.08, high.value * 0.00001)
    let floor = low.value - pad
    let dateLabel = store.t("date")
    let rateLabel = store.t("rate")
    let lowLabel = store.t("low")
    VStack(alignment: .leading, spacing: 12) {
      if store.wallet.cards.count > 2 {
        HStack {
          Text(base + " →").bold()
          ScrollView(.horizontal, showsIndicators: false) {
            HStack {
              ForEach(store.wallet.cards.filter { $0 != base }, id: \.self) { code in
                Button {
                  selected = nil
                  store.wallet.target = code
                } label: {
                  Text(store.currency(code).flag + " " + code).font(.subheadline.bold())
                    .padding(.horizontal, 12).frame(height: 40)
                    .background(code == target ? Color.rateUmi : Color.panel, in: Capsule())
                    .foregroundStyle(code == target ? Color.ink : .white)
                }
              }
            }
          }
        }.environment(\.layoutDirection, .leftToRight)
          .accessibilityLabel(store.t("compare"))
      }
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text(detail ? "\(base) → \(target)" : quote(last)).bold().lineLimit(1).minimumScaleFactor(
            0.65)
          Spacer(minLength: 4)
          HStack(spacing: 6) {
            Text("\(period)" + store.t("days"))
            Text(String(format: "%+.2f%%", change)).environment(\.layoutDirection, .leftToRight)
          }
          .font(.subheadline.bold()).foregroundStyle(change < 0 ? Color.red : .mint)
          if !detail { Image(systemName: "chevron.forward").foregroundStyle(.secondary) }
        }
        if detail {
          Text(date(point, full: true)).foregroundStyle(.secondary)
          Text(quote(point)).font(.title2.bold()).minimumScaleFactor(0.6).lineLimit(1)
          Text(
            store.wallet.display(base, table: store.table) + " " + base + " → "
              + Money.format(store.wallet.amount * point.rate, store.wallet.places) + " " + target
          )
          .environment(\.layoutDirection, .leftToRight)
          .foregroundStyle(.secondary)
        }
        Chart {
          ForEach(points) { p in
            AreaMark(
              x: .value(dateLabel, p.date), yStart: .value(lowLabel, floor), yEnd: .value(rateLabel, p.value)
            )
            .foregroundStyle(
              LinearGradient(
                colors: [.rateUmi.opacity(0.32), .clear], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value(dateLabel, p.date), y: .value(rateLabel, p.value))
              .foregroundStyle(Color.rateUmi).lineStyle(StrokeStyle(lineWidth: 2.4, lineJoin: .round))
          }
          RuleMark(y: .value(store.t("start"), first.value)).foregroundStyle(.white.opacity(0.25))
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 5]))
          if detail {
            RuleMark(x: .value(dateLabel, point.date)).foregroundStyle(.secondary)
              .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
          }
          PointMark(x: .value(dateLabel, point.date), y: .value(rateLabel, point.value))
            .foregroundStyle(Color.rateUmi).symbolSize(70)
        }
        .environment(\.layoutDirection, .leftToRight)
        .chartYScale(domain: floor...(high.value + pad))
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .chartXSelection(
          value: Binding<Date?>(get: { selected }, set: { if let day = $0 { selected = day } })
        )
        .allowsHitTesting(detail)
        .frame(height: detail ? 215 : 82)
        HStack {
          Text(date(first))
          Spacer()
          Text(date(last))
        }.font(.caption).foregroundStyle(.secondary).environment(\.layoutDirection, .leftToRight)
      }
      .contentShape(Rectangle())
      .onTapGesture { if !detail { open() } }
      .accessibilityAction(named: Text(store.t("trend"))) { open() }
      if detail {
        Picker(store.t("trend"), selection: $store.wallet.period) {
          ForEach([7, 30, 90], id: \.self) { days in
            Text(String(days) + store.t("days")).tag(days)
          }
        }.pickerStyle(.segmented).onChange(of: period) { selected = nil }
        HStack {
          stat("low", low)
          stat("high", high)
        }
        Info(store: store)
      } else {
        Text(last.id + " · " + store.t(store.status)).font(.caption).foregroundStyle(.secondary)
      }
    }.buttonStyle(.plain).monospacedDigit()
  }

  func nearest(_ date: Date?, in points: [Quote]) -> Quote? {
    guard let date else { return nil }
    return points.min {
      abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
    }
  }

  func date(_ p: Quote, full: Bool = false) -> String {
    let f = DateFormatter()
    f.locale = store.locale
    f.timeZone = TimeZone(secondsFromGMT: 0)
    f.setLocalizedDateFormatFromTemplate(full ? "yMMMd" : "MMMd")
    return f.string(from: p.date)
  }

  func price(_ p: Quote) -> String {
    Money.format(p.rate, min(14, max(2, 5 - Int(Foundation.floor(log10(p.value))))))
  }

  func quote(_ p: Quote) -> String { "1 " + store.wallet.base + " = " + price(p) + " " + target }

  func stat(_ key: String, _ p: Quote) -> some View {
    Button {
      selected = p.date
    } label: {
      VStack(alignment: .leading, spacing: 7) {
        Text(store.t(key) + " · " + date(p)).font(.caption).foregroundStyle(.secondary)
        Text(price(p)).font(.headline)
      }.frame(maxWidth: .infinity, alignment: .leading).padding().background(
        Color.panel, in: RoundedRectangle(cornerRadius: 16))
    }
  }
}

struct Info: View {
  let store: Store
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Text(store.t("rates")).bold()
      Text(store.table.latest.key + " · " + store.t(store.status) + " · Frankfurter")
      Text(store.t("note")).foregroundStyle(.secondary)
      if store.failed { Text(store.t("failed")).foregroundStyle(Color.rateUmi) }
      Button {
        Task { await store.refresh(force: true) }
      } label: {
        if store.busy {
          ProgressView()
        } else {
          Label(store.t("refresh"), systemImage: "arrow.clockwise").foregroundStyle(Color.rateUmi)
        }
      }.disabled(store.busy)
    }.font(.subheadline).padding(.vertical, 10)
  }
}

struct Panel: View {
  @Bindable var store: Store
  let page: Page
  let replacing: String?
  @Environment(\.dismiss) private var dismiss
  @State private var confirm = false

  var body: some View {
    NavigationStack {
      Group {
        switch page {
        case .trend:
          if let target = store.wallet.target {
            ScrollView { Trend(store: store, target: target, detail: true) {}.padding() }
          }
        case .settings:
          Form {
            Section(store.t("places")) {
              Picker(store.t("places"), selection: $store.wallet.places) {
                ForEach([0, 2, 4, 6], id: \.self) { Text(String($0)).tag($0) }
              }.pickerStyle(.segmented)
            }
            Section {
              NavigationLink {
                LanguagePicker(store: store)
              } label: {
                LabeledContent {
                  Text(AppLanguage(store.wallet.language, in: store.locale).nativeName)
                } label: {
                  Label(store.t("language"), systemImage: "globe")
                }
              }
              .accessibilityIdentifier("languagePicker")
            }
            Info(store: store)
          }
        case .history:
          if store.wallet.records.isEmpty {
            ContentUnavailableView(store.t("empty"), systemImage: "clock")
          } else {
            List {
              ForEach(store.wallet.records.indices, id: \.self) { index in
                Text(store.wallet.records[index]).textSelection(.enabled).monospacedDigit()
                  .environment(\.layoutDirection, .leftToRight)
              }
              Button(store.t("clear"), role: .destructive) { confirm = true }
            }.confirmationDialog(store.t("clear"), isPresented: $confirm) {
              Button(store.t("clear"), role: .destructive) { store.wallet.records.removeAll() }
              Button(store.t("cancel"), role: .cancel) {}
            }
          }
        case .add, .choose:
          CurrencyPicker(store: store, replacing: replacing)
        }
      }.navigationTitle(store.t(page.rawValue))
        .toolbar { Button(store.t("done")) { dismiss() } }
    }
  }
}

private struct CurrencyPicker: View {
  let store: Store
  let replacing: String?
  @Environment(\.dismiss) private var dismiss
  @State private var query = ""

  var body: some View {
    let selected = Set(store.wallet.cards)
    let options = CurrencyOptions(store.currencies, selected: selected, replacing: replacing,
                                  query: query, locale: store.locale)
    List {
      if let matches = options.matches {
        rows(matches)
      } else {
        if let replacing, selected.count > 1 {
          Button(store.t("remove") + " " + replacing, role: .destructive) {
            store.wallet.remove(replacing, table: store.table)
            dismiss()
          }
        }
        if !options.popular.isEmpty {
          section(store.t("commonCurrencies"), index: "★", currencies: options.popular)
        }
        ForEach(options.groups) { group in
          section(group.id, index: group.id, currencies: group.currencies)
        }
      }
    }
    .overlay {
      if options.matches?.isEmpty == true {
        ContentUnavailableView(store.t("noCurrencies"), systemImage: "magnifyingglass")
      }
    }
    .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text(store.t("searchCurrency")))
  }

  @ViewBuilder
  private func section(_ title: String, index: String, currencies: [Currency]) -> some View {
    let content = Section(title) { rows(currencies) }
    if #available(iOS 26, *) {
      content.sectionIndexLabel(index)
    } else {
      content
    }
  }

  private func rows(_ results: [Currency]) -> some View {
    ForEach(results) { currency in
      Button {
        store.wallet.set(currency.code, replacing: replacing)
        dismiss()
      } label: {
        HStack {
          Text(currency.flag).font(.title)
          Text(currency.code).bold()
          Text(currency.name(in: store.locale)).foregroundStyle(.secondary)
          Spacer()
          if currency.code == replacing {
            Image(systemName: "checkmark").foregroundStyle(Color.rateUmi)
          }
        }.padding(.vertical, 5)
      }.foregroundStyle(.white)
        .accessibilityIdentifier("currency-" + currency.code)
    }
  }
}

private struct LanguagePicker: View {
  let store: Store
  @Environment(\.dismiss) private var dismiss
  @State private var query = ""

  private var languages: [AppLanguage] {
    let locale = store.locale
    let current = store.wallet.language
    return AppLanguage.supported.map { AppLanguage($0, in: locale) }
      .filter { $0.matches(query) }
      .sorted {
        if $0.id == current { return $1.id != current }
        if $1.id == current { return false }
        return $0.displayName.compare($1.displayName, locale: locale) == .orderedAscending
      }
  }

  var body: some View {
    let results = languages
    List(results) { language in
      let selected = language.id == store.wallet.language
      Button {
        store.wallet.language = language.id
        dismiss()
      } label: {
        HStack {
          VStack(alignment: .leading, spacing: 3) {
            Text(language.nativeName).foregroundStyle(.primary)
            if language.nativeName != language.displayName {
              Text(language.displayName).font(.subheadline).foregroundStyle(.secondary)
            }
          }
          Spacer()
          if selected {
            Image(systemName: "checkmark").foregroundStyle(Color.rateUmi).accessibilityHidden(true)
          }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(selected ? .isSelected : [])
      .accessibilityIdentifier("language-" + language.id)
    }
    .overlay {
      if results.isEmpty {
        ContentUnavailableView(store.t("noResults"), systemImage: "magnifyingglass")
      }
    }
    .navigationTitle(store.t("language"))
    .navigationBarTitleDisplayMode(.inline)
    .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text(store.t("search")))
  }
}

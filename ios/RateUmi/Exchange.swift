import Foundation

struct Currency: Decodable, Identifiable {
  let code, flag, symbol, zh, en: String
  let ja: String?
  let aliases: [String]?
  let locations: [String]
  var id: String { code }

  func name(in locale: Locale) -> String {
    if locale.identifier == "zh-Hans" { return zh }
    if locale.language.languageCode == "ja", let ja { return ja }
    if let name = locale.localizedString(forCurrencyCode: code), name != code { return name }
    return en
  }

  func matches(_ query: String, in locale: Locale) -> Bool {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if term.isEmpty || code.contains(term.uppercased()) { return true }
    let names = [zh, en, symbol, flag, name(in: locale)] + (aliases ?? [])
    if names.contains(where: { $0.localizedStandardContains(term) }) { return true }
    return locations.contains { region in
      guard region.count == 2 else { return false }
      return locale.localizedString(forRegionCode: region)?.localizedStandardContains(term) == true
    }
  }

  static func pair(
    _ currencies: [Currency], zone: String = TimeZone.current.identifier,
    region: String = Locale.current.region?.identifier ?? ""
  ) -> [String] {
    let local =
      currencies.first { $0.locations.contains(zone) }
      ?? currencies.first { $0.locations.contains(region) }
    return ["USD", local?.code == "USD" ? "EUR" : local?.code ?? "EUR"]
  }
}

struct CurrencyOptions {
  struct Group: Identifiable {
    let id: String
    let currencies: [Currency]
  }

  private static let common = ["USD", "JPY", "CNY", "EUR", "HKD", "GBP", "KRW", "TWD", "AUD", "SGD"]
  let popular: [Currency]
  let groups: [Group]
  let matches: [Currency]?

  init(_ catalog: [Currency], selected: Set<String>, replacing: String?, query: String, locale: Locale) {
    let available = catalog.filter { !selected.contains($0.code) || $0.code == replacing }
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if !term.isEmpty {
      let code = term.uppercased()
      func rank(_ item: Currency) -> Int {
        if item.code == code { return 0 }
        if item.code.hasPrefix(code) { return 1 }
        return 2
      }
      matches = available.filter { $0.matches(term, in: locale) }.sorted {
        (rank($0), $0.code) < (rank($1), $1.code)
      }
      popular = []
      groups = []
      return
    }

    matches = nil
    var byCode = Dictionary(uniqueKeysWithValues: available.map { ($0.code, $0) })
    popular = Self.common.compactMap { byCode.removeValue(forKey: $0) }
    let sections = Dictionary(grouping: byCode.values) { String($0.code.prefix(1)) }
    groups = sections.keys.sorted().map { letter in
      Group(id: letter, currencies: sections[letter]!.sorted { $0.code < $1.code })
    }
  }
}

struct Quote: Identifiable {
  let id: String
  let date: Date
  let rate: Decimal
  var value: Double { NSDecimalNumber(decimal: rate).doubleValue }
}

struct Table {
  // The bundle and cache use one map per date. Frankfurter v2 sends one row per quote.
  private struct Response: Codable {
    let base: String
    let rates: [String: [String: Decimal]]
  }

  private struct Row: Decodable {
    let date, base, quote: String
    let rate: Decimal
  }

  struct Day {
    let key: String
    let date: Date
    let prices: [String: Decimal]
  }
  let days: [Day]
  private(set) var latest: Day

  static func iso() -> DateFormatter {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(secondsFromGMT: 0)
    f.dateFormat = "yyyy-MM-dd"
    return f
  }

  static func url(now: Date) -> URL {
    let start = iso().string(from: now.addingTimeInterval(-100 * 86400))
    return URL(string: "https://api.frankfurter.dev/v2/rates?from=\(start)")!
  }

  init(_ data: Data, codes: [String]) throws {
    let response = try JSONDecoder().decode(Response.self, from: data)
    guard response.base == "EUR" else { throw CocoaError(.fileReadCorruptFile) }
    try self.init(rates: response.rates, codes: Set(codes))
  }

  private init(rates: [String: [String: Decimal]], codes: Set<String>) throws {
    let iso = Self.iso()
    days = rates.keys.sorted().compactMap { key in
      guard let date = iso.date(from: key), iso.string(from: date) == key,
        let prices = rates[key], prices["EUR"] == 1,
        prices.values.allSatisfy({ $0.isFinite && $0 > 0 })
      else { return nil }
      return Day(key: key, date: date, prices: prices)
    }
    let complete = days.filter { codes.isSubset(of: $0.prices.keys) }
    guard complete.count >= 20, let last = complete.last else {
      throw CocoaError(.fileReadCorruptFile)
    }
    latest = last
  }

  // Use the same fixing for every visible card, even when switching the base.
  func selecting(_ cards: [String]) -> Table {
    var result = self
    if let day = days.last(where: { day in cards.allSatisfy { day.prices[$0] != nil } }) {
      result.latest = day
    }
    return result
  }

  func encoded() throws -> Data {
    let rates = Dictionary(uniqueKeysWithValues: days.map { ($0.key, $0.prices) })
    return try JSONEncoder().encode(Response(base: "EUR", rates: rates))
  }

  // v1 cache files contain ECB quotes without an explicit EUR leg. Preserve newer
  // trading days on an offline upgrade, keeping the bundled cross rates intact.
  func restoring(_ data: Data, codes: [String], now: Date) throws -> Table {
    let response = try JSONDecoder().decode(Response.self, from: data)
    guard response.base == "EUR" else { throw CocoaError(.fileReadCorruptFile) }
    let today = Self.iso().string(from: now)
    var rates = response.rates.filter { $0.key <= today }
    if rates.values.allSatisfy({ $0["EUR"] == nil }) {
      let available = Set(codes)
      rates = rates.filter { $0.key > days.last!.key && $0.value["USD"] != nil }
      guard !rates.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
      for key in rates.keys {
        rates[key] = rates[key]?.filter { available.contains($0.key) }
        rates[key]?["EUR"] = 1
      }
      for day in days { rates[day.key] = day.prices }
    }
    let cached = try Table(rates: rates, codes: Set(codes))
    guard cached.days.last!.key >= days.last!.key, cached.latest.key >= latest.key else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return cached
  }

  func updating(_ data: Data, codes: Set<String>, now: Date) throws -> Table {
    let rows = try JSONDecoder().decode([Row].self, from: data)
    let iso = Self.iso()
    let today = iso.string(from: now)
    var incoming = [String: [String: Decimal]]()
    for row in rows where codes.contains(row.quote) && row.date <= today {
      guard row.base == "EUR", row.rate.isFinite, row.rate > 0,
        row.quote != "EUR" || row.rate == 1, incoming[row.date]?[row.quote] == nil
      else { throw URLError(.badServerResponse) }
      incoming[row.date, default: [:]][row.quote] = row.rate
    }
    // Keep the recent window plus complete dates for offline use if a provider stops
    // reporting a currency. A missing code must not block updates to the others.
    let cutoff = iso.string(from: now.addingTimeInterval(-100 * 86400))
    let validKeys = incoming.keys.filter { key in
      guard key >= cutoff, let date = iso.date(from: key), iso.string(from: date) == key,
        let prices = incoming[key] else { return false }
      return prices.keys.contains { $0 != "EUR" }
    }
    guard validKeys.count >= 20, let last = validKeys.max(), last >= days.last!.key,
      last >= iso.string(from: now.addingTimeInterval(-7 * 86400))
    else { throw URLError(.badServerResponse) }

    var merged = [String: [String: Decimal]]()
    for key in validKeys {
      merged[key] = incoming[key]
      merged[key]?["EUR"] = 1
    }
    var backups = 0
    for day in days.reversed() {
      let complete = codes.isSubset(of: day.prices.keys)
      if day.key < cutoff && (!complete || backups >= 20) { continue }
      if complete { backups += 1 }
      merged[day.key, default: [:]].merge(day.prices) { current, _ in current }
    }
    return try Table(rates: merged, codes: codes)
  }

  func convert(_ amount: Decimal, from: String, to: String) -> Decimal {
    if from == to { return amount }
    return amount * latest.prices[to]! / latest.prices[from]!
  }

  func series(from: String, to: String, period: Int) -> [Quote] {
    let start = latest.date.addingTimeInterval(-86400 * Double(period))
    return days.compactMap { day in
      guard day.date >= start, day.date <= latest.date,
        let base = day.prices[from], let quote = day.prices[to] else { return nil }
      return Quote(id: day.key, date: day.date, rate: quote / base)
    }
  }
}

enum Money {
  static func clean(_ text: String) -> String {
    var s = ""
    for scalar in text.precomposedStringWithCompatibilityMapping.unicodeScalars {
      if scalar.properties.numericType == .decimal, let digit = scalar.properties.numericValue {
        s += String(Int(digit))
      } else if scalar == "." || scalar == "٫" || scalar == "،" {
        s += "."
      } else if scalar == "," {
        s += ","
      }
    }
    if let comma = s.lastIndex(of: ","), let dot = s.lastIndex(of: ".") {
      s.removeAll { $0 == (comma < dot ? "," : ".") }
    } else if !s.hasPrefix("0"), s.range(
      of: #"^([0-9]{1,3}(,[0-9]{3})+|[0-9]{1,2}(,[0-9]{2})+,[0-9]{3})$"#,
      options: .regularExpression) != nil
    {
      s.removeAll { $0 == "," }
    }
    let parts = s.split(omittingEmptySubsequences: false) { $0 == "." || $0 == "," }
    let whole = parts[0].drop(while: { $0 == "0" }).prefix(12)
    let fraction = parts.dropFirst().joined().prefix(8)
    return (whole.isEmpty && !s.isEmpty ? "0" : String(whole))
      + (parts.count > 1 ? "." + fraction : "")
  }

  static func format(_ amount: Decimal, _ places: Int, grouped: Bool = true) -> String {
    var digits = places
    var n = amount
    var rounded = Decimal()
    repeat {
      NSDecimalRound(&rounded, &n, digits, .plain)
      if rounded != 0 || n == 0 || digits >= 18 { break }
      digits += 1
    } while true
    let pieces = NSDecimalNumber(decimal: rounded).stringValue.split(separator: ".")
    var whole = String(pieces[0])
    if grouped {
      var index = whole.count - 3
      while index > 0 {
        whole.insert(",", at: whole.index(whole.startIndex, offsetBy: index))
        index -= 3
      }
    }
    let fraction = pieces.count > 1 ? String(pieces[1]) : ""
    return digits == 0
      ? whole : whole + "." + fraction.padding(toLength: digits, withPad: "0", startingAt: 0)
  }
}

struct Wallet: Codable {
  var cards: [String]
  var base: String
  var target: String?
  var amount: Decimal = 1000
  var converted = false
  var places = 2
  var period = 30
  var language = AppLanguage.resolve(nil)
  var records: [String] = []

  init(pair: [String]) {
    cards = pair
    base = pair[0]
    target = pair[1]
  }
  mutating func activate(_ code: String, table: Table) {
    guard code != base, cards.contains(code) else { return }
    amount = table.convert(amount, from: base, to: code)
    target = base
    base = code
    converted = true
  }
  mutating func remove(_ code: String, table: Table) {
    guard cards.count > 1, let i = cards.firstIndex(of: code) else { return }
    if code == base { activate(cards[i + 1 < cards.count ? i + 1 : i - 1], table: table) }
    cards.remove(at: i)
    if target == code { target = cards.first { $0 != base } }
  }
  mutating func set(_ code: String, replacing old: String?) {
    guard !cards.contains(code) else { return }
    if let old, let i = cards.firstIndex(of: old) {
      cards[i] = code
      if base == old { base = code }
      if target == old { target = code }
    } else {
      cards.append(code)
      if target == nil { target = code }
    }
  }
  func display(_ code: String, table: Table) -> String {
    let digits = code == base && !converted ? max(0, -amount.exponent) : places
    return Money.format(table.convert(amount, from: base, to: code), digits)
  }
  mutating func record(_ table: Table) {
    guard cards.count > 1 else { return }
    let text = ([base] + cards.filter { $0 != base }).map {
      display($0, table: table) + " " + $0
    }.joined(separator: "  ·  ")
    if records.first != text { records = [text] + Array(records.prefix(39)) }
  }
}

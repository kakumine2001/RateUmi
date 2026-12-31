import Foundation

struct Currency: Decodable, Identifiable {
  let code, flag, symbol, zh: String
  let locations: [String]
  var id: String { code }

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

struct Quote: Identifiable {
  let id: String
  let date: Date
  let rate: Decimal
  var value: Double { NSDecimalNumber(decimal: rate).doubleValue }
}

enum RateReference: Codable, Equatable {
  case daily(String)
  case delayed(Date, closed: Bool)
}

protocol Pricing {
  var prices: [String: Decimal] { get }
  var reference: RateReference { get }
}

extension Pricing {
  func convert(_ amount: Decimal, from: String, to: String) -> Decimal {
    if from == to { return amount }
    return amount * prices[to]! / prices[from]!
  }
}

struct Table: Pricing {
  struct Response: Decodable {
    let base: String
    let rates: [String: [String: Decimal]]
  }
  struct Day {
    let key: String
    let date: Date
    let prices: [String: Decimal]
  }
  let days: [Day]
  var latest: Day { days[days.count - 1] }
  var prices: [String: Decimal] { latest.prices }
  var reference: RateReference { .daily(latest.key) }

  static func iso() -> DateFormatter {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(secondsFromGMT: 0)
    f.dateFormat = "yyyy-MM-dd"
    return f
  }

  init(_ data: Data, codes: [String]) throws {
    let response = try JSONDecoder().decode(Response.self, from: data)
    guard response.base == "EUR" else { throw CocoaError(.fileReadCorruptFile) }
    let iso = Self.iso()
    days = response.rates.keys.sorted().compactMap { key in
      guard let date = iso.date(from: key), iso.string(from: date) == key,
        var prices = response.rates[key]
      else { return nil }
      prices["EUR"] = 1
      guard codes.allSatisfy({ (prices[$0] ?? 0) > 0 }) else { return nil }
      return Day(key: key, date: date, prices: prices)
    }
    guard days.count >= 20 else { throw CocoaError(.fileReadCorruptFile) }
  }

  func series(from: String, to: String, period: Int) -> [Quote] {
    let start = latest.date.addingTimeInterval(-86400 * Double(period))
    return days.filter { $0.date >= start }.map {
      Quote(id: $0.key, date: $0.date, rate: $0.prices[to]! / $0.prices[from]!)
    }
  }
}

enum Money {
  static func clean(_ text: String) -> String {
    var s = text.precomposedStringWithCompatibilityMapping.filter { "0123456789.,".contains($0) }
    if let comma = s.lastIndex(of: ","), let dot = s.lastIndex(of: ".") {
      s.removeAll { $0 == (comma < dot ? "," : ".") }
    } else if s.range(of: #"^[0-9]{1,3}(,[0-9]{3})+$"#, options: .regularExpression) != nil {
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
      if rounded != 0 || n == 0 || digits >= 10 { break }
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
  var motion = true
  var language =
    ["zh", "ja", "en"].first { Locale.preferredLanguages.first?.hasPrefix($0) == true } ?? "en"
  var records: [String] = []

  // References cover the newest prefix only. Older wallets contain just the original text.
  private(set) var recordRates: [RateReference]?

  mutating func clearRecords() {
    records.removeAll()
    recordRates = nil
  }

  init(pair: [String]) {
    cards = pair
    base = pair[0]
    target = pair[1]
  }
  mutating func activate(_ code: String, table: any Pricing) {
    guard code != base, cards.contains(code) else { return }
    amount = table.convert(amount, from: base, to: code)
    target = base
    base = code
    converted = true
  }
  mutating func remove(_ code: String, table: any Pricing) {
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
  func display(_ code: String, table: any Pricing) -> String {
    let digits = code == base && !converted ? max(0, -amount.exponent) : places
    return Money.format(table.convert(amount, from: base, to: code), digits)
  }
  mutating func record(_ table: any Pricing) {
    guard cards.count > 1 else { return }
    let text = ([base] + cards.filter { $0 != base }).map {
      display($0, table: table) + " " + $0
    }.joined(separator: "  ·  ")
    guard records.first != text || recordRates?.first != table.reference else { return }
    recordRates = [table.reference] + Array((recordRates ?? []).prefix(39))
    records = [text] + Array(records.prefix(39))
  }
}

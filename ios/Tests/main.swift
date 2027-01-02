import Foundation

let root = URL(fileURLWithPath: "ios/RateUmi")
let list = try JSONDecoder().decode(
  [Currency].self, from: Data(contentsOf: root.appendingPathComponent("Currencies.json")))
let codes = list.map(\.code)
precondition(codes.count == 161 && Set(codes).count == codes.count)
let zh = Locale(identifier: "zh-Hans")
let ja = Locale(identifier: "ja")
for item in list {
  precondition(item.code.count == 3 && !item.flag.isEmpty && !item.symbol.isEmpty)
  for locale in [zh, ja, Locale(identifier: "en")] {
    precondition(!item.name(in: locale).isEmpty && item.name(in: locale) != item.code)
    precondition(item.matches(item.code.lowercased(), in: locale))
  }
}
func currency(_ code: String) -> Currency { list.first { $0.code == code }! }
precondition(currency("TWD").matches(" 台币 ", in: zh))
precondition(currency("VND").matches("ベトナム", in: ja))
for locale in [zh, ja, Locale(identifier: "en")] {
  precondition(list.filter { $0.matches("Vietnamese dong", in: locale) }.map(\.code) == ["VND"])
}
precondition(currency("AED").matches("dirham", in: zh))
precondition(currency("EUR").matches("德国", in: zh))
precondition(currency("USD").matches("美金", in: zh))
precondition(!currency("JPY").matches("xyz", in: zh))
func options(_ query: String, selected: Set<String> = [], replacing: String? = nil) -> CurrencyOptions {
  CurrencyOptions(list.reversed(), selected: selected, replacing: replacing, query: query, locale: zh)
}
let picker = options(" ")
let popular = picker.popular.map(\.code)
let alphabetical = picker.groups.flatMap { $0.currencies.map(\.code) }
precondition(picker.matches == nil && popular.prefix(2) == ["USD", "JPY"])
precondition(alphabetical == alphabetical.sorted() && (popular + alphabetical).sorted() == codes.sorted())
precondition(picker.groups.allSatisfy { group in
  group.currencies.allSatisfy { $0.code.hasPrefix(group.id) }
})
let choosing = options("", selected: ["USD", "AED", "JPY"], replacing: "JPY")
precondition(choosing.popular.first?.code == "JPY" && !choosing.popular.contains { $0.code == "USD" })
precondition(!choosing.groups.flatMap(\.currencies).contains { $0.code == "AED" })
precondition(options("", selected: Set(popular)).popular.isEmpty)
precondition(options(" jpy ").matches?.first?.code == "JPY")
precondition(options("usd", selected: ["USD"]).matches?.isEmpty == true)
precondition(options("usd", selected: ["USD"], replacing: "USD").matches?.first?.code == "USD")
precondition(options("zzzz").matches?.isEmpty == true)
precondition(Currency.pair(list, zone: "Asia/Taipei") == ["USD", "TWD"])
precondition(Currency.pair(list, zone: "Asia/Dubai") == ["USD", "AED"])
precondition(Currency.pair(list, zone: "Asia/Ho_Chi_Minh") == ["USD", "VND"])
precondition(Currency.pair(list, zone: "unknown", region: "SN") == ["USD", "XOF"])
precondition(Currency.pair(list, zone: "Asia/Shanghai") == ["USD", "CNY"])
precondition(Currency.pair(list, zone: "Asia/Tokyo") == ["USD", "JPY"])
let history = try Table(Data(contentsOf: root.appendingPathComponent("Rates.json")), codes: codes)
precondition((try? Table(Data(#"{"base":"USD","rates":{}}"#.utf8), codes: codes)) == nil)
for source in codes {
  for dest in codes {
    let table = history.selecting([source, dest])
    for period in [7, 30, 90] {
      let points = table.series(from: source, to: dest, period: period)
      precondition(points.count > 1 && points.last!.id == table.latest.key)
      precondition(
        points.first!.date >= table.latest.date.addingTimeInterval(Double(-86400 * period)))
      let amount = table.convert(1000, from: source, to: dest)
      precondition(points.last!.rate == table.convert(1, from: source, to: dest))
      var expected = 1000 * table.latest.prices[dest]! / table.latest.prices[source]!
      var rounded = Decimal()
      NSDecimalRound(&rounded, &expected, 6, .plain)
      let formatted = Money.format(amount, 6)
      precondition(formatted.split(separator: ".").last?.count == 6)
      precondition(Decimal(string: formatted.replacingOccurrences(of: ",", with: "")) == rounded)
      print(source, dest, period, points.count, formatted)
    }
  }
}
for (raw, expected) in [
  ("1,234.56", "1234.56"), ("1.234,56", "1234.56"), ("１２０．３", "120.3"), ("", ""), (".", "0."),
  ("12345678901234.123456789", "123456789012.12345678"),
] {
  precondition(Money.clean(raw) == expected)
}
precondition(Money.format(Decimal(string: "0.000051")!, 2) == "0.0001")
let table = history.selecting(["USD", "JPY", "EUR"])
var wallet = Wallet(pair: ["USD", "JPY"])
for _ in 0..<50 {
  wallet.activate("JPY", table: table)
  wallet.activate("USD", table: table)
}
precondition(wallet.display("USD", table: table) == "1,000.00")
wallet.remove("USD", table: table)
wallet.remove("JPY", table: table)
precondition(wallet.cards == ["JPY"] && wallet.target == nil)
wallet.set("USD", replacing: nil)
wallet.set("EUR", replacing: "USD")
precondition(wallet.target == "EUR")
for i in 0..<50 {
  wallet.amount = Decimal(i)
  wallet.record(table)
  wallet.record(table)
}
let restored = try JSONDecoder().decode(Wallet.self, from: JSONEncoder().encode(wallet))
precondition(restored.records.count == 40 && restored.cards == wallet.cards)
// A weekend can have USD and VND, but no KWD. All visible cards need the same date.
let fixtureCodes = ["EUR", "USD", "KWD", "VND"]
let iso = Table.iso()
let now = iso.date(from: "2026-07-31")!
var fixture = [[String: Any]]()
for day in 1...31 {
  // Avoid the platform-dependent JSON rendering of binary floating-point literals.
  for (code, price) in ["USD": "1.1", "KWD": "0.33", "VND": "27500", "BTC": "0.01"] {
    if day == 31 && code == "KWD" { continue }
    fixture.append(["date": String(format: "2026-07-%02d", day),
                    "base": "EUR", "quote": code, "rate": NSDecimalNumber(string: price)])
  }
}
let sample = try JSONSerialization.data(withJSONObject: fixture)
let old = try JSONSerialization.data(withJSONObject: [
  "base": "EUR", "rates": Dictionary(uniqueKeysWithValues: (1...20).map {
    (String(format: "2026-07-%02d", $0), ["EUR": 1, "USD": 1.2, "KWD": 0.38, "VND": 28000])
  })
])
let previous = try Table(old, codes: fixtureCodes)
let updated = try previous.updating(sample, codes: Set(fixtureCodes), now: now)
precondition(updated.latest.prices["USD"] == Decimal(string: "1.1"))
let cached = try previous.restoring(updated.encoded(), codes: fixtureCodes, now: now)
let legacyRates = Data(#"{"base":"EUR","rates":{"2026-07-21":{"USD":1.23,"JPY":120}}}"#.utf8)
let migrated = try previous.restoring(legacyRates, codes: fixtureCodes, now: now)
precondition(migrated.selecting(["USD", "EUR"]).latest.key == "2026-07-21")
precondition(migrated.selecting(["USD", "KWD"]).latest.key == "2026-07-20")
precondition((try? cached.restoring(old, codes: fixtureCodes, now: now)) == nil)
precondition(cached.latest.key == "2026-07-30" && cached.latest.prices["BTC"] == nil)
precondition(cached.selecting(["USD", "VND"]).latest.key == "2026-07-31")
precondition(cached.selecting(["USD", "KWD", "VND"]).latest.key == "2026-07-30")
precondition(cached.latest.prices == updated.latest.prices)
precondition(cached.convert(10, from: "USD", to: "VND") == 250000)
precondition(cached.series(from: "KWD", to: "VND", period: 7).last?.id == cached.latest.key)
precondition((try? previous.updating(sample, codes: Set(fixtureCodes),
                                   now: now.addingTimeInterval(10 * 86400))) == nil)
precondition((try? cached.updating(sample, codes: Set(fixtureCodes),
                                 now: now.addingTimeInterval(-86400))) == nil)
for row in [
  ["date": "2026-07-31", "base": "USD", "quote": "KWD", "rate": 0.33],
  ["date": "2026-07-31", "base": "EUR", "quote": "KWD", "rate": 0.0],
  fixture.first { $0["quote"] as? String == "USD" }!,
] {
  let bad = try JSONSerialization.data(withJSONObject: fixture + [row])
  precondition((try? previous.updating(bad, codes: Set(fixtureCodes), now: now)) == nil)
}
// If one feed disappears, new rates still work, and the old card retains its dated quote.
let later = iso.date(from: "2026-12-31")!
let partial = try JSONSerialization.data(withJSONObject: fixture.compactMap { row -> [String: Any]? in
  guard row["quote"] as? String != "KWD", let date = row["date"] as? String else { return nil }
  var copy = row
  copy["date"] = date.replacingOccurrences(of: "-07-", with: "-12-")
  return copy
})
let missing = try cached.updating(partial, codes: Set(fixtureCodes), now: later)
precondition(missing.selecting(["KWD", "VND"]).latest.key == "2026-07-30")
precondition(missing.selecting(["USD", "VND"]).latest.key == "2026-12-31")
let nextLaunch = try Table(missing.encoded(), codes: fixtureCodes)
precondition(nextLaunch.latest.key == missing.latest.key)
let tiny = history.convert(Decimal(string: "0.00000001")!, from: "IRR", to: "KWD")
precondition(Decimal(string: Money.format(tiny, 2))! > 0)
var expanded = Wallet(pair: ["VND", "TWD"])
expanded.set("MOP", replacing: nil)
expanded.activate("TWD", table: history)
expanded.record(history)
let decoded = try JSONDecoder().decode(Wallet.self, from: JSONEncoder().encode(expanded))
precondition(decoded.cards == expanded.cards && decoded.records == expanded.records)
if CommandLine.arguments.count > 1 {
  let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
  let rows = try JSONSerialization.jsonObject(with: data) as! [[String: Any]]
  let reported = Set(rows.compactMap { $0["quote"] as? String }).union(["EUR"])
  precondition(Set(codes).isSubset(of: reported))
  let live = try history.updating(data, codes: Set(codes), now: Date())
  precondition(live.latest.prices.count == codes.count && live.days.count >= 90)
}

// Keep every language selectable offline, with the same UI and VoiceOver strings.
let folders = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
  .filter { $0.pathExtension == "lproj" }
let supported = folders.map { $0.deletingPathExtension().lastPathComponent }
func strings(in folder: URL) throws -> [String: String] {
  let data = try Data(contentsOf: folder.appendingPathComponent("Localizable.strings"))
  return try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: String]
}
let english = try strings(in: root.appendingPathComponent("en.lproj"))
precondition(supported.count == 42 && english["motion"] == nil)
for folder in folders {
  let translations = try strings(in: folder)
  precondition(translations.keys == english.keys, folder.lastPathComponent)
  precondition(translations.values.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
}
let french = AppLanguage("fr", in: Locale(identifier: "ja"))
precondition(french.matches(" FRANCAIS ") && french.matches("フランス") && french.matches("French"))
precondition(!french.matches("Japanese"))
precondition(AppLanguage.resolve(nil, supported: supported, preferred: ["de"]) == "de")
precondition(AppLanguage.resolve("ja", supported: supported, preferred: ["de"]) == "ja")
precondition(AppLanguage.resolve("xx", supported: supported, preferred: ["xx"]) == "en")
precondition(AppLanguage.resolve(nil, supported: supported, preferred: ["zh-Hant"]) == "zh-Hant")
var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(wallet)) as! [String: Any]
legacy["language"] = "zh"
legacy["motion"] = false
var upgraded = try JSONDecoder().decode(Wallet.self, from: JSONSerialization.data(withJSONObject: legacy))
upgraded.language = AppLanguage.resolve(upgraded.language, supported: supported)
precondition(upgraded.language == "zh-Hans" && upgraded.records == wallet.records)
upgraded.language = "ar"
let saved = try JSONEncoder().encode(upgraded)
let reopened = try JSONDecoder().decode(Wallet.self, from: saved)
precondition(reopened.language == "ar" && reopened.cards == wallet.cards)
precondition(Money.clean("١٬٢٣٤٫٥٦") == "1234.56")
precondition(Money.clean("۱۲۳٫۴") == "123.4")
precondition(Money.clean("১২৩.৪") == "123.4")
precondition(Money.clean("১,২৩,৪৫৬") == "123456")
precondition(Money.clean("१२,३४,५६७") == "1234567")
precondition(Money.clean("١٢٣،٤٥") == "123.45")
precondition(Money.clean("1,23") == "1.23")
let pasted = Money.clean("٠،٠٠١")
let typed = "٠،٠٠١".reduce("") { Money.clean($0 + String($1)) }
precondition(pasted == "0.001" && typed == pasted && Money.clean("0,001") == pasted)
var fractional = Wallet(pair: ["USD", "EUR"])
fractional.amount = Decimal(string: pasted)!
fractional.record(table)
let persisted = try JSONDecoder().decode(Wallet.self, from: JSONEncoder().encode(fractional))
precondition(persisted.records.first?.hasPrefix("0.001 USD") == true)

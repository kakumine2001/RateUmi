import Foundation

let root = URL(fileURLWithPath: "ios/RateUmi")
let list = try JSONDecoder().decode(
  [Currency].self, from: Data(contentsOf: root.appendingPathComponent("Currencies.json")))
let codes = list.map(\.code)
precondition(Set(codes).count == 24)
precondition(Currency.pair(list, zone: "Asia/Shanghai") == ["USD", "CNY"])
precondition(Currency.pair(list, zone: "Asia/Tokyo") == ["USD", "JPY"])
let table = try Table(Data(contentsOf: root.appendingPathComponent("Rates.json")), codes: codes)
precondition((try? Table(Data(#"{"base":"USD","rates":{}}"#.utf8), codes: codes)) == nil)
for source in codes {
  for dest in codes {
    for period in [7, 30, 90] {
      let points = table.series(from: source, to: dest, period: period)
      precondition(points.count > 1 && points.last!.id == table.latest.key)
      precondition(
        points.first!.date >= table.latest.date.addingTimeInterval(Double(-86400 * period)))
      let amount = points.last!.rate * 1000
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
if CommandLine.arguments.count > 1 {
  let live = try Table(
    Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])), codes: codes)
  precondition(live.days.count >= 20)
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

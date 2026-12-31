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

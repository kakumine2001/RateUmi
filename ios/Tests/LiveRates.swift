import Foundation

@main
struct LiveRates {
  @MainActor static func main() async throws {
    let root = URL(fileURLWithPath: "ios/RateUmi")
    let codes = try JSONDecoder().decode(
      [Currency].self, from: Data(contentsOf: root.appending(path: "Currencies.json"))).map(\.code)
    let history = try Table(Data(contentsOf: root.appending(path: "Rates.json")), codes: codes)
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let book = RateBook(
      history: history, codes: codes, directory: URL(fileURLWithPath: CommandLine.arguments[1]),
      defaults: defaults)
    await book.refresh()
    print("Conversion:", book.current.reference, book.current.prices.count, "currencies")
    print("History:", book.history.latest.key, book.historyStatus, book.history.days.count, "days")
    guard book.synced == [.conversion, .history], case .delayed = book.current.reference,
      book.current.prices.count == 24
    else { throw URLError(.badServerResponse) }
  }
}

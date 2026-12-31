import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

@main
struct RateTests {
  @MainActor
  static func main() async throws {
    let root = URL(fileURLWithPath: "ios/RateUmi")
    let codes = try JSONDecoder().decode(
      [Currency].self, from: Data(contentsOf: root.appendingPathComponent("Currencies.json"))
    ).map(\.code)
    let daily = try Data(contentsOf: root.appendingPathComponent("Rates.json"))
    let table = try Table(daily, codes: codes)
    let symbols = codes.filter { $0 != "USD" }
    let instant = table.latest.date.addingTimeInterval(10 * 86400)
    let iso = ISO8601DateFormatter()
    let effective = instant.addingTimeInterval(-960)
    let stamp = iso.string(from: effective)
    let times = Dictionary(uniqueKeysWithValues: symbols.map { ($0, stamp) })
    let flags = Dictionary(uniqueKeysWithValues: symbols.map { ($0, false) })
    var prices = Dictionary(uniqueKeysWithValues: symbols.map { ($0, 1.25) })
    prices["JPY"] = 150.123456
    prices["CNY"] = 7.5
    let response: [String: Any] = [
      "result": "success", "base": "USD", "market_session": "open", "source": "live",
      "sources": Dictionary(uniqueKeysWithValues: symbols.map { ($0, "live") }),
      "timestamp": iso.string(from: instant), "data_updated_at": stamp, "effective_at": times,
      "rates": prices, "stale": flags, "delayed_minutes": 15, "unavailable": [String](),
      "derived_symbols": [String](),
    ]
    func data(_ changes: [String: Any] = [:]) throws -> Data {
      try JSONSerialization.data(withJSONObject: response.merging(changes) { _, new in new })
    }
    let valid = try data()
    let batch = try DelayedRates(valid, codes: codes, now: instant)
    precondition(batch.reference == .delayed(effective, closed: false))
    precondition(batch.prices.count == 24 && batch.prices["USD"] == 1)
    precondition(batch.convert(75, from: "CNY", to: "JPY") == Decimal(string: "1501.23456")!)
    let stale = flags.merging(["JPY": true]) { _, new in new }
    let older = iso.string(from: effective.addingTimeInterval(-60))
    let invalid: [[String: Any]] = [
      ["base": "EUR"], ["source": "ecb_daily"],
      ["sources": ["JPY": "live"]], ["stale": flags.filter { $0.key != "CNY" }],
      ["rates": prices.merging(["JPY": -1]) { _, new in new }],
      ["rates": prices.merging(["JPY": 2_000_000]) { _, new in new }],
      ["timestamp": iso.string(from: instant.addingTimeInterval(-120))],
      ["unavailable": ["JPY"]], ["rates": prices.filter { $0.key != "JPY" }],
      ["rates": prices.merging(["JPY": 0]) { _, new in new }], ["stale": stale],
      ["effective_at": times.merging(["JPY": older]) { _, new in new }],
      ["market_session": "unknown"],
      ["timestamp": iso.string(from: instant.addingTimeInterval(600))],
      ["delayed_minutes": 0],
    ]
    for (index, changes) in invalid.enumerated() {
      let bad = try data(changes)
      precondition(
        (try? DelayedRates(bad, codes: codes, now: instant)) == nil,
        "Accepted invalid batch \(index)")
    }
    // A valid standalone response must not roll back or rewrite an accepted snapshot.
    for changes: [String: Any] in [
      ["data_updated_at": older, "effective_at": times.mapValues { _ in older }],
      ["rates": prices.merging(["JPY": 151]) { _, new in new }],
      ["timestamp": iso.string(from: instant.addingTimeInterval(-1))],
    ] {
      let conflicting = try data(changes)
      _ = try DelayedRates(conflicting, codes: codes, now: instant)
      precondition(
        (try? DelayedRates(conflicting, codes: codes, now: instant, previous: batch)) == nil)
    }
    for session in ["weekend", "interbank_closed"] {
      let closed = try data(["market_session": session])
      let quote = try DelayedRates(closed, codes: codes, now: instant.addingTimeInterval(86400))
      precondition(quote.reference == .delayed(effective, closed: true))
      precondition(
        (try? DelayedRates(closed, codes: codes, now: effective.addingTimeInterval(4 * 86400)))
          == nil)
    }

    // Restore the original wallet shape without inventing a source for old records.
    var old = Wallet(pair: ["CNY", "JPY"])
    old.records = ["legacy"]
    var wallet = try JSONDecoder().decode(Wallet.self, from: JSONEncoder().encode(old))
    wallet.amount = 75
    wallet.record(batch)
    wallet.record(batch)
    precondition(wallet.records == ["75 CNY  ·  1,501.23 JPY", "legacy"])
    wallet.record(table)
    wallet = try JSONDecoder().decode(Wallet.self, from: JSONEncoder().encode(wallet))
    precondition(wallet.recordRates == [table.reference, batch.reference])
    for i in 1...42 {
      wallet.amount = Decimal(i)
      wallet.record(i.isMultiple(of: 2) ? batch as any Pricing : table as any Pricing)
    }
    precondition(wallet.records.count == 40 && wallet.recordRates?.count == 40)
    precondition(
      wallet.recordRates?.first == batch.reference && wallet.recordRates?.last == table.reference)
    wallet.clearRecords()
    precondition(wallet.records.isEmpty && wallet.recordRates?.isEmpty != false)

    let retry = Feed.retryDate("Wed, 21 Oct 2015 07:28:00 GMT", now: instant)
    precondition(retry == iso.date(from: "2015-10-21T07:28:00Z"))
    precondition(Feed.retryDate("invalid", now: instant) == nil)

    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(id)
    let defaults = UserDefaults(suiteName: id)!
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try daily.write(to: dir.appendingPathComponent("Rates.json"))
    defaults.set(instant, forKey: Feed.history.checkedKey)
    var now = instant
    var requests = 0
    var status = 200
    func makeBook() -> RateBook {
      RateBook(history: table, codes: codes, directory: dir, defaults: defaults, now: { now }) {
        request in
        requests += 1
        let url = request.url!
        precondition(
          url.absoluteString == "https://api.exchangerate.dev/v1/latest/USD?symbols="
            + symbols.joined(separator: ","))
        if status == 0 { throw URLError(.notConnectedToInternet) }
        let headers = status == 429 ? ["Retry-After": "300"] : nil
        return (
          valid,
          HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)!
        )
      }
    }
    var book = makeBook()
    precondition(book.historyStatus == "cached")
    await book.refresh(.conversion)
    precondition(book.current.reference == batch.reference && requests == 1)
    await book.refresh(.conversion, force: true)
    now.addTimeInterval(90)
    await book.refresh(.conversion)
    precondition(requests == 1)
    status = 429
    await book.refresh(.conversion, force: true)
    precondition(requests == 2 && book.failed.contains(.conversion))
    precondition(book.nextCheckInterval == 300)
    book = makeBook()
    now.addTimeInterval(299)
    await book.refresh(.conversion, force: true)
    precondition(requests == 2 && book.current.reference == batch.reference)
    now.addTimeInterval(1)
    status = 0
    await book.refresh(.conversion, force: true)
    precondition(requests == 3 && book.current.reference == batch.reference)
    precondition(book.nextCheckInterval == 60)
    now = effective.addingTimeInterval(3600)
    book.expire()
    precondition(book.current.reference == table.reference)
    precondition(makeBook().current.reference == table.reference)
    // Without a server deadline, wait an hour, even after relaunch and a forced refresh.
    var limitedRequests = 0
    func limitedBook() -> RateBook {
      RateBook(history: table, codes: codes, directory: dir, defaults: defaults, now: { now }) {
        request in
        limitedRequests += 1
        return (
          Data(),
          HTTPURLResponse(url: request.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!
        )
      }
    }
    defaults.set(now, forKey: Feed.history.checkedKey)
    let limited = limitedBook()
    await limited.refresh(.conversion)
    precondition(limited.retry[.conversion] == now.addingTimeInterval(3600))
    precondition(limited.nextCheckInterval == 900)
    now.addTimeInterval(3599)
    await limitedBook().refresh(.conversion, force: true)
    precondition(limitedRequests == 1)
    now.addTimeInterval(1)
    await limitedBook().refresh(.conversion, force: true)
    precondition(limitedRequests == 2)

    // Reenter the loader after the cooldown but before the first request completes.
    // Make persistence fail by pointing the cache directory at a regular file.
    defaults.removePersistentDomain(forName: id)
    now = instant
    var loads = 0
    weak var pending: RateBook?
    let blocked = RateBook(
      history: table, codes: codes, directory: dir.appendingPathComponent("Rates.json"),
      defaults: defaults, now: { now }
    ) { request in
      loads += 1
      precondition(loads == 1)
      now.addTimeInterval(61)
      await pending?.refresh(.conversion, force: true)
      return (
        valid,
        HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      )
    }
    pending = blocked
    await blocked.refresh(.conversion)
    precondition(loads == 1 && blocked.busy.isEmpty && blocked.failed.contains(.conversion))
    precondition(blocked.current.reference == table.reference && blocked.delayed == nil)
    precondition(defaults.object(forKey: Feed.conversion.checkedKey) == nil)
    print("Checked delayed rates, record compatibility, throttling and offline fallback.")
  }
}

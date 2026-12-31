import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Observation

struct DelayedRates: Pricing {
  private struct Response: Decodable {
    let result, base, source, market_session: String
    let sources: [String: String]
    let timestamp, data_updated_at: Date
    let effective_at: [String: Date]
    let rates: [String: Decimal]
    let stale: [String: Bool]
    let unavailable: [String]
    let delayed_minutes: Int
  }

  let prices: [String: Decimal]
  let effective: Date
  private let served: Date
  let closed: Bool
  var reference: RateReference { .delayed(effective, closed: closed) }
  var expiry: Date { effective.addingTimeInterval(closed ? 4 * 86400 : 3600) }

  static func url(_ codes: [String]) -> URL {
    var url = URLComponents(string: "https://api.exchangerate.dev/v1/latest/USD")!
    let symbols = codes.filter { $0 != "USD" }.joined(separator: ",")
    url.queryItems = [URLQueryItem(name: "symbols", value: symbols)]
    return url.url!
  }

  init(_ data: Data, codes: [String], now: Date, previous: DelayedRates? = nil) throws {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let value = try decoder.singleValueContainer().decode(String.self)
      let iso = ISO8601DateFormatter()
      if let date = iso.date(from: value) { return date }
      iso.formatOptions.insert(.withFractionalSeconds)
      guard let date = iso.date(from: value) else { throw URLError(.cannotParseResponse) }
      return date
    }
    let response = try decoder.decode(Response.self, from: data)
    effective = response.data_updated_at
    served = response.timestamp
    switch response.market_session {
    case "open": closed = false
    case "weekend", "interbank_closed": closed = true
    default: throw URLError(.badServerResponse)
    }
    let symbols = Set(codes).subtracting(["USD"])
    guard response.result == "success", response.base == "USD", response.source == "live",
      response.delayed_minutes == 15, response.unavailable.isEmpty,
      Set(response.rates.keys) == symbols, served.timeIntervalSince(effective) >= 900,
      served <= now.addingTimeInterval(60)
    else { throw URLError(.badServerResponse) }

    // Cross rates must use a single observation. Never patch a missing leg from another feed.
    for code in symbols {
      guard let price = response.rates[code], (Decimal(1) / 1_000_000...1_000_000).contains(price),
        response.sources[code] == "live", response.stale[code] == false,
        response.effective_at[code] == effective
      else { throw URLError(.badServerResponse) }
    }
    var batch = response.rates
    batch["USD"] = 1
    prices = batch
    guard now < expiry else { throw URLError(.badServerResponse) }
    if let previous {
      guard served >= previous.served, effective > previous.effective
        || (effective == previous.effective && prices == previous.prices)
      else { throw URLError(.badServerResponse) }
    }
  }
}

enum Feed: String, CaseIterable {
  case conversion, history

  var interval: TimeInterval { self == .conversion ? 900 : 3600 }
  var file: String { self == .conversion ? "DelayedUSD.json" : "Rates.json" }
  var checkedKey: String { self == .conversion ? "delayedChecked" : "checked" }
  var retryKey: String { rawValue + "RetryAfter" }

  static func retryDate(_ header: String?, now: Date) -> Date? {
    guard let value = header?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
    if let seconds = UInt64(value) { return now.addingTimeInterval(Double(seconds)) }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "EEE',' dd MMM yyyy HH:mm:ss 'GMT'"
    return formatter.date(from: value)
  }
}

@MainActor @Observable
final class RateBook {
  typealias Load = (URLRequest) async throws -> (Data, URLResponse)
  private let load: Load
  private let directory: URL
  private let defaults: UserDefaults
  private let codes: [String]
  private let now: () -> Date
  private(set) var history: Table
  private(set) var delayed: DelayedRates?
  private(set) var failed: Set<Feed> = []
  private(set) var synced: Set<Feed> = []
  private(set) var busy: Set<Feed> = []
  private(set) var bundled = true
  private(set) var retry: [Feed: Date] = [:]

  var current: any Pricing {
    if let delayed, delayed.effective >= history.latest.date, delayed.effective <= now(),
      now() < delayed.expiry
    { return delayed }
    return history
  }

  var historyStatus: String { bundled ? "bundled" : synced.contains(.history) ? "synced" : "cached" }

  init(
    history: Table, codes: [String], directory: URL, defaults: UserDefaults = .standard,
    now: @escaping () -> Date = Date.init,
    load: @escaping Load = { try await URLSession.shared.data(for: $0) }
  ) {
    self.history = history
    self.directory = directory
    self.codes = codes
    self.defaults = defaults
    self.now = now
    self.load = load
    for feed in Feed.allCases {
      retry[feed] = defaults.object(forKey: feed.retryKey) as? Date
    }
    if let cached = try? Table(Data(contentsOf: directory.appending(path: Feed.history.file)), codes: codes),
      cached.latest.key >= history.latest.key, cached.latest.date <= now()
    {
      self.history = cached
      bundled = false
    }
    if let data = try? Data(contentsOf: directory.appending(path: Feed.conversion.file)) {
      delayed = try? DelayedRates(data, codes: codes, now: now())
    }
  }

  func expire() {
    if let delayed, now() >= delayed.expiry || now() < delayed.effective {
      self.delayed = nil
      synced.remove(.conversion)
    }
  }

  // Revisit blocked foreground/reconnect attempts as soon as their cooldown permits.
  var nextCheckInterval: TimeInterval {
    let start = now()
    return Feed.allCases.reduce(Feed.conversion.interval) { wait, feed in
      let permitted = retry[feed] ?? .distantPast
      let due = max(permitted, nextAutomaticUpdate(feed, at: start))
      return min(wait, max(1, due.timeIntervalSince(start)))
    }
  }

  private func nextAutomaticUpdate(_ feed: Feed, at start: Date) -> Date {
    let hasCache = feed == .conversion ? delayed != nil : !bundled
    guard !failed.contains(feed), hasCache,
      let checked = defaults.object(forKey: feed.checkedKey) as? Date, checked <= start
    else { return start }
    let next = checked.addingTimeInterval(feed.interval)
    if feed == .conversion, let delayed { return min(next, delayed.expiry) }
    return next
  }

  func refresh(force: Bool = false) async {
    async let quotes: Void = refresh(.conversion, force: force)
    async let chart: Void = refresh(.history, force: force)
    _ = await (quotes, chart)
  }

  func refresh(_ feed: Feed, force: Bool = false) async {
    expire()
    let start = now()
    guard !Task.isCancelled, !busy.contains(feed), start >= retry[feed] ?? .distantPast else { return }
    guard force || start >= nextAutomaticUpdate(feed, at: start) else { return }

    busy.insert(feed)
    defer { busy.remove(feed) }
    // Persist the minimum gap before suspension, even for cancellation or a relaunch.
    deferRequests(feed, until: start.addingTimeInterval(60))
    let url: URL
    switch feed {
    case .conversion:
      url = DelayedRates.url(codes)
    case .history:
      let day = Table.iso().string(from: start.addingTimeInterval(-100 * 86400))
      url = URL(string: "https://api.frankfurter.dev/v1/\(day)..")!
    }
    do {
      let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
      let (data, response) = try await load(request)
      let received = now()
      guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
      guard http.statusCode == 200 else {
        if let date = Feed.retryDate(http.value(forHTTPHeaderField: "Retry-After"), now: received) {
          deferRequests(feed, until: date)
        } else if http.statusCode == 429 {
          deferRequests(feed, until: received.addingTimeInterval(3600))
        }
        throw URLError(.badServerResponse)
      }
      switch feed {
      case .conversion:
        let batch = try DelayedRates(data, codes: codes, now: received, previous: delayed)
        guard batch.effective >= history.latest.date else { throw URLError(.badServerResponse) }
        try cache(data, for: feed)
        delayed = batch
      case .history:
        let next = try Table(data, codes: codes)
        guard next.latest.key >= history.latest.key, next.latest.date <= received else {
          throw URLError(.badServerResponse)
        }
        try cache(data, for: feed)
        history = next
        bundled = false
      }
      synced.insert(feed)
      failed.remove(feed)
      defaults.set(received, forKey: feed.checkedKey)
    } catch {
      failed.insert(feed)
      synced.remove(feed)
    }
  }

  private func cache(_ data: Data, for feed: Feed) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try data.write(to: directory.appending(path: feed.file), options: .atomic)
  }

  private func deferRequests(_ feed: Feed, until date: Date) {
    guard date > retry[feed] ?? .distantPast else { return }
    retry[feed] = date
    defaults.set(date, forKey: feed.retryKey)
  }
}

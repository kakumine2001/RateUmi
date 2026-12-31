import SwiftUI

struct RateCaption: View {
  let store: Store
  let reference: RateReference
  var status: String? = nil

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      switch reference {
      case .daily(let day):
        Text("Frankfurter · " + store.t("rates"))
        Text([day, status].compactMap { $0 }.joined(separator: " · "))
      case .delayed(let effective, let closed):
        Link(destination: URL(string: "https://exchangerate.dev")!) {
          Text(verbatim: "Rates by Exchangerate.dev").underline()
        }
        .buttonStyle(.plain).foregroundStyle(Color.rateUmi)
        Text([store.t("delay"), closed ? store.t("closed") : nil, status]
          .compactMap { $0 }.joined(separator: " · "))
        Text(store.t("asOf") + " " + effective.formatted(
          Date.FormatStyle(date: .abbreviated, time: .standard, locale: store.locale)
            .timeZone(.specificName(.short))))
      }
    }
    .font(.caption).foregroundStyle(.secondary)
    .fixedSize(horizontal: false, vertical: true)
  }
}

struct ConversionInfo: View {
  let store: Store

  var body: some View {
    let rates = store.rates
    let reference = rates.current.reference
    HStack {
      VStack(alignment: .leading, spacing: 3) {
        RateCaption(store: store, reference: reference, status: status(reference))
        if rates.failed.contains(.conversion) {
          Text(store.t("failed")).font(.caption).foregroundStyle(Color.rateUmi)
        }
      }
      Spacer(minLength: 4)
      RefreshButton(store: store, feed: .conversion)
    }
  }

  private func status(_ reference: RateReference) -> String? {
    switch reference {
    case .daily: return store.t("fallback") + " · " + store.t(store.rates.historyStatus)
    case .delayed: return store.rates.synced.contains(.conversion) ? nil : store.t("cached")
    }
  }
}

struct RefreshButton: View {
  let store: Store
  let feed: Feed

  var body: some View {
    let rates = store.rates
    let busy = rates.busy.contains(feed)
    let retry = rates.retry[feed] ?? .distantPast
    let label = store.t(feed == .conversion ? "refreshConversion" : "refresh")
    TimelineView(.periodic(from: .now, by: 5)) { time in
      Button {
        Task { await rates.refresh(feed, force: true) }
      } label: {
        if busy {
          ProgressView().frame(minWidth: 44, minHeight: 44)
        } else if feed == .conversion {
          Image(systemName: "arrow.clockwise").frame(width: 44, height: 44)
        } else {
          Label(label, systemImage: "arrow.clockwise")
        }
      }
      .accessibilityLabel(label)
      .buttonStyle(.borderless)
      .disabled(busy || time.date < retry)
    }
  }
}

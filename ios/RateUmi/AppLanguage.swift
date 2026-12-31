import Foundation

struct AppLanguage: Identifiable {
  let id: String
  let nativeName: String
  let displayName: String
  private let englishName: String

  init(_ code: String, in locale: Locale) {
    id = code
    nativeName = Locale(identifier: code).localizedString(forIdentifier: code) ?? code
    displayName = locale.localizedString(forIdentifier: code) ?? nativeName
    englishName = Locale(identifier: "en").localizedString(forIdentifier: code) ?? code
  }

  func matches(_ query: String) -> Bool {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return term.isEmpty || [nativeName, displayName, englishName, id].contains {
      $0.localizedStandardContains(term)
        || $0.range(of: term, options: [.caseInsensitive, .diacriticInsensitive],
                    locale: Locale(identifier: "en")) != nil
    }
  }

  static let supported = Bundle.main.localizations.filter { $0 != "Base" }

  static func resolve(_ saved: String?, supported: [String] = supported,
                      preferred: [String] = Bundle.main.preferredLocalizations) -> String {
    let code = saved == "zh" ? "zh-Hans" : saved
    if let code, supported.contains(code) { return code }
    return preferred.first(where: supported.contains) ?? "en"
  }
}

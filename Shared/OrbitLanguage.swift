import Foundation

enum OrbitLanguage: String, Codable, CaseIterable, Sendable {
    case english = "en"
    case chinese = "zh-Hans"

    var name: String { text("English", "简体中文") }
    var locale: Locale { Locale(identifier: rawValue) }

    func text(_ english: String, _ chinese: String) -> String {
        self == .english ? english : chinese
    }
}

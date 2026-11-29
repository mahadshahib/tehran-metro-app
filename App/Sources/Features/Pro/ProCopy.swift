import Foundation
import MetroDomain

/// All Pro UI copy follows the app's selected language, including Persian RTL.
enum ProCopy {
    static func text(_ en: String, _ fa: String, _ language: AppLanguage) -> String { language == .farsi ? fa : en }
}

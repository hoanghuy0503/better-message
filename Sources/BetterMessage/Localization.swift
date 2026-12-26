import Foundation

/// The text in the user's language. The key is the English text itself, so a missing translation
/// falls back to English. Translations are in `App/<language>.lproj`.
func localized(_ english: String) -> String {
    Bundle.main.localizedString(forKey: english, value: english, table: nil)
}

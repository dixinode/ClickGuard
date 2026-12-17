import XCTest
@testable import ClickGuardCore

final class LocalizationTests: XCTestCase {
    func testDefaultLanguageIsEnglish() {
        XCTAssertEqual(AppLanguage.default, .en)
        XCTAssertEqual(AppLanguage.from(stored: nil), .en)
        XCTAssertEqual(AppLanguage.from(stored: "xx"), .en)
        XCTAssertEqual(AppLanguage.from(stored: 42), .en)
        XCTAssertEqual(AppLanguage.from(stored: "LT"), .lt)
        XCTAssertEqual(AppLanguage.from(stored: "ru"), .ru)
    }

    func testEveryKeyIsTranslatedInEveryLanguage() {
        for language in AppLanguage.allCases {
            let table = L10n.table(language)
            for key in LKey.allCases {
                let value = table[key]
                XCTAssertNotNil(value, "\(language.rawValue): missing \(key.rawValue)")
                XCTAssertFalse(value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true,
                               "\(language.rawValue): empty \(key.rawValue)")
            }
            XCTAssertEqual(table.count, LKey.allCases.count, "\(language.rawValue): extra keys")
        }
    }

    func testFormatSpecifiersMatchEnglish() {
        for key in LKey.allCases {
            let reference = formatSpecifiers(in: L10n.string(key, .en))
            for language in AppLanguage.allCases {
                XCTAssertEqual(formatSpecifiers(in: L10n.string(key, language)), reference,
                               "\(language.rawValue): format specifiers differ in \(key.rawValue)")
            }
        }
    }

    func testFormatsRender() {
        for language in AppLanguage.allCases {
            let s = String(format: L10n.string(.menuRadiusFmt, language), 4)
            XCTAssertTrue(s.contains("4"))
            let g = String(format: L10n.string(.gestureFmt, language), 3, 1.5, 0.5, 0.0, "x")
            XCTAssertTrue(g.hasSuffix("x"))
        }
    }

    func testNonEnglishTablesAreActuallyTranslated() {
        // Keys that may legitimately be identical (brand names, shortcuts, identifiers).
        let same: Set<LKey> = [.menuStatusFmt, .abButton, .exclColID]
        for language in [AppLanguage.lt, .ru] {
            for key in LKey.allCases where !same.contains(key) {
                XCTAssertNotEqual(L10n.string(key, language), L10n.string(key, .en),
                                  "\(language.rawValue): \(key.rawValue) looks untranslated")
            }
        }
    }

    func testSpecifierParser() {
        XCTAssertEqual(formatSpecifiers(in: "a %d b %.2f c %@ 100%%"), ["%d", "%.2f", "%@"])
    }
}

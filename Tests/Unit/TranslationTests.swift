import XCTest
@testable import GiGi

final class TranslationTests: XCTestCase {
    private func strings(_ file: String) throws -> [String: [String: Any]] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("GiGi/\(file).xcstrings")))
        return try XCTUnwrap((json as? [String: Any])?["strings"] as? [String: [String: Any]])
    }

    /// Every wording of a translation: one, or one per plural form.
    private func values(_ entry: [String: Any], _ language: String) -> [String] {
        guard let l = (entry["localizations"] as? [String: Any])?[language] as? [String: Any] else { return [] }
        let forms = ((l["variations"] as? [String: Any])?["plural"] as? [String: [String: Any]])?.map(\.value) ?? [l]
        return forms.compactMap { ($0["stringUnit"] as? [String: Any])?["value"] as? String }
    }

    /// The kinds of value a text takes, in order, whether or not the translation numbers them ("%2$@").
    private func arguments(_ s: String) -> [String] {
        let found = s.matches(of: /%(?:(\d+)\$)?(@|lld)/).enumerated().map { i, m in
            (m.output.1.flatMap { Int($0) } ?? i + 1, String(m.output.2))
        }
        return found.sorted { $0.0 < $1.0 }.map(\.1)
    }

    func testEverythingHasGreek() throws {
        for file in ["Localizable", "InfoPlist"] {
            for (key, entry) in try strings(file) where entry["shouldTranslate"] as? Bool != false {
                let greek = values(entry, "el")
                XCTAssertFalse(greek.isEmpty || greek.contains(""), "no Greek for “\(key)” in \(file)")
                // A mismatch shows the wrong value, or crashes.
                for text in greek + values(entry, "en") { XCTAssertEqual(arguments(text), arguments(key), key) }
            }
        }
    }

    func testCountsReadCorrectlyInEnglish() {
        XCTAssertEqual(String(localized: "\(1) stars"), "1 star")
        XCTAssertEqual(String(localized: "\(3) stars"), "3 stars")
        XCTAssertEqual(String(localized: "\(1) tasks waiting"), "1 task waiting")
        XCTAssertEqual(String(localized: "Carried \(1) days"), "Carried 1 day")
    }

    func testEnglishDatesKeepTheirOrder() {
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 31))!
        XCTAssertEqual(DateFormatter.parts("EEE MMM d").string(from: day), "Thu Dec 31")
    }
}

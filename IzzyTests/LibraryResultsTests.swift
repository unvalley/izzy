import XCTest
@testable import Izzy

final class LibraryResultsTests: XCTestCase {
    func testIdiomsAreSearchableSavedAndExcludedFromVerbFamilies() throws {
        let phrases = try Catalog.load()
        let idioms = phrases.filter(\.isIdiom)
        XCTAssertEqual(idioms.count, 1995)
        // Every lesson leads its English meaning with a one-to-three-word gloss that is not the phrase itself.
        XCTAssertTrue(phrases.allSatisfy { phrase in
            let gloss = phrase.gloss ?? ""
            return (1...3).contains(gloss.split(separator: " ").count) && gloss.lowercased() != phrase.phrase.lowercased()
        })
        XCTAssertEqual(phrases.first { $0.phrase == "look into" }?.lead(in: .easyEnglish), "investigate")
        // Home shows every phrase's IPA; the catalog stores it without slashes.
        XCTAssertTrue(phrases.allSatisfy { !($0.pronunciation ?? "").isEmpty })
        XCTAssertEqual(phrases.first { $0.phrase == "bring up" }?.pronunciation, "brɪŋ ʌp")
        XCTAssertNil(phrases.first { $0.phrase == "look into" }?.lead(in: .japanese))
        XCTAssertEqual(phrases.filter { !$0.isIdiom }.count, 1553)
        let phrase = try XCTUnwrap(idioms.first { $0.phrase == "break the ice" })
        for query in ["break", "緊張", "comfortable"] {
            let result = LibraryResults(phrases: phrases, collection: .idioms, query: query,
                                        sort: .alphabetical, reviews: [:], saved: [], difficulty: .b1)
            XCTAssertTrue(result.phrases.contains(phrase))
            XCTAssertTrue(result.phrases.allSatisfy { $0.isIdiom && $0.difficulty == .b1 })
        }
        let saved = LibraryResults(phrases: phrases, collection: .saved, query: "", sort: .alphabetical,
                                   reviews: [:], saved: [phrase.id])
        XCTAssertEqual(saved.phrases, [phrase])
        XCTAssertFalse(VerbGroup.groups(for: phrases).flatMap(\.phrases).contains(where: \.isIdiom))
        let verbs = LibraryResults(phrases: phrases, collection: .all, query: phrase.phrase,
                                   sort: .alphabetical, reviews: [:], saved: [], groupByVerb: true)
        XCTAssertTrue(verbs.isEmpty)
        let idiomsGrouped = LibraryResults(phrases: phrases, collection: .idioms, query: "",
                                           sort: .alphabetical, reviews: [:], saved: [], groupByVerb: true)
        XCTAssertTrue(idiomsGrouped.groups.isEmpty)
        XCTAssertEqual(idiomsGrouped.phrases.count, 1995)
        let decoded = try JSONDecoder().decode(Phrase.self, from: JSONEncoder().encode(phrase))
        XCTAssertEqual(decoded.kind, .idiom)
        let original = try XCTUnwrap(phrases.first)
        XCTAssertNil(original.kind)
        XCTAssertFalse(try JSONDecoder().decode(Phrase.self, from: JSONEncoder().encode(original)).isIdiom)
    }

    func testResultsPreserveSearchGroupsAndEverySortOrder() throws {
        let phrases = try Catalog.load()
        let saved = Set(phrases.enumerated().filter { $0.offset.isMultiple(of: 5) }.map { $0.element.id })
        let reviews = Dictionary(uniqueKeysWithValues: phrases.enumerated().compactMap { index, phrase in
            index.isMultiple(of: 3) ? (phrase.id, ReviewState(due: Date(timeIntervalSince1970: Double(index)), reviews: 2)) : nil
        })
        let queries = ["", " \n ", "look", " LOOK INTO ", "調べ", "round", "zzzz-no-match"]
        for collection in LibraryCollection.allCases {
            for sort in PhraseSort.allCases {
                for query in queries {
                    for groupByVerb in [false, true] {
                        let result = LibraryResults(phrases: phrases, collection: collection, query: query,
                                                    sort: sort, reviews: reviews, saved: saved, groupByVerb: groupByVerb)
                        let grouped = groupByVerb && collection != .idioms
                        let members = phrases.filter {
                            (collection != .saved || saved.contains($0.id)) && (collection != .idioms || $0.isIdiom) &&
                            (collection != .phrasalVerbs || !$0.isIdiom) && (!grouped || !$0.isIdiom)
                        }
                        // The nearest matches lead, each distance in the chosen order.
                        let search = PhraseSearch(query)
                        func nearestFirst<T>(_ found: [T], _ distance: (T) -> Int) -> [T] {
                            query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? found
                                : (0...2).flatMap { near in found.filter { distance($0) == near } }
                        }
                        let expectedPhrases = nearestFirst(sort.ordered(members.filter { $0.matches(query) }, reviews: reviews),
                                                           search.distance)
                        XCTAssertEqual(result.isEmpty, expectedPhrases.isEmpty, "\(collection) \(sort) \(query) \(groupByVerb)")
                        if grouped {
                            let expectedGroups = nearestFirst(sort.ordered(VerbGroup.groups(for: members).filter {
                                $0.phrases.contains { $0.matches(query) }
                            }, reviews: reviews)) { $0.phrases.map(search.distance).min() ?? 2 }
                            XCTAssertEqual(result.groups.map(\.verb), expectedGroups.map(\.verb))
                            XCTAssertEqual(result.groups.map { $0.phrases.map(\.id) }, expectedGroups.map { $0.phrases.map(\.id) })
                            XCTAssertTrue(result.phrases.isEmpty)
                        } else {
                            XCTAssertEqual(result.phrases.map(\.id), expectedPhrases.map(\.id))
                            XCTAssertTrue(result.groups.isEmpty)
                        }
                    }
                }
            }
        }
    }

    /// Typing "look" is a search for look after and its like; an expression whose meaning happens to say "looking" waits.
    func testASearchLeadsWithTheExpressionsThatSayWhatWasTyped() throws {
        let phrases = try Catalog.load()
        func found(_ query: String, sort: PhraseSort = .alphabetical) -> [String] {
            LibraryResults(phrases: phrases, collection: .all, query: query, sort: sort, reviews: [:], saved: []).phrases.map(\.phrase)
        }
        let look = found("look")
        XCTAssertEqual(look.first, "look after")
        let lookUpTo = try XCTUnwrap(look.firstIndex(of: "look up to")), take = try XCTUnwrap(look.firstIndex(of: "take a look"))
        let faceValue = try XCTUnwrap(look.firstIndex(of: "at face value"))
        XCTAssertLessThan(lookUpTo, take, "beginning with the word comes before holding it")
        XCTAssertLessThan(take, faceValue, "holding the word comes before a meaning that uses it")
        XCTAssertEqual(found("look", sort: .reverseAlphabetical).first, "look up to", "the chosen order still holds among them")
        XCTAssertEqual(found("lookafter").first, "look after")
        XCTAssertEqual(found("Look Into").first, "look into")
        // A search in Japanese is for a meaning, so nothing is nearer than anything else.
        XCTAssertEqual(found("調べ"), PhraseSort.alphabetical.ordered(phrases.filter { $0.matches("調べ") }, reviews: [:]).map(\.phrase))
        let groups = LibraryResults(phrases: phrases, collection: .all, query: "look", sort: .alphabetical, reviews: [:],
                                    saved: [], groupByVerb: true).groups
        XCTAssertEqual(groups.first?.verb, "look")
        XCTAssertGreaterThan(groups.count, 1)
    }

    /// A Japanese keyboard turns the space into a conversion and can type full-width letters; an iPhone curls apostrophes.
    func testAnExpressionIsFoundHoweverItsSpacesAndMarksWereTyped() throws {
        let phrases = try Catalog.load()
        func found(_ query: String) -> [String] { phrases.filter(PhraseSearch(query).matches).map(\.phrase) }
        XCTAssertEqual(found("fleshout"), ["flesh out"])
        XCTAssertEqual(found("ｆｌｅｓｈ　ｏｕｔ"), ["flesh out"])
        XCTAssertEqual(found("Upwith").filter { $0.hasSuffix("up with") }, found("up with").filter { $0.hasSuffix("up with") })
        XCTAssertTrue(found("devil’s advocate").contains("play devil's advocate"))
        XCTAssertTrue(found("doubleedged sword").contains("a double-edged sword"))
        XCTAssertFalse(found("so").contains("pass out"), "letters do not join up across the middle of a word")
        XCTAssertTrue(found("調べるup").isEmpty, "a search in Japanese is for a meaning")
        XCTAssertEqual(found("’"), phrases.filter { $0.matches("’") }.map(\.phrase))
        XCTAssertLessThan(found("’").count, 100, "a mark alone does not list everything")
    }

    func testSavedChangesAndReviewChangesAreVisibleOnNextProjection() throws {
        let phrases = try Catalog.load()
        let phrase = try XCTUnwrap(phrases.first { $0.phrase == "look into" })
        let empty = LibraryResults(phrases: phrases, collection: .saved, query: "", sort: .alphabetical, reviews: [:], saved: [])
        XCTAssertTrue(empty.isEmpty)
        let saved = LibraryResults(phrases: phrases, collection: .saved, query: "", sort: .alphabetical, reviews: [:], saved: [phrase.id])
        XCTAssertEqual(saved.phrases.map(\.id), [phrase.id])
        let reviewed = LibraryResults(phrases: phrases, collection: .all, query: "", sort: .reviewDate,
                                      reviews: [phrase.id: ReviewState(due: .distantPast, reviews: 1)], saved: [])
        XCTAssertEqual(reviewed.phrases.first?.id, phrase.id)
        let group = LibraryResults(phrases: phrases, collection: .all, query: "look into", sort: .alphabetical, reviews: [:], saved: [], groupByVerb: true)
        XCTAssertTrue(group.groups.first { $0.verb == "look" }?.phrases.contains { $0.phrase == "look for" } == true)
    }

    func testLibraryResultsPerformance() throws {
        let phrases = try Catalog.load()
        measure(metrics: [XCTClockMetric(), XCTCPUMetric(), XCTMemoryMetric()]) {
            for collection in LibraryCollection.allCases {
                for groupByVerb in [false, true] {
                    let result = LibraryResults(phrases: phrases, collection: collection, query: "look", sort: .alphabetical,
                                                reviews: [:], saved: [], groupByVerb: groupByVerb)
                    XCTAssertEqual(result.isEmpty, collection == .saved)
                }
            }
        }
    }
}

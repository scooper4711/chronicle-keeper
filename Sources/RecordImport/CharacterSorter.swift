import ChronicleKeeperKit
import RecordFiles

/// Gives each line to its character.
struct CharacterSorter {
    struct Sorted<Row> {
        /// In the order of their first line.
        fileprivate(set) var byCharacter: [(character: CharacterRecord, lines: [AskedLine<Row>])] = []
        fileprivate(set) var stopped: [LineReport] = []
    }

    private let finder: CharacterFinder

    init(_ characters: [CharacterRecord]) {
        finder = CharacterFinder(characters)
    }

    /// `parts` gives a row's Character cell and the text it is shown by. Lines left out, without a character, or of a
    /// character with too many of them go no further.
    func sort<Row>(_ lines: [AskedLine<Row>], parts: (Row) -> (Cell<String>, String)) -> Sorted<Row> {
        var sorted = Sorted<Row>()
        var places: [String: Int] = [:]
        for line in lines {
            let (cell, text) = parts(line.row)
            do throws(Stop) {
                if line.answer.isLeftOut { throw Stop(outcome: .leftOut) }
                let character = try finder.character(cell, chosen: line.characters)
                let place = places[character.id] ?? sorted.byCharacter.count
                if places.updateValue(place, forKey: character.id) == nil { sorted.byCharacter.append((character, [])) }
                sorted.byCharacter[place].lines.append(line)
            } catch {
                sorted.stopped.append(line.report(text, outcome: error.outcome))
            }
        }
        let limit = ImportLimits.perCharacter
        for (character, lines) in sorted.byCharacter where lines.count > limit {
            sorted.stopped += lines.map { line in
                var report = line.report(parts(line.row).1, outcome: .refused(.tooManyForCharacter(limit: limit)))
                report.character = character.id
                return report
            }
        }
        sorted.byCharacter.removeAll { $0.lines.count > limit }
        return sorted
    }
}

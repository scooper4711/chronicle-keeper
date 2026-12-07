import Foundation

/// A character's sheet: a link or a file, whichever was given last (R3.3, #82).
extension CharacterStore {
    /// Keeps a file as the character's sheet, in place of its link or file. False when it couldn't be kept, which
    /// shows as an error.
    @discardableResult
    public func attachCharacterSheet(_ data: Data, named name: String, characterNumber: String) -> Bool {
        guard let library = chronicleLibrary else { return false }
        let saved = attempt { try library.saveCharacterSheet(data, named: name, characterNumber: characterNumber) }
        guard let saved else { return false }
        characterSheetFiles[characterNumber] = saved
        update(characterNumber) { $0.characterSheetLink = "" }
        return true
    }

    /// Removes the character's sheet file. False when it couldn't be removed.
    @discardableResult
    public func removeCharacterSheet(characterNumber: String) -> Bool {
        guard let library = chronicleLibrary else { return false }
        guard attempt({ try library.removeCharacterSheet(characterNumber: characterNumber) }) != nil else {
            return false
        }
        characterSheetFiles[characterNumber] = nil
        return true
    }

    /// Makes a link the character's sheet, in place of its file.
    public func useCharacterSheetLink(_ link: String, characterNumber: String) {
        if characterSheetFiles[characterNumber] != nil, !removeCharacterSheet(characterNumber: characterNumber) {
            return
        }
        update(characterNumber) { $0.characterSheetLink = link }
    }

    /// Each character's sheet file in the library, by character number.
    func locatedCharacterSheets() -> [String: CharacterSheetFile] {
        guard let library = chronicleLibrary else { return [:] }
        var files: [String: CharacterSheetFile] = [:]
        for record in roster.characters {
            files[record.id] = library.characterSheet(characterNumber: record.id)
        }
        return files
    }
}

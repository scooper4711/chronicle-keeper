/// Puts back the Latin letters that text recognition swapped for another alphabet's lookalikes: it can answer
/// "Total XP" with a Cyrillic "ХР", whatever languages it is told to read. A chronicle sheet is printed in English,
/// so its labels and codes would otherwise match nothing.
enum LatinLookalikes {
    static func latinized(_ text: String) -> String {
        String(text.map { latinLetters[$0] ?? $0 })
    }

    private static let latinLetters: [Character: Character] = cyrillic.merging(greek) { letter, _ in letter }

    private static let cyrillic: [Character: Character] = [
        "\u{0410}": "A", "\u{0412}": "B", "\u{0415}": "E", "\u{041A}": "K", "\u{041C}": "M", "\u{041D}": "H",
        "\u{041E}": "O", "\u{0420}": "P", "\u{0421}": "C", "\u{0422}": "T", "\u{0423}": "Y", "\u{0425}": "X",
        "\u{0405}": "S", "\u{0406}": "I", "\u{0408}": "J",
        "\u{0430}": "a", "\u{0435}": "e", "\u{043E}": "o", "\u{0440}": "p", "\u{0441}": "c", "\u{0443}": "y",
        "\u{0445}": "x", "\u{0455}": "s", "\u{0456}": "i", "\u{0458}": "j"
    ]

    private static let greek: [Character: Character] = [
        "\u{0391}": "A", "\u{0392}": "B", "\u{0395}": "E", "\u{0396}": "Z", "\u{0397}": "H", "\u{0399}": "I",
        "\u{039A}": "K", "\u{039C}": "M", "\u{039D}": "N", "\u{039F}": "O", "\u{03A1}": "P", "\u{03A4}": "T",
        "\u{03A5}": "Y", "\u{03A7}": "X", "\u{03BF}": "o"
    ]
}

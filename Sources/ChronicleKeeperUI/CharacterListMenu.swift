import ChronicleKeeperKit
import SwiftUI

/// The sidebar's sort and filter choices, kept across launches on this device (R3.10).
struct CharacterListChoices: DynamicProperty {
    /// The user defaults each choice is kept under; `reset` forgets every one of them.
    private enum Key {
        static let sort = "characters.sort"
        static let hiddenGames = "characters.hiddenGames"
        static let lowest = "characters.levels.lowest"
        static let highest = "characters.levels.highest"
        static let all = [sort, hiddenGames, lowest, highest]
    }

    /// Forgets the choices, so each UI test starts from the whole list (`-resetCharacterList`).
    static func reset(_ defaults: UserDefaults = .standard) {
        for key in Key.all { defaults.removeObject(forKey: key) }
    }

    @AppStorage(Key.sort) var sort = CharacterSort.number
    /// The hidden games' short names, comma-separated.
    @AppStorage(Key.hiddenGames) private var hiddenGames = ""
    /// Each end 0 when open ("Any").
    @AppStorage(Key.lowest) var lowest = 0
    @AppStorage(Key.highest) var highest = 0

    func filter(searchText: String) -> CharacterFilter {
        CharacterFilter(searchText: searchText, hiddenGames: hidden, levels: levels)
    }

    var hidden: Set<String> {
        Set(hiddenGames.split(separator: ",").map(String.init))
    }

    var levels: LevelRange? { ends.range }

    private var ends: LevelEnds { LevelEnds(lowest: lowest, highest: highest) }

    func setShown(_ isShown: Bool, game: Campaign) {
        var games = hidden
        if isShown { games.remove(game.shortName) } else { games.insert(game.shortName) }
        hiddenGames = games.sorted().joined(separator: ",")
    }

    func setLowest(_ level: Int) {
        var ends = ends
        ends.setLowest(level)
        (lowest, highest) = (ends.lowest, ends.highest)
    }

    func setHighest(_ level: Int) {
        var ends = ends
        ends.setHighest(level)
        (lowest, highest) = (ends.lowest, ends.highest)
    }

    func clear() {
        (hiddenGames, lowest, highest) = ("", 0, 0)
    }
}

/// The sidebar toolbar's menu: how to sort the characters, which games to show and the levels to keep. Its icon is
/// filled while a game is hidden or the levels are limited.
struct CharacterListMenu: View {
    let games: [Campaign]
    let choices: CharacterListChoices

    var body: some View {
        Menu {
            Picker("Sort By", selection: choices.$sort) {
                ForEach(CharacterSort.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.inline)
            if games.count > 1 {
                Section("Games") {
                    ForEach(games, id: \.self) { game in
                        Toggle(game.displayName, isOn: Binding(
                            get: { !choices.hidden.contains(game.shortName) },
                            set: { choices.setShown($0, game: game) }))
                    }
                }
            }
            Section("Levels") { levelPickers }
            if choices.filter(searchText: "").isNarrowing {
                Button("Show All Characters") { choices.clear() }
            }
        } label: {
            let isNarrowing = choices.filter(searchText: "").isNarrowing
            Label("Sort and Filter", systemImage: isNarrowing
                  ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityValue(choices.filter(searchText: "").isNarrowing ? "Filtered" : "")
        .help("Sort the characters, or show only some games or levels")
    }

    @ViewBuilder private var levelPickers: some View {
        Picker("From Level", selection: Binding(get: { choices.lowest }, set: choices.setLowest)) {
            levelOptions
        }
        .pickerStyle(.menu)
        Picker("To Level", selection: Binding(get: { choices.highest }, set: choices.setHighest)) {
            levelOptions
        }
        .pickerStyle(.menu)
    }

    @ViewBuilder private var levelOptions: some View {
        Text("Any").tag(0)
        ForEach(LevelEnds.levels, id: \.self) { Text("\($0)").tag($0) }
    }
}

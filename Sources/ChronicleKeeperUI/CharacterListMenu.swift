import ChronicleKeeperKit
import SwiftUI

/// The sidebar's sort and filter choices, kept across launches on this device (R3.10).
struct CharacterListChoices: DynamicProperty {
    @AppStorage("characters.sort") var sort = CharacterSort.number
    /// The hidden games' short names, comma-separated.
    @AppStorage("characters.hiddenGames") private var hiddenGames = ""
    /// Each end 0 when open ("Any").
    @AppStorage("characters.levels.lowest") var lowest = 0
    @AppStorage("characters.levels.highest") var highest = 0

    func filter(searchText: String) -> CharacterFilter {
        CharacterFilter(searchText: searchText, hiddenGames: hidden, levels: levels)
    }

    var hidden: Set<String> {
        Set(hiddenGames.split(separator: ",").map(String.init))
    }

    /// Nil when both ends are open; an open end is level 1 or 20.
    var levels: LevelRange? {
        guard lowest > 0 || highest > 0 else { return nil }
        let all = CharacterListMenu.levels
        return LevelRange(lowest: lowest > 0 ? lowest : all.lowerBound, highest: highest > 0 ? highest : all.upperBound)
    }

    func setShown(_ isShown: Bool, game: Campaign) {
        var games = hidden
        if isShown { games.remove(game.shortName) } else { games.insert(game.shortName) }
        hiddenGames = games.sorted().joined(separator: ",")
    }

    /// A lowest end above the highest pulls the highest up with it.
    func setLowest(_ level: Int) {
        lowest = level
        if level > 0 && highest > 0 && highest < level { highest = level }
    }

    /// A highest end below the lowest pulls the lowest down with it.
    func setHighest(_ level: Int) {
        highest = level
        if level > 0 && lowest > level { lowest = level }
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
    static let levels = 1...20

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
        ForEach(Self.levels, id: \.self) { Text("\($0)").tag($0) }
    }
}

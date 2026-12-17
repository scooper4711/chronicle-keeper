import ChronicleKeeperKit
import SwiftUI

/// The sidebar's sort and filter choices, kept across launches on this device (R3.10).
struct CharacterListChoices: DynamicProperty {
    @AppStorage("characters.sort") var sort = CharacterSort.number
    /// The hidden games' short names, comma-separated.
    @AppStorage("characters.hiddenGames") private var hiddenGames = ""
    /// 0 when the levels aren't limited.
    @AppStorage("characters.levels.lowest") private var lowest = 0
    @AppStorage("characters.levels.highest") private var highest = 0

    func filter(searchText: String) -> CharacterFilter {
        CharacterFilter(searchText: searchText, hiddenGames: hidden, levels: levels)
    }

    var hidden: Set<String> {
        Set(hiddenGames.split(separator: ",").map(String.init))
    }

    var levels: LevelRange? {
        lowest > 0 && highest > 0 ? LevelRange(lowest: lowest, highest: highest) : nil
    }

    func setShown(_ isShown: Bool, game: Campaign) {
        var games = hidden
        if isShown { games.remove(game.shortName) } else { games.insert(game.shortName) }
        hiddenGames = games.sorted().joined(separator: ",")
    }

    func setLevels(lowest: Int, highest: Int) {
        let range = LevelRange(lowest: lowest, highest: highest)
        (self.lowest, self.highest) = (range.lowest, range.highest)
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
        .help("Sort the characters, or show only some games or levels")
    }

    @ViewBuilder private var levelPickers: some View {
        let range = choices.levels
        Picker("From Level", selection: Binding(
            get: { range?.lowest ?? 0 },
            set: { choices.setLevels(lowest: $0, highest: range?.highest ?? Self.levels.upperBound) })) {
            Text("Any").tag(0)
            ForEach(Self.levels, id: \.self) { Text("\($0)").tag($0) }
        }
        .pickerStyle(.menu)
        Picker("To Level", selection: Binding(
            get: { range?.highest ?? 0 },
            set: { choices.setLevels(lowest: range?.lowest ?? Self.levels.lowerBound, highest: $0) })) {
            Text("Any").tag(0)
            ForEach(Self.levels, id: \.self) { Text("\($0)").tag($0) }
        }
        .pickerStyle(.menu)
    }
}

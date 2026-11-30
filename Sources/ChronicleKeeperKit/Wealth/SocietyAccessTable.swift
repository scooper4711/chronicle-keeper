import Foundation

// Generated on 2026-11-29 from Archives of Nethys (each item's Access line and PFS note) and Paizo's Character Options
// page (paizo.com/pathfindersociety/characteroptions, last updated 4 November 2026), matched to the pf2e item data by
// name and book. Only items of standard availability: a Limited one needs a boon however common it is. Access tied to a
// lodge, a faction or a region (the boarding pike, the emergency disguise) isn't everyone's, so it isn't here.

extension SocietyAccess {
    /// The items, by book: their name, and their IDs in the item data (none for one the data doesn't price, which
    /// is still found by name when typed by hand).
    static let table: [(name: String, ids: [String])] = [
        // Lost Omens: Pathfinder Society Guide. Access: "Member of the Pathfinder Society."
        ("Aeon Stone (Agate Ellipsoid)", ["pf2e/47FmnpSOE96SJ8H4"]),
        ("Aeon Stone (Azure Briolette)", ["pf2e/f9vNVQ2v45mDI8Xr"]),
        ("Aeon Stone (Dusty Rose Prism)", ["pf2e/TKr8IL5F3cxsfHPH"]),
        ("Aeon Stone (Pale Orange Rhomboid)", ["pf2e/U1GAAGhbzX9Lynq0"]),
        ("Aeon Stone (Pearlescent Pyramid)", ["pf2e/5SKGqxahAGsJgzRF"]),
        ("Aeon Stone (Pearly White Spindle)", ["pf2e/4A8SFipG78SMWQEU"]),
        ("Clockwork Dial", ["pf2e/937vrPcl9rpzdtJw"]),
        ("Cold Iron Blanch", []),
        ("Cold Iron Blanch (Greater)", ["pf2e/WXnGIl4d62detRlf"]),
        ("Cold Iron Blanch (Lesser)", ["pf2e/cImNgwDCqwa6Dil1"]),
        ("Cold Iron Blanch (Moderate)", ["pf2e/jnCP2zYJamUeZsJC"]),
        ("Comealong", ["pf2e/4QufuSeCbjDD2hMa"]),
        ("Depth Gauge", ["pf2e/7HHKalX0yYJSHROS"]),
        ("Elemental Wayfinder (Air)", ["pf2e/SMBPvsZH7yAsGSQa"]),
        ("Elemental Wayfinder (Earth)", ["pf2e/PMmJ47MLUXAWmXFg"]),
        ("Elemental Wayfinder (Fire)", ["pf2e/JhDhFq2JGBGR2lwb"]),
        ("Elemental Wayfinder (Water)", ["pf2e/QZliTmapMRrEJ6q8"]),
        ("Everyneed Pack", ["pf2e/P8xfjaEsrcKxl7k0"]),
        ("False Manacles", ["pf2e/DAqI0GwKuRwBagz5"]),
        ("Familiar Satchel", ["pf2e/xE2CGurZp4eHc1Oc"]),
        ("Fashionable Wayfinder", ["pf2e/XLGJ1bLhMtP1jc2w"]),
        ("Glass Cutter", ["pf2e/wewWxypLaXcHjJ5P"]),
        ("Grappling Arrow", []),
        ("Grappling Bolt", []),
        ("Homeward Wayfinder", ["pf2e/sRpA9sGZe1P0EERB"]),
        ("Hummingbird Wayfinder", ["pf2e/o5jn0wvPaSh65p3J"]),
        ("Quill of Passage", ["pf2e/idAyVZxTkPSNLbnt"]),
        ("Replacement Filter (Level 1)", ["pf2e/khU38JBZBOAxWzhY"]),
        ("Replacement Filter (Level 10)", ["pf2e/vuvRsWXrzHbs0tF5"]),
        ("Replacement Filter (Level 5)", ["pf2e/CtAg4DpSssKBIw8R"]),
        ("Rubbing Set", ["pf2e/QFAHoE7FJ9TPCGWL"]),
        ("Shield Sconce", ["pf2e/XV2EHt1RWHqzPeUT"]),
        ("Spectacles of Understanding", ["pf2e/x4l3JjePzROLDSK6"]),
        ("Spectacles of Understanding (Greater)", ["pf2e/ZKFmyG9fIoQWIrql"]),
        ("Stiletto Pen", ["pf2e/Hh3F4DEP6aVulwQN"]),
        ("Thieves' Tools (Concealable Picks)", ["pf2e/TxMFNfkoccirCitP"]),
        ("Thieves' Tools (Concealable)", ["pf2e/Ejmv9IHGp9Ad9dgu"]),
        ("Water Purifier", ["pf2e/kDrlBnkDMVxPrahI"]),
        ("Wax Key Blank", ["pf2e/w5pzAwbKGLOOomrK"]),
        // Lost Omens Character Guide. Access: "A character who is a member of the Pathfinder Society has access to this
        // option."
        ("Arcane Scroll Case of Simplicity", ["pf2e/vxBcsWCjWd6DZ0Jz"]),
        ("Bi-Resonant Wayfinder", ["pf2e/LDVqBvMNNcRBucW1"]),
        ("Divine Scroll Case of Simplicity", ["pf2e/9zdm3EyEQXgMox8b"]),
        ("Fortifying Pebble", ["pf2e/aQ4Q8Rq6ntWaHcIv"]),
        ("Occult Scroll Case of Simplicity", ["pf2e/EGYcFO9eYfajGKEf"]),
        ("Pathfinder Chronicle", ["pf2e/bbSc1VU1LiQqReKd"]),
        ("Pathfinder's Coin", ["pf2e/sZxPKnLtspXPRDNb"]),
        ("Pathfinder's Pouch", ["pf2e/0c7zLY9c88K2n0GC"]),
        ("Primal Scroll Case of Simplicity", ["pf2e/mqOjTuUHv4cRdt2N"]),
        ("Scroll Case of Simplicity", []),
        ("Shining Wayfinder", ["pf2e/z6eQdPTgSxTLR1Qr"]),
        ("Vanishing Wayfinder", ["pf2e/SCkQb4QdFWkATiby"]),
        // Lost Omens World Guide. Character Options: "All characters have access to the archaic wayfinder (page 17)."
        ("Archaic Wayfinder", ["pf2e/hyMbJb2MRF5beIaU"]),
        // Treasure Vault. Character Options and its PFS note: "All characters have access to this item" (the everyneed
        // pack).
        ("Everyneed Pack", ["pf2e/P8xfjaEsrcKxl7k0"]),
        ("Everyneed Pack (Greater)", ["pf2e/31tSOy1iHCjNNd4N"]),
        // Lost Omens: Rival Academies. Character Options: "All Pathfinders have access to … the prankster's perpetual
        // pieplate (page 105)."
        ("Prankster's Perpetual Pieplate", ["pf2e/dzwHxy09Xql3kIPd"]),
        // Player Core. Character Options: "All characters have access to the scholarly journal, scholarly journal
        // compendium, survey map, and survey map atlas."
        ("Scholarly Journal", ["pf2e/hywANJCzT7hMgWna"]),
        ("Scholarly Journal Compendium", ["pf2e/5rkGXSbaqBbY4MiR"]),
        ("Survey Map", ["pf2e/UhcRWtnjU2WLSClx"]),
        ("Survey Map (Atlas)", ["pf2e/1M4SSDuTv2SwBltC"]),
        // GM Core. Character Options: all Pathfinders have access to the staff of the unblinking eye; the wayfinder as
        // above.
        ("Staff of the Unblinking Eye", ["pf2e/uhsVSBF4f3D5oym0"]),
        ("Staff of the Unblinking Eye (Greater)", ["pf2e/jUL4ZdztH8VODBuv"]),
        ("Staff of the Unblinking Eye (Major)", ["pf2e/APjEozp9ibSFV7zM"]),
        // Core Rulebook, and GM Core's reprint. Character Options: "All characters have access to the wayfinder (page
        // 617)"; GM Core's Access: "member of the Pathfinder Society."
        ("Wayfinder", ["pf2e/gbwr57aT9ou8yKWT"]),
        ("Wayfinder", ["pf2e/gbwr57aT9ou8yKWT"])
    ]
}

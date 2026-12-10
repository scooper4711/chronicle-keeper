import Foundation

/// The servers a cover may be loaded from: Paizo's own, its store's image folder on BigCommerce, and Paizo's image
/// buckets at Amazon. Warhorn keeps no covers: it lists the address of each scenario's cover as whoever entered it
/// typed it, so an address elsewhere is left out rather than sending the player's internet address to a server the
/// privacy policy doesn't name.
public enum CoverHost {
    /// Whether the app may load a cover from this address.
    public static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host()?.lowercased() else { return false }
        if host == "paizo.com" || host.hasSuffix(".paizo.com") || paizoBuckets.contains(host) { return true }
        guard let folder = paizoFolders[host] else { return false }
        return isInFolder(folder, path: url.path(percentEncoded: true))
    }

    /// Paizo's image buckets at Amazon, by name in the host, written both ways Amazon accepts.
    static let paizoBuckets: Set<String> = [
        "paizo-images.s3-us-west-2.amazonaws.com",
        "paizo-images.s3.us-west-2.amazonaws.com",
        "paizo.s3.us-west-2.amazonaws.com",
        "paizo.s3-us-west-2.amazonaws.com"
    ]

    /// Hosts that serve many owners' pictures, each under its own first folder, and Paizo's folder on each: its
    /// store's (store.paizo.com) on BigCommerce, and its image bucket named in the path at Amazon.
    static let paizoFolders = [
        "cdn11.bigcommerce.com": "s-e0sdfpgiwh",
        "s3-us-west-2.amazonaws.com": "paizo-images"
    ]

    /// Whether the path is inside the folder, with no "." or ".." segment, plain or percent-encoded, that could
    /// lead out of it. The whole path is decoded before it is split, on "/" and on "\", so an encoded slash
    /// ("..%2f") can't hide a ".." inside one segment. A path that doesn't decode is refused.
    static func isInFolder(_ folder: String, path: String) -> Bool {
        guard path.hasPrefix("/\(folder)/"), let decoded = path.removingPercentEncoding else { return false }
        return !decoded.split(whereSeparator: { $0 == "/" || $0 == "\\" }).contains { $0 == "." || $0 == ".." }
    }
}

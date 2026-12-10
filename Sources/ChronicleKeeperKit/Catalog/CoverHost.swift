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
        guard let folder = sharedHostFolders[host] else { return false }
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
    static let sharedHostFolders = [
        "cdn11.bigcommerce.com": "s-e0sdfpgiwh",
        "s3-us-west-2.amazonaws.com": "paizo-images"
    ]

    /// Whether the path is inside the folder, with no "." or ".." segment, plain or percent-encoded, that could
    /// lead out of it.
    static func isInFolder(_ folder: String, path: String) -> Bool {
        guard path.hasPrefix("/\(folder)/") else { return false }
        return !path.split(separator: "/").contains { segment in
            let decoded = segment.removingPercentEncoding ?? String(segment)
            return decoded == "." || decoded == ".."
        }
    }
}

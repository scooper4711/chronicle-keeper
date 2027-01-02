import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Where copied text goes. The system pasteboard conforms; tests use one in memory, because the system's exists only
/// in a desktop session, which CI runners don't have.
@MainActor
public protocol TextPasteboard: AnyObject {
    /// Replaces what the pasteboard holds with the text.
    func copy(_ text: String)
}

#if os(macOS)
extension NSPasteboard: TextPasteboard {
    public func copy(_ text: String) {
        clearContents()
        setString(text, forType: .string)
    }
}
#else
extension UIPasteboard: TextPasteboard {
    public func copy(_ text: String) {
        string = text
    }
}
#endif

extension SystemPasteboard {
    /// The pasteboard the app copies text to.
    @MainActor public static var text: any TextPasteboard {
        #if os(macOS)
        NSPasteboard.general
        #else
        UIPasteboard.general
        #endif
    }
}

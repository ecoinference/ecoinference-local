import Foundation

/// Builds the `sms:` URL the `send_sms` tool opens (HardwareTools.swift).
enum SmsURL {

    /// `sms:<number>&body=<text>` with both parts strictly percent-encoded.
    /// `.urlQueryAllowed` (used before 2026-12-03) leaves `&`, `+`, `=`, `?`,
    /// `/` and `;` unencoded, so a message like "Fish & chips at 6" was cut
    /// off at the `&` and a `+` turned into a space. Only RFC 3986 unreserved
    /// characters pass through unencoded now. Visual separators in the number
    /// (spaces, dashes, dots, parentheses) are dropped; a leading `+` and `*`
    /// stay literal (Messages expects `sms:+1555…`), `#` is encoded. Pure Foundation, so the standalone
    /// AIiOSTests bundle compiles it directly.
    static func string(to: String, message: String) -> String? {
        let unreserved = CharacterSet(charactersIn:
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let number = to.filter { !" \t-.()\u{00A0}".contains($0) }
        guard !number.isEmpty,
              let num  = number.addingPercentEncoding(withAllowedCharacters: unreserved.union(CharacterSet(charactersIn: "+*"))),
              let body = message.addingPercentEncoding(withAllowedCharacters: unreserved)
        else { return nil }
        return "sms:\(num)&body=\(body)"
    }
}

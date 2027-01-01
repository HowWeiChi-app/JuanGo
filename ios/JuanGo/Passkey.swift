import SwiftUI
import AuthenticationServices

/// The system passkey sheet: turns Supabase's WebAuthn options into an AuthenticationServices request and the
/// answer back into the JSON the server verifies. The domain must list this app in
/// https://howweichi.me/.well-known/apple-app-site-association (docs/通行密鑰/設定.md).
@MainActor
enum PasskeyPrompt {
    static func create(_ options: [String: Any], using controller: AuthorizationController) async throws -> [String: Any] {
        guard let domain = (options["rp"] as? [String: Any])?["id"] as? String,
              let challenge = data(options["challenge"]),
              let user = options["user"] as? [String: Any], let userID = data(user["id"]), let name = user["name"] as? String
        else { throw unreadable }
        let request = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: domain)
            .createCredentialRegistrationRequest(challenge: challenge, name: name, userID: userID)
        request.excludedCredentials = (options["excludeCredentials"] as? [[String: Any]] ?? [])
            .compactMap { data($0["id"]).map { ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0) } }
        guard case .passkeyRegistration(let r) = try await controller.performRequest(request),
              let attestation = r.rawAttestationObject else { throw unreadable }
        return credential(r.credentialID, ["clientDataJSON": base64url(r.rawClientDataJSON),
                                           "attestationObject": base64url(attestation)])
    }

    static func signIn(_ options: [String: Any], using controller: AuthorizationController) async throws -> [String: Any] {
        guard let domain = options["rpId"] as? String, let challenge = data(options["challenge"]) else { throw unreadable }
        let request = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: domain)
            .createCredentialAssertionRequest(challenge: challenge)
        guard case .passkeyAssertion(let a) = try await controller.performRequest(request) else { throw unreadable }
        return credential(a.credentialID, ["clientDataJSON": base64url(a.rawClientDataJSON),
                                           "authenticatorData": base64url(a.rawAuthenticatorData),
                                           "signature": base64url(a.signature),
                                           "userHandle": base64url(a.userID)])
    }

    /// What to show when it failed; nil when the person closed the sheet.
    static func message(_ error: Error) -> String? {
        if let e = error as? ASAuthorizationError {
            if e.code == .canceled { return nil }
            DevLog.add("cloud", "passkey: \(e.localizedDescription)")
            if e.code == .matchedExcludedCredential { return "這台裝置的通行密鑰已經加過了" }
            return "無法使用通行密鑰。請確認已開啟 iCloud 鑰匙圈或其他密碼管理工具。"
        }
        return error.localizedDescription
    }

    /// The server's timestamp as a local date.
    static func day(_ stamp: String) -> String {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let d = f.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp) else { return String(stamp.prefix(10)) }
        return d.formatted(date: .abbreviated, time: .omitted)
    }

    private static var unreadable: Cloud.Failure { Cloud.Failure(message: "看不懂通行密鑰資料") }

    private static func credential(_ id: Data, _ response: [String: String]) -> [String: Any] {
        ["id": base64url(id), "rawId": base64url(id), "type": "public-key",
         "response": response, "clientExtensionResults": [String: Any]()]
    }

    private static func base64url(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private static func data(_ value: Any?) -> Data? {
        guard var s = value as? String else { return nil }
        s = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        return Data(base64Encoded: s)
    }
}

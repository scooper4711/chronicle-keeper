import struct OrganizedPlay.PaizoRetries
import TablesideAccounts
import TablesideShared
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

extension OrganizedPlayClient {
    /// A client over a fence of its own around these credentials, for a test that isn't about refusals.
    init(
        http: HTTPClient, credentials: any CredentialStore, tally: RequestTally? = nil, retry: PaizoRetries = .none,
        slowAnswer: Duration = .seconds(5)
    ) {
        let refusals = SignInRefusals(storage: InMemorySettingsStorage(), key: "refusedSignIn")
        self.init(http: http, password: KeptPassword(store: credentials, refusals: refusals), tally: tally,
                  retry: retry, slowAnswer: slowAnswer)
    }
}

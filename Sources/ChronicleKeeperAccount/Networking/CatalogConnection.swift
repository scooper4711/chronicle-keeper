import Foundation
import OrganizedPlay

/// The app's own connection, as the kit's catalogs ask for one: the same session and the same name sent with each
/// request.
struct CatalogConnection: OrganizedPlay.HTTPClient {
    let http: any ChronicleKeeperAccount.HTTPClient

    func send(_ request: URLRequest) async throws -> OrganizedPlay.HTTPResponse {
        let response = try await http.send(request)
        return OrganizedPlay.HTTPResponse(
            data: response.data, statusCode: response.statusCode, finalURL: response.finalURL)
    }
}

import Foundation
import Combine
import SwiftUI

struct SupportResident: Codable, Identifiable {
    let id: Int
    let first_name: String?
    let last_name: String?
    let phone: String?
    let address: String?
    let neighborhood_id: Int?
    let neighborhood_name: String?

    var displayName: String {
        let parts = [
            first_name ?? "",
            last_name ?? ""
        ]
        .filter { !$0.isEmpty }

        return parts.isEmpty
        ? "Resident #\(id)"
        : parts.joined(separator: " ")
    }
}

private struct SupportResidentSearchPayload: Encodable {
    let device_token: String
    let search: String
}

private struct SupportResidentSearchResponse: Decodable {
    let success: Bool?
    let residents: [SupportResident]?
    let error: String?
}

private struct SupportResidentSwitchPayload: Encodable {
    let device_token: String
    let resident_id: Int
    let environment: String
}

private struct SupportResidentSwitchResponse: Decodable {
    let success: Bool?
    let resident: SupportResident?
    let message: String?
    let error: String?
}

private struct SupportResidentClearPayload: Encodable {
    let device_token: String
}

private struct SupportResidentClearResponse: Decodable {
    let success: Bool?
    let message: String?
    let error: String?
}

enum SupportResidentAPIError: LocalizedError {
    case noDeviceToken
    case invalidURL
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .noDeviceToken:
            return "This device does not have an APNs token yet."

        case .invalidURL:
            return "The support URL is invalid."

        case .invalidResponse:
            return "The support server returned an invalid response."

        case .server(let message):
            return message
        }
    }
}

final class SupportResidentAPI {

    static let shared = SupportResidentAPI()

    private let baseURL =
    "https://crm-function-app-5d4de511071d.herokuapp.com" +
    "/server/resident_function/api/vendors"

    private init() {}

    var storedDeviceToken: String? {
        let defaults = UserDefaults.standard

        let token =
        defaults.string(
            forKey: "clubhouseAPNsDeviceToken"
        )
        ?? defaults.string(
            forKey: "vendorAPNsDeviceToken"
        )

        guard let token,
        !token.isEmpty else {
            return nil
        }

        return token
    }

    // MARK: - Support Authorization

    /*
     * Calling search with an empty string is intentional.
     *
     * The backend verifies the support device BEFORE checking
     * the search length, so this doubles as our device
     * authorization check without needing another endpoint.
     */
    func isAuthorizedSupportDevice(
    vendorId: Int
    ) async -> Bool {

        do {
            _ = try await searchResidents(
                vendorId: vendorId,
                search: ""
            )

            return true
        } catch {
            return false
        }
    }

    // MARK: - Search

    func searchResidents(
    vendorId: Int,
    search: String
    ) async throws -> [SupportResident] {

        guard let token = storedDeviceToken else {
            throw SupportResidentAPIError.noDeviceToken
        }

        let urlString =
        "\(baseURL)/\(vendorId)" +
        "/support-residents/search"

        guard let url = URL(string: urlString) else {
            throw SupportResidentAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        request.httpBody =
        try JSONEncoder().encode(
            SupportResidentSearchPayload(
                device_token: token,
                search: search
            )
        )

        let (data, response) =
        try await URLSession.shared.data(
            for: request
        )

        guard let httpResponse =
        response as? HTTPURLResponse else {
            throw SupportResidentAPIError.invalidResponse
        }

        let decoded =
        try JSONDecoder().decode(
            SupportResidentSearchResponse.self,
            from: data
        )

        guard (200...299).contains(
            httpResponse.statusCode
        ),
        decoded.success != false else {

            throw SupportResidentAPIError.server(
                decoded.error ??
                "Unable to search residents."
            )
        }

        return decoded.residents ?? []
    }

    // MARK: - Switch

    func switchResident(
    vendorId: Int,
    residentId: Int
    ) async throws -> SupportResident {

        guard let token = storedDeviceToken else {
            throw SupportResidentAPIError.noDeviceToken
        }

        let urlString =
        "\(baseURL)/\(vendorId)" +
        "/support-resident"

        guard let url = URL(string: urlString) else {
            throw SupportResidentAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        request.httpBody =
        try JSONEncoder().encode(
            SupportResidentSwitchPayload(
                device_token: token,
                resident_id: residentId,
                environment:
                VendorPushRegistration.environment
            )
        )

        let (data, response) =
        try await URLSession.shared.data(
            for: request
        )

        guard let httpResponse =
        response as? HTTPURLResponse else {
            throw SupportResidentAPIError.invalidResponse
        }

        let decoded =
        try JSONDecoder().decode(
            SupportResidentSwitchResponse.self,
            from: data
        )

        guard (200...299).contains(
            httpResponse.statusCode
        ),
        decoded.success == true,
        let resident = decoded.resident else {

            throw SupportResidentAPIError.server(
                decoded.error ??
                "Unable to switch resident."
            )
        }

        return resident
    }

    // MARK: - Clear

    func clearResident(
    vendorId: Int
    ) async throws {

        guard let token = storedDeviceToken else {
            throw SupportResidentAPIError.noDeviceToken
        }

        let urlString =
        "\(baseURL)/\(vendorId)" +
        "/support-resident"

        guard let url = URL(string: urlString) else {
            throw SupportResidentAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        request.httpBody =
        try JSONEncoder().encode(
            SupportResidentClearPayload(
                device_token: token
            )
        )

        let (data, response) =
        try await URLSession.shared.data(
            for: request
        )

        guard let httpResponse =
        response as? HTTPURLResponse else {
            throw SupportResidentAPIError.invalidResponse
        }

        let decoded =
        try JSONDecoder().decode(
            SupportResidentClearResponse.self,
            from: data
        )

        guard (200...299).contains(
            httpResponse.statusCode
        ),
        decoded.success != false else {

            throw SupportResidentAPIError.server(
                decoded.error ??
                "Unable to end support mode."
            )
        }
    }
}

// Scoped, in-memory support administrator credentials. Never persisted.
@MainActor final class SupportAdminAccess: ObservableObject {
    static let shared = SupportAdminAccess()
    @Published private(set) var residentId = 0
    @Published private(set) var eventToken = ""
    @Published private(set) var boardToken = ""
    private(set) var expiresAt = Date.distantPast
    func clear() { residentId = 0; eventToken = ""; boardToken = ""; expiresAt = .distantPast }
    func valid(for id: Int) -> Bool {
        id > 0 && residentId == id && !eventToken.isEmpty && expiresAt > Date()
    }
    func verify(vendorId: Int, residentId: Int, key: String) async throws {
        guard vendorId == 35, let device = SupportResidentAPI.shared.storedDeviceToken,
              let url = URL(string: "https://crm-function-app-5d4de511071d.herokuapp.com/server/resident_function/api/vendors/35/support-admin/session")
        else { throw SupportResidentAPIError.noDeviceToken }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["device_token":device,"resident_id":residentId,"admin_key":key])
        let (data,response) = try await URLSession.shared.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with:data)) as? [String:Any] ?? [:]
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let token = json["event_access_token"] as? String, !token.isEmpty else {
            throw SupportResidentAPIError.server(json["error"] as? String ?? "Administrator verification failed.")
        }
        self.residentId = residentId
        eventToken = token
        boardToken = json["board_access_token"] as? String ?? ""
        expiresAt = Date().addingTimeInterval(14 * 60)
    }
}

@MainActor struct CommunitySupportReadAuthorization: View {
    let residentId: Int
    @AppStorage("vendorId") private var vendorId = 0
    @ObservedObject private var access = SupportAdminAccess.shared
    @State private var key = ""
    @State private var busy = false
    @State private var error = ""
    var body: some View {
        if vendorId == 35 && !access.valid(for: residentId) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Authorize support session").font(.headline).foregroundStyle(.cyan)
                Text("Required only for administrator preview. Residents use their normal login.").font(.caption).foregroundStyle(.white.opacity(0.75))
                SecureField("Administrator key", text: $key).textContentType(.password).padding(12).background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(.white)
                Button("Authorize support") {
                    Task {
                        busy = true; error = ""
                        defer { busy = false; key = "" }
                        do { try await access.verify(vendorId: vendorId, residentId: residentId, key: key) }
                        catch { self.error = error.localizedDescription }
                    }
                }.buttonStyle(.borderedProminent).tint(.cyan).disabled(busy || key.isEmpty)
                if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.orange) }
            }
        }
    }
}

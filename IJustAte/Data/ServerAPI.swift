//
//  ServerAPI.swift
//  IJustAte
//

import Foundation

/// Calls to ijustate-server. The address is in ServerConfig.swift (untracked).
enum ServerAPI {

    // MARK: Payloads

    /// A food as the server sends and accepts it. Macros are per serving.
    struct FoodPayload: Codable, Sendable {
        var id: Int32
        var name: String
        var cal: Double
        var car: Double
        var pro: Double
        var fat: Double

        @MainActor
        init(_ food: FoodEntity) {
            id = food.id
            name = food.name
            cal = food.cal
            car = food.car
            pro = food.pro
            fat = food.fat
        }

        var macros: Macros { Macros(cal: cal, car: car, pro: pro, fat: fat) }
    }

    struct CatalogUpdate: Decodable, Sendable {
        var foods: [FoodPayload]
        var timestamp: String
        /// The payload is the whole catalog, not just changes.
        var reset: Bool
    }

    /// One food the server found in a plate photo.
    struct PlateItem: Decodable, Sendable {
        var name: String
        /// The catalog food this is, if the model matched one.
        var foodId: Int32?
        /// Servings of the matched food. 1 when unmatched.
        var servings: Double
        /// "about 1 cup"
        var portion: String
        /// Estimated macros of the portion pictured.
        var cal: Double
        var car: Double
        var pro: Double
        var fat: Double
        /// "high", "medium" or "low"
        var confidence: String

        var estimate: Macros { Macros(cal: cal, car: car, pro: pro, fat: fat) }
    }

    struct ServerError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: Endpoints

    static func fetchCatalog(since timestamp: String?) async throws -> CatalogUpdate {
        var components = URLComponents(url: try url("foods/api/foods/"), resolvingAgainstBaseURL: false)!
        if let timestamp, !timestamp.isEmpty {
            components.queryItems = [URLQueryItem(name: "time", value: timestamp)]
        }
        return try await send(URLRequest(url: components.url!), session: shortSession)
    }

    /// Offers a food to the shared catalog. It waits for approval in the admin,
    /// so failure only means the food stays local.
    static func submit(_ food: FoodPayload) async {
        do {
            var request = URLRequest(url: try url("foods/api/foods/"))
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(food)
            let _: FoodPayload = try await send(request, session: shortSession)
        } catch {
            print("Couldn't submit \(food.name) to the server: \(error.localizedDescription)")
        }
    }

    /// Sends a plate photo and the catalog to the server, which asks Claude
    /// what is on the plate. Takes several seconds.
    static func analyzePlate(jpeg: Data, catalog: [FoodPayload], note: String?) async throws -> [PlateItem] {
        struct Body: Encodable {
            let image: String
            let foods: [FoodPayload]
            let note: String
        }
        struct Response: Decodable {
            let items: [PlateItem]
        }
        var request = URLRequest(url: try url("foods/api/analyze/"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(
            Body(image: jpeg.base64EncodedString(), foods: catalog, note: note ?? "")
        )
        let response: Response = try await send(request, session: longSession)
        return response.items
    }

    // MARK: Plumbing

    private static let shortSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    private static let longSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 90
        return URLSession(configuration: config)
    }()

    private static func url(_ path: String) throws -> URL {
        guard let url = URL(string: ServerConfig.baseURL + path) else {
            throw ServerError(message: "The server address in ServerConfig.swift is invalid.")
        }
        return url
    }

    // foods/vision.py errors are {"error": ...}; DRF's (throttling etc.) are {"detail": ...}.
    // At type scope because Swift doesn't allow types nested in generic functions.
    private struct ErrorBody: Decodable { let error: String?; let detail: String? }

    private static func send<T: Decodable>(_ request: URLRequest, session: URLSession) async throws -> T {
        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch let error as URLError where error.code == .timedOut {
            throw ServerError(message: "The server took too long to answer.")
        } catch let error as URLError {
            throw ServerError(message: "Couldn't reach the server. Is Tailscale connected? (\(error.localizedDescription))")
        }
        let (data, response) = result

        guard let http = response as? HTTPURLResponse else {
            throw ServerError(message: "The server sent an unexpected response.")
        }
        guard (200...299).contains(http.statusCode) else {
            let body = try? JSONDecoder().decode(ErrorBody.self, from: data)
            throw ServerError(message: body?.error ?? body?.detail ?? "The server returned an error (\(http.statusCode)).")
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }
}

import Foundation
import Security
import UIKit

struct MealEstimate {
    enum Confidence: String, Codable { case low, medium, high }
    var name: String
    var items: [FoodItem]
    var confidence: Confidence
    var assumptions: String
}

enum FoodAIModel: String, CaseIterable, Identifiable {
    case opus = "claude-opus-5-6"
    case sonnet = "claude-sonnet-5-6"
    case haiku = "claude-haiku-5-5"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .opus: return "Claude Opus (best estimates)"
        case .sonnet: return "Claude Sonnet (about half the cost)"
        case .haiku: return "Claude Haiku (cheapest)"
        }
    }
    /// If a safety check declines the photo, let the API retry on another model. Haiku has no such option.
    var supportsFallback: Bool { self != .haiku }
}

enum FoodAIError: LocalizedError {
    case noKey, badKey, busy, declined, unreadable, noFood, noRecipes, api(String)
    var errorDescription: String? {
        switch self {
        case .noKey: return "Add your Anthropic API key in Settings to use photo logging."
        case .badKey: return "Anthropic rejected the API key. Check it in Settings."
        case .busy: return "The AI service is busy right now. Try again in a moment."
        case .declined: return "The AI declined to look at this one. Try another photo or enter it by hand."
        case .unreadable: return "The estimate came back incomplete. Try again."
        case .noFood: return "No food found. Try another photo, or describe the meal."
        case .noRecipes: return "No recipes came back for that. Try changing your request."
        case .api(let message): return message
        }
    }
}

/// Estimates macros from a photo, a description, or both, using the Claude Messages API.
struct FoodAI {
    var apiKey: String
    var model: FoodAIModel = .opus
    var diets: [Diet] = []
    var session: URLSession = .shared

    func estimate(photo: Data?, note: String, correcting previous: MealEstimate? = nil) async throws -> MealEstimate {
        guard !apiKey.isEmpty else { throw FoodAIError.noKey }
        let request = try Self.request(apiKey: apiKey, model: model, photo: photo, note: note, previous: previous, diets: diets)
        let (data, response) = try await session.data(for: request)
        return try Self.parse(data, status: (response as? HTTPURLResponse)?.statusCode ?? 0, diets: diets)
    }

    private static let instructions = """
    You estimate the nutrition of meals for a food diary. Identify each distinct food or drink and give your best \
    single estimate of the amount actually served, using plates, cutlery, hands and packaging for scale. Include \
    cooking oil, butter, dressings and sauces when they are visible or normal for the dish, as their own items when \
    they add meaningful calories. Read any visible nutrition label and use its numbers. The person's note overrides \
    what you see. Values are for the portion served, not per 100 g, and calories must roughly equal \
    4 x protein + 4 x carbs + 9 x fat, except for alcohol. In assumptions, say in one or two short sentences what you \
    were least sure of. If there is no food or drink, set is_food to false and return an empty items list.
    """

    static func request(apiKey: String, model: FoodAIModel, photo: Data?, note: String, previous: MealEstimate?, diets: [Diet] = []) throws -> URLRequest {
        let checked = diets.filter(\.restrictsFoods)
        var content: [[String: Any]] = []
        if let photo {
            content.append(["type": "image", "source": [
                "type": "base64", "media_type": "image/jpeg", "data": photo.base64EncodedString(),
            ]])
        }
        var text = photo == nil ? "Estimate the macros of this meal from the description." : "Estimate the macros of this meal."
        if let previous {
            let lines = previous.items.map {
                "- \($0.name), \($0.portion): \(Int($0.total.calories)) kcal, P \(Int($0.total.protein)) C \(Int($0.total.carbs)) F \(Int($0.total.fat))"
            }
            text += "\n\nYour earlier estimate:\n" + lines.joined(separator: "\n")
            text += "\n\nRevise it using the person's correction and keep everything the correction does not affect."
        }
        if !note.isEmpty { text += "\n\nNote from the person: \(note)" }
        if !checked.isEmpty {
            text += "\n\nThe person follows these diets:\n"
            text += checked.map { "- \($0.rawValue): \($0.title). \($0.focus)." }.joined(separator: "\n")
            text += "\n\nIn each item's diet_flags, list only the diets that food breaks or probably breaks, with a reason of "
            text += "at most eight words. Include likely hidden ingredients, such as wheat in soy sauce, and say \"likely\" when "
            text += "you can't see it. For keto, flag foods whose portion uses a large share of 50 g of carbs. Leave the list "
            text += "empty for foods that fit. Diets do not change the macro estimate."
        }
        content.append(["type": "text", "text": text])

        let number: [String: Any] = ["type": "number"]
        let string: [String: Any] = ["type": "string"]
        var itemFields: [String: Any] = [
            "name": string,
            "portion": ["type": "string", "description": "Amount served, e.g. '1 cup (160 g)'"],
            "calories": number, "protein_g": number, "carbs_g": number, "fat_g": number, "fiber_g": number,
        ]
        if !checked.isEmpty {
            let flagFields: [String: Any] = [
                "diet": ["type": "string", "enum": checked.map(\.rawValue)] as [String: Any],
                "reason": string,
            ]
            itemFields["diet_flags"] = ["type": "array", "items": object(flagFields)] as [String: Any]
        }
        let fields: [String: Any] = [
            "is_food": ["type": "boolean"],
            "meal_name": ["type": "string", "description": "Short name, at most five words"],
            "items": ["type": "array", "items": object(itemFields)] as [String: Any],
            "confidence": ["type": "string", "enum": ["low", "medium", "high"]] as [String: Any],
            "assumptions": string,
        ]
        return try makeRequest(apiKey: apiKey, model: model, system: instructions, content: content, schema: object(fields))
    }

    /// One Messages API request whose reply must match `schema`.
    static func makeRequest(apiKey: String, model: FoodAIModel, system: String, content: [[String: Any]], schema: [String: Any]) throws -> URLRequest {
        var body: [String: Any] = [
            "model": model.rawValue,
            "max_tokens": 16000,
            "system": system,
            "messages": [["role": "user", "content": content] as [String: Any]],
            "output_config": [
                "effort": "medium",
                "format": ["type": "json_schema", "schema": schema] as [String: Any],
            ] as [String: Any],
        ]

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        if model.supportsFallback {
            body["fallbacks"] = "default"
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    static func object(_ properties: [String: Any]) -> [String: Any] {
        ["type": "object", "properties": properties, "required": properties.keys.sorted(), "additionalProperties": false]
    }

    private struct Reply: Decodable {
        struct Block: Decodable { var type: String; var text: String? }
        var content: [Block]
        var stop_reason: String?
    }

    private struct Failure: Decodable {
        struct Detail: Decodable { var message: String }
        var error: Detail
    }

    private struct Payload: Decodable {
        struct Flag: Decodable { var diet: String; var reason: String }
        struct Item: Decodable {
            var name: String
            var portion: String
            var calories, protein_g, carbs_g, fat_g, fiber_g: Double
            var diet_flags: [Flag]?
        }
        var is_food: Bool
        var meal_name: String
        var items: [Item]
        var confidence: MealEstimate.Confidence
        var assumptions: String
    }

    /// The JSON the model wrote, or an error that says what went wrong.
    static func replyJSON(_ data: Data, status: Int) throws -> Data {
        switch status {
        case 200: break
        case 401, 403: throw FoodAIError.badKey
        case 429, 500...599: throw FoodAIError.busy
        default:
            let message = (try? JSONDecoder().decode(Failure.self, from: data))?.error.message
            throw FoodAIError.api(message ?? "The AI service returned error \(status).")
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw FoodAIError.unreadable }
        if reply.stop_reason == "refusal" { throw FoodAIError.declined }
        guard reply.stop_reason == "end_turn",
              let text = reply.content.last(where: { $0.type == "text" })?.text
        else { throw FoodAIError.unreadable }
        return Data(text.utf8)
    }

    static func parse(_ data: Data, status: Int, diets: [Diet] = []) throws -> MealEstimate {
        let json = try replyJSON(data, status: status)
        guard let payload = try? JSONDecoder().decode(Payload.self, from: json) else { throw FoodAIError.unreadable }
        guard payload.is_food, !payload.items.isEmpty else { throw FoodAIError.noFood }

        let items = payload.items.map { item -> FoodItem in
            let flags = item.diet_flags?.compactMap { flag in
                Diet(rawValue: flag.diet).flatMap { diets.contains($0) ? DietFlag(diet: $0, reason: flag.reason) : nil }
            }
            return FoodItem(name: item.name, portion: item.portion, macros: Macros(
                calories: max(0, item.calories), protein: max(0, item.protein_g), carbs: max(0, item.carbs_g),
                fat: max(0, item.fat_g), fiber: max(0, item.fiber_g)), flags: flags)
        }
        return MealEstimate(name: payload.meal_name, items: items, confidence: payload.confidence, assumptions: payload.assumptions)
    }
}

extension UIImage {
    /// A JPEG small enough to send and store, with camera location data removed by redrawing.
    func mealJPEG(maxSide: CGFloat = 1280) -> Data? {
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).jpegData(withCompressionQuality: 0.8) { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// The API key lives in the iOS Keychain, on this device only.
enum KeyStore {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "forge.anthropic",
        kSecAttrAccount as String: "api-key",
    ]

    static func load() -> String {
        var lookup = query
        lookup[kSecReturnData as String] = true
        var result: AnyObject?
        guard SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        SecItemDelete(query as CFDictionary)
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        var item = query
        item[kSecValueData as String] = Data(trimmed.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}

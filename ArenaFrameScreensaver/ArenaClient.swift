import Foundation

struct ArenaSlide: Sendable, Equatable {
    let blockID: Int
    let title: String?
    let imageURL: URL
}

/// Are.na API v3: `GET /v3/channels/{slug}/contents` with pagination.
enum ArenaClient {
    private static let baseURL = URL(string: "https://api.are.na/v3")!

    enum ArenaError: Error, LocalizedError {
        case invalidURL
        case httpStatus(Int, String?)
        case decoding(Error)

        var errorDescription: String? {
            switch self {
            case .invalidURL: return "Invalid API URL."
            case let .httpStatus(code, body):
                let tail = body.map { String($0.prefix(200)) } ?? ""
                return "Are.na returned HTTP \(code). \(tail)"
            case let .decoding(err): return "Could not parse response: \(err.localizedDescription)"
            }
        }
    }

    private struct ContentsEnvelope: Decodable {
        let data: [BlockDTO]
        let meta: MetaDTO
    }

    private struct MetaDTO: Decodable {
        let current_page: Int?
        let next_page: Int?
        let has_more_pages: Bool?
        let total_pages: Int?
    }

    private struct BlockDTO: Decodable {
        let id: Int
        let title: String?
        let image: ImageDTO?
    }

    private struct ImageDTO: Decodable {
        let src: String?
        let small: VariantDTO?
        let medium: VariantDTO?
        let large: VariantDTO?
    }

    private struct VariantDTO: Decodable {
        let src: String?
    }

    static func fetchAllSlides(channelSlug: String, accessToken: String?, quality: ImageQuality) async throws -> [ArenaSlide] {
        var all: [ArenaSlide] = []
        var page = 1
        let per = 100

        while true {
            let env = try await fetchContentsPage(slug: channelSlug, page: page, per: per, accessToken: accessToken)
            for block in env.data {
                if let slide = slide(from: block, quality: quality) {
                    all.append(slide)
                }
            }
            let more = env.meta.has_more_pages ?? ((env.meta.next_page ?? 0) > 0)
            if !more { break }
            if let total = env.meta.total_pages, page >= total { break }
            page += 1
            if page > 500 { break }
        }

        return all
    }

    private static func fetchContentsPage(slug: String, page: Int, per: Int, accessToken: String?) async throws -> ContentsEnvelope {
        var components = URLComponents(url: baseURL.appendingPathComponent("channels/\(slug)/contents"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per", value: String(per)),
        ]
        guard let url = components?.url else { throw ArenaError.invalidURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let accessToken, !accessToken.isEmpty {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ArenaError.httpStatus(-1, nil) }
        guard (200 ... 299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8)
            throw ArenaError.httpStatus(http.statusCode, body)
        }
        do {
            let decoder = JSONDecoder()
            return try decoder.decode(ContentsEnvelope.self, from: data)
        } catch {
            throw ArenaError.decoding(error)
        }
    }

    private static func slide(from block: BlockDTO, quality: ImageQuality) -> ArenaSlide? {
        guard let image = block.image else { return nil }
        let urlString = pickURL(image: image, quality: quality)
        guard let urlString, let url = URL(string: urlString) else { return nil }
        return ArenaSlide(blockID: block.id, title: block.title, imageURL: url)
    }

    private static func pickURL(image: ImageDTO, quality: ImageQuality) -> String? {
        switch quality {
        case .small:
            return image.small?.src ?? image.medium?.src ?? image.large?.src ?? image.src
        case .medium:
            return image.medium?.src ?? image.large?.src ?? image.src ?? image.small?.src
        case .original:
            return image.src ?? image.large?.src ?? image.medium?.src ?? image.small?.src
        }
    }
}

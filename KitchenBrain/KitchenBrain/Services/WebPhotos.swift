// WebPhotos.swift
// Kitchen Brain: real food photos from Wikimedia Commons, with who took them and under which licence.
//
// Resources/WebPhotos.json has the table: which photo each cookbook dish shows, and which photo stands for each kind of
// food when a dish or a kitchen item has none of its own. The pictures are not in the app. They are loaded from
// Wikimedia the first time they are shown and kept in the phone's caches folder. docs/photo-credits.csv has the same
// table for people. Every photo's licence (CC0, public domain, CC BY, CC BY-SA) allows use in an app when the
// photographer is named, so the recipe page and Settings name them.

import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// One photo: where it is, who took it and its licence.
struct WebPhoto: Decodable, Equatable, Sendable {
    /// "4/4a/Tacos-al-Pastor.jpg": the file's folder and its name, already percent-encoded.
    let path: String
    let author: String
    let licence: String
    /// The original's width in pixels.
    let width: Int

    enum CodingKeys: String, CodingKey {
        case path = "u", author = "a", licence = "l", width = "w"
    }

    private var fileName: String { path.split(separator: "/", maxSplits: 2).last.map(String.init) ?? path }

    /// The sizes asked for: Wikimedia keeps these ready, so a photo comes at once.
    static let sizes = [330, 500, 960]

    /// The smallest ready size that fills `pixels`; the original when it is not wider than that size.
    func url(filling pixels: Int) -> URL? {
        let size = Self.sizes.first { $0 >= pixels } ?? 960
        let base = "https://upload.wikimedia.org/wikipedia/commons/"
        return URL(string: width > size ? "\(base)thumb/\(path)/\(size)px-\(fileName)" : base + path)
    }

    /// The photo's own page on Wikimedia Commons: author, licence and the original.
    var page: URL? { URL(string: "https://commons.wikimedia.org/wiki/File:" + fileName) }

    /// "Photo by Matt Saunders, CC BY-SA 3.0, Wikimedia Commons". Sizes and crops are the app's.
    var credit: String {
        let who = author == "Unknown" ? "Photo" : "Photo by \(author)"
        return "\(who), \(licence == "Public domain" ? "public domain" : licence), Wikimedia Commons"
    }
}

/// The table, read once from the app's own file.
enum WebPhotos {
    private struct Pick: Decodable, Sendable {
        let id: String
        let similar: Bool

        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            id = try row.decode(String.self)
            similar = try row.decode(Int.self) == 1
        }
    }

    private struct Book: Decodable, Sendable {
        var photos: [String: WebPhoto] = [:]
        var dishes: [String: Pick] = [:]
        var motifs: [String: String] = [:]
    }

    private static let book: Book = {
        guard let url = Bundle.main.url(forResource: "WebPhotos", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let book = try? JSONDecoder().decode(Book.self, from: data) else { return Book() }
        return book
    }()

    private static let prefix = "web:"

    /// "web:12" for a cookbook dish by its exact title; nil without a photo.
    static func asset(for title: String) -> String? {
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return book.dishes[key].map { prefix + $0.id }
    }

    /// The photo of a kind of food (`DishMotif.rawValue`).
    static func asset(forFood motif: String) -> String? {
        book.motifs[motif].map { prefix + $0 }
    }

    /// The photo behind an asset name made by `asset(for:)`; nil for a bundled picture's name.
    static func photo(named name: String) -> WebPhoto? {
        guard name.hasPrefix(prefix) else { return nil }
        return book.photos[String(name.dropFirst(prefix.count))]
    }

    /// What the recipe page says about its picture: the words, and the page they link to.
    static func credit(title: String, motif: String) -> (text: String, page: URL?)? {
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let pick = book.dishes[key], let photo = book.photos[pick.id] {
            return ((pick.similar ? "Shows a similar dish. " : "") + photo.credit, photo.page)
        }
        guard let id = book.motifs[motif], let photo = book.photos[id] else { return nil }
        return ("Shows a similar food. " + photo.credit, photo.page)
    }

    /// Every photo once, by author, for "Photo credits" in Settings.
    static var all: [(id: String, photo: WebPhoto)] {
        book.photos.map { (id: $0.key, photo: $0.value) }
            .sorted { ($0.photo.author.lowercased(), $0.photo.path) < ($1.photo.author.lowercased(), $1.photo.path) }
    }

    /// "Tacos al Pastor" from the photo's file name, for the credits list.
    static func fileTitle(_ photo: WebPhoto) -> String {
        let last = photo.path.split(separator: "/", maxSplits: 2).last.map(String.init) ?? photo.path
        let plain = last.removingPercentEncoding ?? last
        let name = (plain as NSString).deletingPathExtension
        return name.replacingOccurrences(of: "_", with: " ")
    }
}

#if canImport(UIKit)
/// Loads the photos: from the caches folder, else from Wikimedia. Two views that want the same photo share one download.
actor WebPhotoStore {
    static let shared = WebPhotoStore()

    private var running: [URL: Task<Data?, Never>] = [:]
    /// Photos that failed, and when: not asked for again for a minute, so an offline phone doesn't keep trying.
    private var failed: [URL: Date] = [:]

    private let session: URLSession = {
        let setup = URLSessionConfiguration.ephemeral
        setup.timeoutIntervalForRequest = 20
        setup.httpMaximumConnectionsPerHost = 4
        setup.httpAdditionalHeaders = ["User-Agent": "KitchenBrain/0.1 (iOS recipe app)"]
        return URLSession(configuration: setup)
    }()

    func image(named name: String, filling pixels: Int) async -> UIImage? {
        guard let url = WebPhotos.photo(named: name)?.url(filling: pixels) else { return nil }
        guard let data = await load(url) else { return nil }
        return UIImage(data: data)
    }

    private func load(_ url: URL) async -> Data? {
        let file = Self.file(for: url)
        if let saved = try? Data(contentsOf: file) { return saved }
        if let known = running[url] { return await known.value }
        if let last = failed[url], Date().timeIntervalSince(last) < 60 { return nil }
        let session = self.session
        let task = Task<Data?, Never> {
            guard let data = await Self.download(url, with: session) else { return nil }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
            return data
        }
        running[url] = task
        let data = await task.value
        running[url] = nil
        failed[url] = data == nil ? Date() : nil
        return data
    }

    /// Wikimedia turns away a phone that asks for many photos at once (429, 503): wait as long as it says, then ask again.
    private static func download(_ url: URL, with session: URLSession) async -> Data? {
        for wait in [2.0, 5.0, 10.0, 0.0] {
            guard let (data, response) = try? await session.data(from: url),
                  let answer = response as? HTTPURLResponse else { return nil }
            if answer.statusCode == 200 { return data.isEmpty ? nil : data }
            guard answer.statusCode == 429 || answer.statusCode == 503, wait > 0 else { return nil }
            let asked = answer.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 0
            let pause = min(max(wait, asked), 30) + Double.random(in: 0...1)
            try? await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
        }
        return nil
    }

    /// Caches/KitchenBrain/WebPhotos/<a stable number of the address>.
    private static func file(for url: URL) -> URL {
        var hash: UInt64 = 14_695_981_039_346_656_037            // FNV-1a: the same number on every launch
        for byte in url.absoluteString.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return AppFolders.caches.appendingPathComponent("WebPhotos", isDirectory: true)
            .appendingPathComponent(String(hash, radix: 16))
    }
}
#endif

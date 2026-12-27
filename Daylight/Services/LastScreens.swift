import CoreImage
import CryptoKit
import Foundation
import ImageIO
import Observation
import UIKit
import os

/// The renderer hands over only a reference to the newest submitted frame.
/// Closing the session seals this slot before any scaling or file work starts.
final class LastScreenCapture: Sendable {
    let id: MacID
    static let longestSide = 960

    private struct State {
        var newest: CVPixelBuffer?
        var closed = false
    }
    private let state = OSAllocatedUnfairLock(uncheckedState: State())

    init(_ id: MacID) { self.id = id }

    func submitted(_ pixels: CVPixelBuffer) {
        state.withLockUnchecked {
            if !$0.closed { $0.newest = pixels }
        }
    }

    func close() -> Bool {
        state.withLockUnchecked {
            $0.closed = true
            return $0.newest != nil
        }
    }

    func discard() {
        state.withLockUnchecked {
            $0.closed = true
            $0.newest = nil
        }
    }

    /// A decoder buffer is read-only. Release it as soon as the small image exists.
    fileprivate func thumbnail(using context: CIContext) -> UIImage? {
        let pixels = state.withLockUnchecked { state in
            defer { state.newest = nil }
            return state.newest
        }
        guard let pixels else { return nil }
        let image = CIImage(cvPixelBuffer: pixels)
        let scale = min(1, CGFloat(Self.longestSide) / max(image.extent.width, image.extent.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let bounds = CGRect(x: 0, y: 0, width: max(1, small.extent.width.rounded()),
                            height: max(1, small.extent.height.rounded()))
        guard let output = context.createCGImage(small, from: bounds) else { return nil }
        return UIImage(cgImage: output)
    }
}

/// Files have random names, contain only downscaled pixels and never live
/// in Documents. The system can purge them independently of the setting.
private actor LastScreenFiles {
    private let folder: URL?
    private let byteLimit = 2 * 1024 * 1024
    private lazy var context = CIContext(options: [.cacheIntermediates: false])

    init(folder: URL?) { self.folder = folder }

    func save(_ capture: LastScreenCapture, as name: UUID) -> UIImage? {
        guard !Task.isCancelled else { capture.discard(); return nil }
        guard let image = capture.thumbnail(using: context) else { return nil }
        guard let folder else { return image }
        guard let jpeg = image.jpegData(compressionQuality: 0.78), jpeg.count <= byteLimit else { return nil }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try jpeg.write(to: folder.appending(component: name.uuidString),
                           options: [.atomic, .completeFileProtection])
            return image
        } catch {
            return nil
        }
    }

    func read(_ name: UUID) -> UIImage? {
        guard let folder else { return nil }
        let url = folder.appending(component: name.uuidString)
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true, let size = values.fileSize else { return nil }
        guard size <= byteLimit else { remove(name); return nil }
        // A protected file may temporarily be unreadable while the device is locked.
        guard let data = try? Data(contentsOf: url) else { return nil }
        let bounds = 1...LastScreenCapture.longestSide
        guard data.count <= byteLimit, data.starts(with: [0xff, 0xd8]),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int, bounds.contains(width),
              let height = info[kCGImagePropertyPixelHeight] as? Int, bounds.contains(height),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else {
            remove(name)
            return nil
        }
        return UIImage(cgImage: image)
    }

    func remove(_ name: UUID) {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: folder.appending(component: name.uuidString))
    }

    func prune(keeping names: Set<UUID>) {
        guard let folder, let entries = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for entry in entries {
            if let name = UUID(uuidString: entry), !names.contains(name) { remove(name) }
        }
    }
}

/// One local thumbnail per saved pairing. Only an opaque file reference or
/// an explicit opt-out goes in defaults. A new pairing must never inherit an
/// image through a reused host ID, even across an interrupted Forget.
@MainActor
@Observable
final class LastScreens {
    private enum Entry: Codable, Equatable {
        case disabled
        case image(binding: Data, name: UUID)
    }

    private struct Binding: Equatable {
        let kind: ComputerKind
        let digest: Data
    }

    private static let key = "lastScreens"
    private let files: LastScreenFiles
    private let defaults: UserDefaults?
    private let store: (any PairedHostStore)?
    private var records: [String: Entry] {
        didSet { defaults?.set(try? JSONEncoder().encode(records), forKey: Self.key) }
    }
    private var bindings: [MacID: Binding] = [:]
    private var images: [MacID: UIImage] = [:]
    @ObservationIgnored private var capture: LastScreenCapture?
    @ObservationIgnored private var pending: [MacID: Task<Void, Never>] = [:]
    @ObservationIgnored private var startup: Task<Void, Never>?

    /// Without a pairing store the cache is in memory, for stand-ins and tests.
    init(store: (any PairedHostStore)? = nil, defaults: UserDefaults? = nil, folder: URL? = nil) {
        self.store = store
        self.defaults = defaults
        files = LastScreenFiles(folder: folder)
        records = defaults?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    }

    func synchronize(_ pairs: [PairedMac]) {
        let saved = store?.pairedHosts ?? []
        var current = [MacID: Binding]()
        for pair in pairs {
            let kind: UInt8 = pair.kind == .mac ? 1 : 2
            if let store {
                guard let id = pair.id.hostID, store.kind(of: id) == pair.kind,
                      let host = saved.first(where: { $0.hostID == id }) else { continue }
                let digest = SHA256.hash(data: Data([kind]) + host.pairID)
                current[pair.id] = Binding(kind: pair.kind, digest: Data(digest))
            } else {
                current[pair.id] = Binding(kind: pair.kind, digest: Data([kind]))
            }
        }
        guard startup == nil || current != bindings else { return }
        for (id, old) in bindings where current[id] != old { clear(id) }
        let previous = bindings
        bindings = current
        records = records.filter { key, entry in
            guard let binding = current[MacID(key)] else { return false }
            if case .image(let stored, _) = entry { return stored == binding.digest }
            return true
        }
        if startup == nil {
            let names = Set(records.values.compactMap { entry -> UUID? in
                if case .image(_, let name) = entry { return name }
                return nil
            })
            startup = Task { [files] in await files.prune(keeping: names) }
        }
        for (id, binding) in current where previous[id] != binding {
            guard case .image(_, let name) = records[id.rawValue] else { continue }
            pending[id] = Task { [weak self, files] in
                let image = await files.read(name)
                guard !Task.isCancelled else { return }
                self?.images[id] = image
            }
        }
    }

    func enabled(for id: MacID) -> Bool {
        bindings[id] != nil && records[id.rawValue] != .disabled
    }

    func setEnabled(_ enabled: Bool, for id: MacID) {
        guard bindings[id] != nil, enabled != self.enabled(for: id) else { return }
        clear(id)
        records[id.rawValue] = enabled ? nil : .disabled
    }

    func image(for id: MacID) -> UIImage? { enabled(for: id) ? images[id] : nil }

    func image(for card: MacCard) -> UIImage? {
        guard bindings[card.id]?.kind == card.kind else { return nil }
        return switch card.status {
        case .notPaired, .notVerified: nil
        case .online, .notOnline, .notOnThisNetwork: image(for: card.id)
        }
    }

    /// Successful re-pairing clears old pixels even if the certificates
    /// stayed the same. Preserve an explicit opt-out until Forget.
    func clear(_ id: MacID) {
        if capture?.id == id {
            capture?.discard()
            capture = nil
        }
        pending.removeValue(forKey: id)?.cancel()
        images[id] = nil
        if case .image(_, let name) = records[id.rawValue] {
            records[id.rawValue] = nil
            Task { [files] in await files.remove(name) }
        }
    }

    func begin(_ id: MacID) -> LastScreenCapture? {
        guard enabled(for: id) else { return nil }
        capture?.discard()
        let next = LastScreenCapture(id)
        capture = next
        return next
    }

    /// A failed connection or a desktop that never showed a picture does
    /// not replace the last successful one. Ignore late callbacks and writes.
    @discardableResult
    func finish(_ session: LastScreenCapture?) -> Task<Void, Never>? {
        guard let session, session === capture else { return nil }
        capture = nil
        let id = session.id
        guard session.close(), enabled(for: id), let binding = bindings[id] else { return nil }
        pending[id]?.cancel()
        let name = UUID()
        let task = Task { [weak self, files, startup] in
            await startup?.value
            guard let image = await files.save(session, as: name) else { return }
            guard let self, !Task.isCancelled, self.bindings[id] == binding, self.enabled(for: id) else {
                await files.remove(name)
                return
            }
            let old = self.records[id.rawValue]
            self.records[id.rawValue] = .image(binding: binding.digest, name: name)
            self.images[id] = image
            if case .image(_, let previous) = old { await files.remove(previous) }
        }
        pending[id] = task
        return task
    }

    #if DEBUG
    func sample(_ image: UIImage, for id: MacID) {
        guard store == nil, enabled(for: id) else { return }
        images[id] = image
    }
    #endif
}

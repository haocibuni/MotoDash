import Foundation
import ObjectiveC

/// Reverse geocodes actual WGS84 track endpoints, independently of the planned destination.
/// Requests are serialized, successful addresses are cached locally, and failures are retryable.
final class RideAddressResolver: NSObject {
    static let shared = RideAddressResolver()
    private struct Job { let key: String; let lat: Double; let lng: Double }
    private var queue: [Job] = []
    private var waiters: [String: [(String?) -> Void]] = [:]
    private var cache: [String: String] = [:]
    private var failedAt: [String: Date] = [:]
    private var current: Job?
    private var request: AMapReGeocodeSearchRequest?
    private var api: AMapSearchAPI?
    private var timeout: DispatchWorkItem?
    private let cacheKey = "ride_endpoint_addresses_v1"

    override private init() {
        super.init()
        class_addProtocol(RideAddressResolver.self, AMapSearchDelegate.self)
        if let data = UserDefaults.standard.data(forKey: cacheKey) {
            cache = (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
        }
    }

    func resolve(lat: Double, lng: Double, force: Bool = false, completion: @escaping (String?) -> Void) {
        guard let key = RideAddressKey.make(lat: lat, lng: lng), !Settings.shared.amapKeyInUse.isEmpty else {
            completion(nil); return
        }
        if let address = cache[key] { completion(address); return }
        if !force, let date = failedAt[key], Date().timeIntervalSince(date) < 60 { completion(nil); return }
        if waiters[key] != nil { waiters[key]?.append(completion); return }
        waiters[key] = [completion]
        queue.append(Job(key: key, lat: lat, lng: lng))
        next()
    }

    private func next() {
        guard current == nil, !queue.isEmpty else { return }
        let job = queue.removeFirst(); current = job
        let coordinate = MapGeo.wgsToGcj(job.lat, job.lng)
        let request = AMapReGeocodeSearchRequest()
        request.location = AMapGeoPoint.location(withLatitude: CGFloat(coordinate.lat), longitude: CGFloat(coordinate.lng))
        request.radius = 100; request.requireExtension = false
        self.request = request
        api = AMapSearchAPI(); api?.delegate = (self as AnyObject) as? AMapSearchDelegate
        let work = DispatchWorkItem { [weak self] in
            guard self?.current?.key == job.key else { return }
            self?.finish(nil)
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: work)
        api?.aMapReGoecodeSearch(request)
    }

    private func finish(_ address: String?) {
        guard let job = current else { return }
        timeout?.cancel(); timeout = nil
        api?.delegate = nil; api = nil; request = nil; current = nil
        let text = address?.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = text.flatMap { $0.isEmpty ? nil : $0 }
        if let value = value {
            cache[job.key] = value; failedAt.removeValue(forKey: job.key)
            if cache.count > 512 { for key in cache.keys.sorted().prefix(cache.count - 512) { cache.removeValue(forKey: key) } }
            if let data = try? JSONEncoder().encode(cache) { UserDefaults.standard.set(data, forKey: cacheKey) }
        } else { failedAt[job.key] = Date() }
        let callbacks = waiters.removeValue(forKey: job.key) ?? []
        callbacks.forEach { $0(value) }
        // Leave the main run loop free between SDK requests and cached callbacks.
        DispatchQueue.main.async { [weak self] in self?.next() }
    }

    @objc(onReGeocodeSearchDone:response:)
    func completed(_ request: AMapReGeocodeSearchRequest?, response: AMapReGeocodeSearchResponse?) {
        let address = response?.regeocode?.formattedAddress
        DispatchQueue.main.async { [weak self] in
            guard let self = self, request === self.request else { return }
            self.finish(address)
        }
    }
    @objc(AMapSearchRequest:didFailWithError:)
    func failed(_ request: Any?, error: NSError?) {
        guard let request = request as? AMapReGeocodeSearchRequest else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self, request === self.request else { return }
            self.finish(nil)
        }
    }
}

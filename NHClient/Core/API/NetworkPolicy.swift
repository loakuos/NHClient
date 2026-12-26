import Foundation
import Network
import Observation

@MainActor
@Observable
public final class NetworkPolicy {
    public private(set) var isOnWiFi: Bool = true
    public private(set) var isConnected: Bool = true

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.nhclient.ios.networkpolicy")

    public init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let wifi = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            let connected = path.status == .satisfied
            Task { @MainActor [weak self] in
                self?.isOnWiFi = wifi
                self?.isConnected = connected
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    public func effectiveDataUsage(settings: AppSettings) -> DataUsageType {
        isOnWiFi ? settings.wifiUsage : settings.cellularUsage
    }
}

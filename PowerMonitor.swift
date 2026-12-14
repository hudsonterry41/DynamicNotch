import Foundation
import IOKit.ps

/// Publishes battery level / charging state and whether the Mac is running on battery.
final class PowerMonitor: ObservableObject {
    static let shared = PowerMonitor()

    @Published private(set) var level: Int = 100
    @Published private(set) var isCharging = false
    @Published private(set) var onBattery = false
    @Published private(set) var hasBattery = false

    private var runLoopSource: CFRunLoopSource?

    private init() {
        refresh()
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { ctx in
            guard let ctx = ctx else { return }
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async { monitor.refresh() }
        }
        if let source = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = source
        }
    }

    func refresh() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return }

        let providing = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
        onBattery = (providing == kIOPSBatteryPowerValue)

        var foundBattery = false
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?
                    .takeUnretainedValue() as? [String: Any] else { continue }
            if let current = desc[kIOPSCurrentCapacityKey] as? Int,
               let maximum = desc[kIOPSMaxCapacityKey] as? Int, maximum > 0 {
                foundBattery = true
                level = current * 100 / maximum
                isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            }
        }
        hasBattery = foundBattery
    }
}

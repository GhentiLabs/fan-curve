import IOKit.ps

public enum Power {
    public static var isOnBattery: Bool {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        return IOPSGetProvidingPowerSourceType(info).takeUnretainedValue() as String == kIOPMBatteryPowerKey
    }

    public static var hasBattery: Bool {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        return sources.contains {
            let source = IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
            return source?[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
        }
    }
}

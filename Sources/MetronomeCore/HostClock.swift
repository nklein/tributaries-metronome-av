import Darwin

/// Seconds on the host clock (`mach_absolute_time`), the clock Core Audio uses
/// for `AudioTimeStamp.mHostTime`. Frames, the display, and the audio all use
/// this clock, so a phase can be extrapolated to the exact time a sample plays.
public enum HostClock {
    private static let secondsPerTick: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom) / 1e9
    }()

    public static func now() -> Double {
        seconds(hostTime: mach_absolute_time())
    }

    public static func seconds(hostTime: UInt64) -> Double {
        Double(hostTime) * secondsPerTick
    }
}

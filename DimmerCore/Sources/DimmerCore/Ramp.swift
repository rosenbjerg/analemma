public func percentOf(_ pct: Int, _ maximum: UInt16) -> UInt16 {
    UInt16((Double(pct) * Double(maximum) / 100).rounded())
}

public func stepToward(_ current: UInt16, _ target: UInt16, _ maximum: UInt16) -> UInt16 {
    let step = max(1, percentOf(1, maximum))
    if current < target {
        return min(current + min(step, target - current), target)
    }
    return max(current - min(step, current), target)
}

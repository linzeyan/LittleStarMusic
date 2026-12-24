struct StrumTracker {
    static let turnDistance = 0.3

    private(set) var isFresh = true
    private var direction = 0
    private var last: Int?
    private var reach = 0.0

    mutating func land(on string: Int) { last = string }

    mutating func cross(string: Int, direction new: Int) {
        if direction != 0, new != direction, reach >= Self.turnDistance { isFresh = true }
        direction = new
        last = string
        reach = 0
    }

    mutating func move(to position: Double) {
        if let last { reach = max(reach, abs(position - Double(last))) }
    }

    mutating func count() { isFresh = false }
}

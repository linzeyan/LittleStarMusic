struct StrumTracker {
    static let stringsPerStrum = 3

    private var direction = 0
    private var crossed: Set<Int> = []

    mutating func cross(string: Int, direction new: Int) -> Bool {
        if new != 0, direction != 0, new != direction { crossed = [] }
        if new != 0 { direction = new }
        let before = crossed.count
        crossed.insert(string)
        return before < Self.stringsPerStrum && crossed.count == Self.stringsPerStrum
    }
}

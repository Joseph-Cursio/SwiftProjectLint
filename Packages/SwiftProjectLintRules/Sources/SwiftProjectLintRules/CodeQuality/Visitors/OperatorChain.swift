/// A run of binary operators written without parentheses, such as the `+` and `&` of `x + 7 & ~7`.
///
/// Operator `index` sits between operands `index` and `index + 1`.
struct OperatorChain {

    let operators: [String]

    /// One operator and the operands it ends up covering.
    struct Group {
        let operatorIndex: Int
        let operands: ClosedRange<Int>
    }

    /// The groups `reader` forms that `other` would not, in source order.
    ///
    /// These are exactly the groups that need parentheses for both to read the chain as `reader`
    /// does, so the list is empty when the two already agree.
    ///
    /// An operator covers everything up to the nearest looser one on each side. On the right an
    /// equal one stops it too, because the operators here associate to the left. Whichever of
    /// those two neighbors binds tighter takes the group as its operand.
    func groups(readBy reader: OperatorRanking, unclearTo other: OperatorRanking) -> [Group] {
        guard Set(operators).count > 1 else { return [] }
        let levels = operators.map(reader.level(of:))
        return operators.indices.compactMap { index in
            let left = levels[..<index].lastIndex { $0 < levels[index] }
            let right = levels[(index + 1)...].firstIndex { $0 <= levels[index] }
            let isClear: Bool
            if let left, right.map({ levels[left] >= levels[$0] }) ?? true {
                isClear = other.groups(operators[index], after: operators[left])
            } else if let right {
                isClear = other.groups(operators[index], before: operators[right])
            } else {
                return nil
            }
            guard isClear == false else { return nil }
            let first = left.map { $0 + 1 } ?? 0
            return Group(operatorIndex: index, operands: first...(right ?? operators.count))
        }
    }

    /// The chain written out with `operands` in place and each of `groups` in parentheses.
    func spelled(with operands: [String], parenthesizing groups: [Group] = []) -> String {
        var pieces = operands
        for group in groups {
            pieces[group.operands.lowerBound] = "(" + pieces[group.operands.lowerBound]
            pieces[group.operands.upperBound] += ")"
        }
        return zip(operators, pieces.dropFirst()).reduce(pieces[0]) { text, next in
            "\(text) \(next.0) \(next.1)"
        }
    }
}

import Foundation

// Rating values and keys, copied from RawCull (`RatingFilter`, `RatingDisplay`,
// `ImageReviewRatingAction`, `ImageReviewKeyboardPolicy`) and kept identical
// in meaning:
//
//   nil  unrated (no record)
//   -1   reject      (X)
//    0   keeper      (P, 0)
//   2…5  stars       (1 and 2 both give 2 stars; 1 is never stored)

public enum RatingAction: Equatable, Sendable {
    case reject
    case keeper
    case stars(Int)
    /// Not in RawCull's keyboard policy; lets the test app clear a rating.
    case clear

    /// The value stored in the rating store; nil clears it.
    public var value: Int? {
        switch self {
        case .reject: -1
        case .keeper: 0
        case let .stars(value): value
        case .clear: nil
        }
    }
}

public enum RatingKeyPolicy {
    /// RawCull's `ImageReviewKeyboardPolicy`, rating keys only, plus
    /// Delete/Backspace to clear.
    public static func action(for characters: String) -> RatingAction? {
        switch characters {
        case "x", "X": .reject
        case "p", "P", "0": .keeper
        case "1", "2": .stars(2)
        case "3", "t", "T": .stars(3)
        case "4": .stars(4)
        case "5": .stars(5)
        case "\u{7F}", "\u{08}": .clear
        default: nil
        }
    }
}

public enum RatingDisplay: Equatable, Sendable {
    case unrated
    case rejected
    case keeper
    case stars(Int)

    public init(rating: Int?) {
        switch rating {
        case -1: self = .rejected
        case 0: self = .keeper
        case let value? where (2 ... 5).contains(value): self = .stars(value)
        default: self = .unrated
        }
    }

    public var label: String {
        switch self {
        case .unrated: ""
        case .rejected: "Rejected"
        case .keeper: "Keeper"
        case let .stars(count): String(repeating: "★", count: count)
        }
    }
}

/// RawCull's `RatingFilter`.
public enum RatingFilter: Hashable, Sendable {
    case all
    case rejected
    case keepers
    case stars(Int)

    public func includes(_ rating: Int?) -> Bool {
        switch self {
        case .all: true
        case .rejected: rating == -1
        case .keepers: rating == 0
        case let .stars(count): rating == count
        }
    }
}

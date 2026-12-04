import Foundation
import XMPSidecarKit

/// Translates between RawCull's rating values and XMP ratings. This is the
/// code planned for `RawCull/Model/XMP/XMPExchangeAdapter.swift`; it is tested
/// here first.
///
/// | RawCull        | xmp:Rating export | xmp:Rating import | RawCull |
/// | -------------- | ----------------- | ----------------- | ------- |
/// | nil (unrated)  | 0 if cleared (1)  | 0 or missing      | nil     |
/// | -1 reject      | -1                | -1                | -1      |
/// | 0 keeper       | 1                 | 1                 | 0       |
/// | 2…5            | same              | 2…5               | same    |
///
/// (1) Written only when the file was rated at the last exchange and the
/// rating was then cleared in RawCull. Otherwise nil means no decision and
/// nothing is written.
public enum XMPExchangeAdapter {
    public static func xmpRating(fromRawCull rating: Int?) -> XMPRating? {
        switch rating {
        case nil: nil
        case 0: XMPRating(1)
        case let value?: XMPRating(value)
        }
    }

    public static func rawCullRating(fromXMP rating: XMPRating?) -> Int? {
        switch rating?.value {
        case nil, 0: nil
        case 1: 0
        case let value?: value
        }
    }

    /// The items to plan for, in catalog order.
    public static func items(fileNames: [String], ratings: [String: Int]) -> [XMPExchangeItem] {
        fileNames.map { XMPExchangeItem(fileName: $0, appRating: xmpRating(fromRawCull: ratings[$0])) }
    }

    /// The rating states to store from apply results, in the form of RawCull's
    /// `applyRatingStates`: a value sets the rating, nil clears it.
    public static func ratingStates(from results: [XMPApplyResult]) -> [String: Int?] {
        var states: [String: Int?] = [:]
        for result in results {
            if case let .importValue(rating) = result.outcome {
                states[result.fileName] = .some(rawCullRating(fromXMP: rating))
            }
        }
        return states
    }

    /// The whole import step the host performs after `apply`: store the
    /// imported values, then record them in the exchange state.
    @discardableResult
    public static func storeImported(
        _ results: [XMPApplyResult],
        plan: XMPExchangePlan,
        store: RatingStore,
        engine: XMPExchangeEngine,
    ) async throws -> [String: Int?] {
        let states = ratingStates(from: results)
        guard !states.isEmpty else { return states }
        try store.applyRatingStates(states, in: plan.folder)
        try await engine.recordImported(results, in: plan)
        return states
    }
}

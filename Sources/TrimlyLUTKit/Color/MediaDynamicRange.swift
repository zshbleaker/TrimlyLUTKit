//
//  MediaDynamicRange.swift
//  TrimlyLUTKit
//
//  SDR, HLG or PQ: the one word a source and a table's output share.
//

import CoreGraphics
import CoreImage

/// The dynamic range of a source, or the encoding a LUT writes.
///
/// The raw values and the `Codable` form ("sdr", "hlg", "pq") are stable, so
/// they can be stored.
public nonisolated enum MediaDynamicRange: String, Codable, CaseIterable, Sendable, Equatable {
    /// Rec. 709 or another standard-range encoding. Camera log counts as SDR:
    /// it has no HDR transfer function.
    case sdr
    /// BT.2100 HLG.
    case hlg
    /// BT.2100 PQ (SMPTE ST 2084).
    case pq
}

nonisolated extension MediaDynamicRange {
    /// How far above SDR reference white this range's peak sits, for
    /// `CIToneMapHeadroom`'s `inputSourceHeadroom`.
    ///
    /// Measured by decoding an 8-bit ramp into linear extended sRGB: a
    /// full-scale HLG code reads 4.926 (1000 nits over the 203 nit reference)
    /// and a full-scale PQ code reads 49.261. The filter accepts at most 8, so
    /// PQ is pinned there; content brighter than about 1600 nits still rolls
    /// off at the top rather than being carried through exactly.
    ///
    /// This has to be passed explicitly. Left at its default the filter clips
    /// everything above 1.0 to white: a ramp whose top two steps decode to 2.60
    /// and 4.93 comes back as 1.0 and 1.0, so every highlight in the frame turns
    /// into the same flat white.
    var toneMapSourceHeadroom: Float {
        switch self {
        case .sdr: return 1
        case .hlg: return 4.926
        case .pq: return 8
        }
    }

    /// The dynamic range a bitmap's colour space encodes: `.hlg` or `.pq` for
    /// a space with a BT.2100 transfer function, `.sdr` for everything else,
    /// extended-range spaces and `nil` included.
    public static func classify(colorSpace: CGColorSpace?) -> MediaDynamicRange {
        // Both transfer functions have several tagged variants
        // (`itur_2100_HLG`, `displayP3_HLG`, …), so the name is searched
        // rather than every space listed.
        guard let colorSpace, CGColorSpaceUsesITUR_2100TF(colorSpace) else { return .sdr }
        let name = (colorSpace.name as String?) ?? ""
        if name.contains("HLG") { return .hlg }
        if name.contains("PQ") { return .pq }
        return .sdr
    }

    /// Compresses an image of this range into SDR: the tone map a grade applies
    /// before an SDR table. `image` must still carry its HDR values.
    ///
    /// Highlights keep their separation up to eight times SDR white, the most
    /// Core Image takes. That covers all of HLG, and PQ to about 1600 nits.
    ///
    /// - Throws: ``LUTError/filterUnavailable``.
    public func toneMappedToSDR(_ image: CIImage) throws -> CIImage {
        guard let filter = CIFilter(name: "CIToneMapHeadroom") else {
            throw LUTError.filterUnavailable
        }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(toneMapSourceHeadroom, forKey: "inputSourceHeadroom")
        filter.setValue(Float(1.0), forKey: "inputTargetHeadroom")
        guard let output = filter.outputImage else {
            throw LUTError.filterUnavailable
        }
        return output
    }
}

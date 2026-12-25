//
//  MediaDynamicRange.swift
//  TrimlyLUTKit
//
//  SDR, HLG or PQ: the one word a source and a table's output share.
//

import TrimlyMediaKit
import CoreGraphics
import CoreImage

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

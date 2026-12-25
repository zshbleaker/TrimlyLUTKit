//
//  LUTColorPlan.swift
//  TrimlyLUTKit
//
//  How a render treats one source: whether it is tone-mapped first, which code
//  values the table reads and writes, and how the result is tagged. Decided
//  once per source and read by everything after it, so that a still, a preview
//  and an export cannot disagree.
//

import TrimlyMediaKit
import AVFoundation
@preconcurrency import CoreFoundation
import CoreGraphics
import CoreVideo
import Foundation

/// What a table expects to be fed.
public nonisolated enum LUTInput: Sendable, Equatable {
    /// The source's own code values: a table for ordinary, display-referred
    /// pictures, or one about which nothing is known.
    case automatic
    /// Camera log, as a manufacturer's log-to-display table expects it.
    ///
    /// This only says how to read footage that does not say what it is. With
    /// BT.2020 primaries and no transfer function a source is otherwise taken
    /// for HLG and tone-mapped before an SDR table; with this it is looked up
    /// in the codes that were recorded.
    ///
    /// It does *not* convert a picture into log, and it does not override a
    /// source that is tagged HLG or PQ: that is HDR in fact, and is treated as
    /// with ``automatic``.
    case cameraLog
}

/// How one source is graded with one table, or rendered without one.
///
/// - An HDR source feeding an SDR table is tone-mapped first and looked up in
///   Rec. 709.
/// - Otherwise the table is looked up in the source's own encoding.
/// - The table's output is always read in the encoding it is declared to write.
///
/// Everything that needs to know what comes out (a video composition, a still,
/// an encoder's settings) reads it here. ``ungraded(source:)`` is the plan of a
/// render without a table, which keeps the source's encoding.
public nonisolated struct LUTColorPlan: Equatable, Sendable {
    /// Whether the source is tone-mapped to SDR before the lookup. A frame that
    /// arrives already tone-mapped is not tone-mapped again.
    public let toneMapToSDR: Bool

    /// The source this plan renders. Its range sets how much headroom the
    /// tone-mapping step has to compress; its bit depth sets the output's.
    let source: VideoColorInfo

    /// CGColorSpace name for the table's *input* domain.
    let cubeInputSpaceName: CFString

    /// The name of the colour space the table's output values are read in:
    /// `CGColorSpace.coreMedia709`, `.itur_2100_HLG` or `.itur_2100_PQ`. For an
    /// ungraded plan, the source's.
    public let cubeOutputSpaceName: CFString

    /// The dynamic range of the output.
    public let outputRange: MediaDynamicRange

    /// True when no table re-grades the pixels, so the output is the source's
    /// own colour and is tagged as such.
    public let preservesSourceColor: Bool

    /// The plan for grading `source` with a table.
    ///
    /// - Parameters:
    ///   - source: the source, as ``VideoColorInfo/load(from:)-(AVAsset)`` or
    ///     ``VideoColorInfo/asDecoded(in:)`` describes it.
    ///   - input: what the table expects to be fed.
    ///   - output: the encoding the table writes. A `.cube` file does not say;
    ///     a wrong value here gives wrong brightness.
    public init(source: VideoColorInfo, input: LUTInput, output: MediaDynamicRange) {
        // BT.2020 with no transfer tag is classified HLG so it stays 10-bit
        // BT.2020, but that is a guess about the encoding, and a camera that
        // tags log footage this way would have it tone-mapped before a log→709
        // table. A log table reads it for what it then is: un-tagged codes, the
        // way an Apple Log clip (`.sdr`) is read. Measured: such frames are
        // decoded as plain SDR anyway, and `asDecoded` / `asDelivered` already
        // narrow them, so only plans built from the track would tone-map. A
        // *tagged* HLG / PQ source keeps its tone map: a log LUT on it is
        // misapplied, and a Rec. 709 composition hands the handler such a frame
        // already tone-mapped by the framework, so stills must do the same.
        let readRange: MediaDynamicRange =
            input == .cameraLog && source.rangeIsInferred ? .sdr : source.range
        self.source = source
        preservesSourceColor = false
        outputRange = output
        toneMapToSDR = readRange != .sdr && output == .sdr
        cubeInputSpaceName = Self.spaceName(for: toneMapToSDR ? .sdr : readRange)
        cubeOutputSpaceName = Self.spaceName(for: output)
    }

    private init(preserving source: VideoColorInfo) {
        self.source = source
        preservesSourceColor = true
        outputRange = source.range
        toneMapToSDR = false
        cubeInputSpaceName = Self.spaceName(for: source.range)
        cubeOutputSpaceName = Self.spaceName(for: source.range)
    }

    /// The plan for a render without a table, such as a crop or a rotation.
    /// Output colour, tags and bit depth are the source's.
    public static func ungraded(source: VideoColorInfo) -> LUTColorPlan {
        LUTColorPlan(preserving: source)
    }

    /// The space whose code values a table of `range` reads and writes.
    ///
    /// SDR is Rec. 709 *as CoreMedia decodes it* (`kCGColorSpaceCoreMedia709`):
    /// that is the space a Rec. 709-tagged frame arrives in, as a decoded still
    /// and as a composition handler's `sourceImage`, and a P3 source reaches a
    /// Rec. 709 composition's handler in it too. Encoding into it gives the
    /// table the codes the camera recorded, which is what a vendor log→709 LUT
    /// is defined on. sRGB here fed mid-gray in at 0.547 instead of 0.502 (its
    /// curve is not the inverse of the one the frame was decoded with), and
    /// `kCGColorSpaceITUR_709` is no better at 0.571. Output uses the same
    /// space, so a Rec. 709 LUT's codes land unchanged in a Rec. 709-tagged
    /// movie.
    private static func spaceName(for range: MediaDynamicRange) -> CFString {
        switch range {
        case .sdr: return CGColorSpace.coreMedia709
        case .hlg: return CGColorSpace.itur_2100_HLG
        case .pq: return CGColorSpace.itur_2100_PQ
        }
    }

    /// The source's own dynamic range.
    var sourceRange: MediaDynamicRange { source.range }

    /// The space the table reads a frame delivered in `colorSpace` from.
    ///
    /// ``cubeInputSpaceName`` is right for every *tagged* SDR source: a
    /// Rec. 709 composition hands its handler such frames in CoreMedia709, and
    /// encoding a still into it gives the codes that handler sees. A source
    /// with **no transfer function** is different: the decoder falls back to
    /// sRGB for it, so its recorded codes are its sRGB codes, and CoreMedia709
    /// read a recorded 0.502 as 0.459, about 9 % dark going into every log LUT.
    ///
    /// Measured on macOS 27 (gray ProRes, buffer-tagged), the space a frame
    /// arrives in as a still that keeps the source's range / in a Rec. 709
    /// composition's handler:
    ///
    /// | primaries / transfer / matrix | still            | handler       |
    /// |-------------------------------|------------------|---------------|
    /// | 709 / 709 / 709               | CoreMedia709     | CoreMedia709  |
    /// | 709 / – / 709, – / – / 709    | CoreMedia709     | CoreMedia709  |
    /// | P3 or 2020 / 709 / any        | unnamed ICC      | CoreMedia709  |
    /// | 709 / sRGB or γ2.2 / 709      | unnamed ICC      | CoreMedia709 (converted) |
    /// | – / – / –                     | unnamed ICC      | CoreMedia709  |
    /// | **P3 or 2020 / – / any**      | **sRGB**         | **sRGB**      |
    ///
    /// So only the named sRGB space is followed. Following *any* frame space
    /// would read a P3 still in P3 while the video path is handed 709, and the
    /// still and the export would grade differently. An HDR read or a tone map
    /// encodes a working-space image the plan itself defined, so neither
    /// follows the frame.
    func cubeInputSpaceName(forFrameIn colorSpace: CGColorSpace?) -> CFString {
        guard !toneMapToSDR,
              cubeInputSpaceName == CGColorSpace.coreMedia709,
              let name = colorSpace?.name,
              name == CGColorSpace.sRGB
        else { return cubeInputSpaceName }
        return CGColorSpace.sRGB
    }

    /// This plan for one frame as it was actually delivered: when the frame
    /// has already been tone-mapped to SDR, the plan's own tone map is dropped
    /// instead of applied a second time. See ``VideoColorInfo/asDelivered(in:)``.
    func asDelivered(in colorSpace: CGColorSpace?) -> LUTColorPlan {
        guard toneMapToSDR, !preservesSourceColor else { return self }
        let delivered = source.asDelivered(in: colorSpace)
        // Narrowed to SDR, the source has no inferred range left, so the input
        // no longer matters.
        return delivered.isHDR ? self : LUTColorPlan(source: delivered, input: .automatic, output: outputRange)
    }
}

// MARK: - The output

extension LUTColorPlan {
    /// Whether the output is HDR.
    public var isHDROutput: Bool { outputRange != .sdr }

    /// Whether HDR values occur anywhere in the render, in its output or before
    /// a tone map. Such a render needs half-float precision throughout.
    public var involvesHDR: Bool { isHDROutput || toneMapToSDR }

    /// The output's colour tags, for `AVVideoColorPropertiesKey` or a video
    /// composition.
    ///
    /// A graded output gets the encoding its table is declared to write:
    /// Rec. 709, or BT.2020 with HLG or PQ. An ungraded one gets the source's
    /// own (``VideoColorInfo/avColorProperties``), where `nil` means to set
    /// nothing and leave the frames' tags alone.
    public var colorProperties: [String: String]? {
        if preservesSourceColor { return source.avColorProperties }
        return VideoColorInfo.colorProperties(for: outputRange)
    }

    /// Whether the output needs more than 8 bits: HDR output, or a deeper
    /// source that was not tone-mapped. A log-to-709 grade stretches a flat
    /// 10-bit image back to full contrast, which is exactly where an 8-bit
    /// output bands.
    public var isHighBitDepthOutput: Bool {
        isHDROutput || (source.isHighBitDepth && !toneMapToSDR)
    }

    /// A pixel format for reading the composition's frames and handing them to
    /// an encoder: 10-bit 4:2:0 video range, or 32-bit BGRA for 8 bits.
    public var pixelFormat: OSType {
        isHighBitDepthOutput
            ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            : kCVPixelFormatType_32BGRA
    }
}

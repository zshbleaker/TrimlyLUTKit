//
//  LUTColorPlanTests.swift
//  TrimlyLUTKitTests
//
//  Every (source, table output) pair, and the cases where the source's tags
//  are not the whole truth. An SDR table's spaces are `CoreMedia709`, the space
//  Rec. 709 frames are delivered in, not sRGB (see `CodeValueTests`).
//

import TrimlyMediaKit
import AVFoundation
import CoreGraphics
import CoreMedia
import CoreVideo
import Testing
@testable import TrimlyLUTKit

@Suite("Colour plans")
struct LUTColorPlanTests {
    @Test func omittedStillSourceHasNoTaggedTransfer() throws {
        #expect(LUT.gridDimensions == 2...128)
        for name in [CGColorSpace.sRGB, CGColorSpace.itur_2100_HLG, CGColorSpace.itur_2100_PQ] {
            let space = try #require(CGColorSpace(name: name))
            let source = VideoColorInfo(colorSpace: space)
            #expect(!LUTColorPlan(source: source, input: .cameraLog, output: .sdr).toneMapToSDR)
        }
        for source in [hlgSource(), pqSource()] {
            #expect(LUTColorPlan(source: source, input: .cameraLog, output: .sdr).toneMapToSDR)
        }
    }

    private func sdrSource() -> VideoColorInfo {
        VideoColorInfo(range: .sdr, primaries: nil, transferFunction: nil, yCbCrMatrix: nil)
    }

    private func hlgSource() -> VideoColorInfo {
        VideoColorInfo(range: .hlg, primaries: AVVideoColorPrimaries_ITU_R_2020 as String,
                       transferFunction: AVVideoTransferFunction_ITU_R_2100_HLG,
                       yCbCrMatrix: AVVideoYCbCrMatrix_ITU_R_2020 as String)
    }

    private func pqSource() -> VideoColorInfo {
        VideoColorInfo(range: .pq, primaries: AVVideoColorPrimaries_ITU_R_2020 as String,
                       transferFunction: AVVideoTransferFunction_SMPTE_ST_2084_PQ,
                       yCbCrMatrix: AVVideoYCbCrMatrix_ITU_R_2020 as String)
    }

    // MARK: - SDR source

    @Test func sdr_sdrLUT() {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .sdr)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.cubeInputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.outputRange == .sdr)
        #expect(plan.isHDROutput == false)
        #expect(plan.involvesHDR == false)
        #expect(plan.pixelFormat == kCVPixelFormatType_32BGRA)
        #expect(plan.colorProperties?[AVVideoTransferFunctionKey] == AVVideoTransferFunction_ITU_R_709_2)
    }

    @Test func sdr_hlgLUT() {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .hlg)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.cubeInputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.itur_2100_HLG)
        #expect(plan.outputRange == .hlg)
        #expect(plan.isHDROutput == true)
        #expect(plan.pixelFormat == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
        #expect(plan.colorProperties?[AVVideoTransferFunctionKey] == AVVideoTransferFunction_ITU_R_2100_HLG)
    }

    @Test func sdr_pqLUT() {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .pq)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.cubeInputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.itur_2100_PQ)
        #expect(plan.outputRange == .pq)
        #expect(plan.isHDROutput == true)
        #expect(plan.colorProperties?[AVVideoTransferFunctionKey] == AVVideoTransferFunction_SMPTE_ST_2084_PQ)
    }

    // MARK: - HLG source

    @Test func hlg_sdrLUT() {
        let plan = LUTColorPlan(source: hlgSource(), input: .automatic, output: .sdr)
        #expect(plan.toneMapToSDR == true)
        #expect(plan.cubeInputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.outputRange == .sdr)
        #expect(plan.isHDROutput == false)
        #expect(plan.involvesHDR == true) // toneMap means HDR is involved
        #expect(plan.pixelFormat == kCVPixelFormatType_32BGRA)
    }

    @Test func hlg_hlgLUT() {
        let plan = LUTColorPlan(source: hlgSource(), input: .automatic, output: .hlg)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.cubeInputSpaceName == CGColorSpace.itur_2100_HLG)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.itur_2100_HLG)
        #expect(plan.outputRange == .hlg)
        #expect(plan.isHDROutput == true)
        #expect(plan.pixelFormat == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
    }

    @Test func hlg_pqLUT() {
        let plan = LUTColorPlan(source: hlgSource(), input: .automatic, output: .pq)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.cubeInputSpaceName == CGColorSpace.itur_2100_HLG)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.itur_2100_PQ)
        #expect(plan.outputRange == .pq)
        #expect(plan.isHDROutput == true)
    }

    // MARK: - PQ source

    @Test func pq_sdrLUT() {
        let plan = LUTColorPlan(source: pqSource(), input: .automatic, output: .sdr)
        #expect(plan.toneMapToSDR == true)
        #expect(plan.cubeInputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.outputRange == .sdr)
        #expect(plan.isHDROutput == false)
        #expect(plan.involvesHDR == true)
    }

    @Test func pq_hlgLUT() {
        let plan = LUTColorPlan(source: pqSource(), input: .automatic, output: .hlg)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.cubeInputSpaceName == CGColorSpace.itur_2100_PQ)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.itur_2100_HLG)
        #expect(plan.outputRange == .hlg)
        #expect(plan.isHDROutput == true)
    }

    @Test func pq_pqLUT() {
        let plan = LUTColorPlan(source: pqSource(), input: .automatic, output: .pq)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.cubeInputSpaceName == CGColorSpace.itur_2100_PQ)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.itur_2100_PQ)
        #expect(plan.outputRange == .pq)
        #expect(plan.isHDROutput == true)
        #expect(plan.pixelFormat == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
    }

    // MARK: - Color properties content

    @Test func colorProperties_sdr_has709Keys() throws {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .sdr)
        let props = try #require(plan.colorProperties)
        #expect(props[AVVideoColorPrimariesKey] == AVVideoColorPrimaries_ITU_R_709_2)
        #expect(props[AVVideoTransferFunctionKey] == AVVideoTransferFunction_ITU_R_709_2)
        #expect(props[AVVideoYCbCrMatrixKey] == AVVideoYCbCrMatrix_ITU_R_709_2)
    }

    @Test func colorProperties_hlg_has2020Keys() throws {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .hlg)
        let props = try #require(plan.colorProperties)
        #expect(props[AVVideoColorPrimariesKey] == AVVideoColorPrimaries_ITU_R_2020 as String)
        #expect(props[AVVideoTransferFunctionKey] == AVVideoTransferFunction_ITU_R_2100_HLG)
        #expect(props[AVVideoYCbCrMatrixKey] == AVVideoYCbCrMatrix_ITU_R_2020 as String)
    }

    @Test func colorProperties_pq_hasPQKeys() throws {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .pq)
        let props = try #require(plan.colorProperties)
        #expect(props[AVVideoColorPrimariesKey] == AVVideoColorPrimaries_ITU_R_2020 as String)
        #expect(props[AVVideoTransferFunctionKey] == AVVideoTransferFunction_SMPTE_ST_2084_PQ)
        #expect(props[AVVideoYCbCrMatrixKey] == AVVideoYCbCrMatrix_ITU_R_2020 as String)
    }

    // MARK: - Output bit depth follows the source

    /// A log→Rec. 709 grade of a 10-bit Apple Log clip is exactly where 8-bit
    /// output bands: the table stretches a flat log image back to full contrast.
    /// The graded output is Rec. 709 — but it keeps the source's bit depth.
    @Test func tenBitLogSource_sdrLUT_rendersTenBit() {
        let log = VideoColorInfo.classify(extensions: [
            kCVImageBufferLogTransferFunctionKey as String: kCVImageBufferLogTransferFunction_AppleLog as String,
            kCVImageBufferColorPrimariesKey as String: kCVImageBufferColorPrimaries_ITU_R_2020 as String,
        ])
        let plan = LUTColorPlan(source: log, input: .automatic, output: .sdr)
        #expect(plan.outputRange == .sdr)
        #expect(plan.pixelFormat == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
        #expect(plan.colorProperties?[AVVideoTransferFunctionKey] == AVVideoTransferFunction_ITU_R_709_2)
    }

    @Test func eightBitSDRSource_sdrLUT_staysEightBit() {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .sdr)
        #expect(plan.pixelFormat == kCVPixelFormatType_32BGRA)
    }

    // MARK: - No table keeps the source

    /// A render without a table must not be planned as SDR → SDR: that tags
    /// Rec. 709, a colour conversion of any P3 / SMPTE-C source.
    @Test func ungraded_keepsSourceTagsAndDepth() {
        let p3 = VideoColorInfo(
            range: .sdr,
            primaries: AVVideoColorPrimaries_P3_D65,
            transferFunction: AVVideoTransferFunction_ITU_R_709_2,
            yCbCrMatrix: AVVideoYCbCrMatrix_ITU_R_709_2,
            bitsPerComponent: 10
        )
        let plan = LUTColorPlan.ungraded(source: p3)
        #expect(plan.preservesSourceColor)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.outputRange == .sdr)
        #expect(plan.colorProperties?[AVVideoColorPrimariesKey] == AVVideoColorPrimaries_P3_D65)
        #expect(plan.pixelFormat == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
    }

    @Test func ungraded_logSourceSetsNoTags() {
        let log = VideoColorInfo.classify(extensions: [
            kCVImageBufferLogTransferFunctionKey as String: kCVImageBufferLogTransferFunction_AppleLog as String,
            kCVImageBufferColorPrimariesKey as String: kCVImageBufferColorPrimaries_ITU_R_2020 as String,
        ])
        #expect(LUTColorPlan.ungraded(source: log).colorProperties == nil)
    }

    @Test func ungraded_hdrSourceStaysHDR() {
        let plan = LUTColorPlan.ungraded(source: hlgSource())
        #expect(plan.isHDROutput)
        #expect(plan.colorProperties?[AVVideoTransferFunctionKey] == AVVideoTransferFunction_ITU_R_2100_HLG)
    }

    @Test func gradedPlan_neverPreservesSource() {
        #expect(LUTColorPlan(source: sdrSource(), input: .automatic, output: .sdr).preservesSourceColor == false)
    }

    // MARK: - Camera log input

    /// BT.2020 primaries with no transfer tag and no log key: `classify` reads
    /// it as HLG, which is right for keeping an untagged HDR capture at 10-bit
    /// BT.2020. But log footage tagged this way must not be tone-mapped before
    /// a log→709 table, whose input is by definition the camera's log codes.
    private func untaggedWideGamutSource() -> VideoColorInfo {
        VideoColorInfo.classify(extensions: [
            kCVImageBufferColorPrimariesKey as String: kCVImageBufferColorPrimaries_ITU_R_2020 as String,
            kCVImageBufferYCbCrMatrixKey as String: kCVImageBufferYCbCrMatrix_ITU_R_2020 as String,
        ], codecType: kCMVideoCodecType_AppleProRes422)
    }

    @Test func untaggedWideGamut_cameraLog_isNeverToneMapped() {
        let source = untaggedWideGamutSource()
        #expect(source.range == .hlg)
        let plan = LUTColorPlan(source: source, input: .cameraLog, output: .sdr)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.involvesHDR == false)
        #expect(plan.cubeInputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.outputRange == .sdr)
        // A log grade of a 10-bit source stays 10-bit, as for Apple Log.
        #expect(plan.pixelFormat == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
    }

    @Test func untaggedWideGamut_cameraLogToHLG_readsTheLogCodes() {
        let plan = LUTColorPlan(source: untaggedWideGamutSource(), input: .cameraLog, output: .hlg)
        #expect(plan.toneMapToSDR == false)
        #expect(plan.cubeInputSpaceName == CGColorSpace.coreMedia709)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.itur_2100_HLG)
    }

    /// A table about which nothing is known may expect display-referred input,
    /// so it keeps the tone map.
    @Test func untaggedWideGamut_automatic_isToneMapped() {
        #expect(LUTColorPlan(source: untaggedWideGamutSource(), input: .automatic, output: .sdr).toneMapToSDR)
    }

    /// A *tagged* HLG / PQ source is HDR in fact, not by inference, so a log
    /// table on it is misapplied rather than the clip mislabelled. It keeps the
    /// tone map: a Rec. 709 composition delivers such a frame to the handler
    /// already tone-mapped by the framework, and stills must agree with video.
    @Test func taggedHDR_cameraLog_keepsTheToneMap() {
        #expect(LUTColorPlan(source: hlgSource(), input: .cameraLog, output: .sdr).toneMapToSDR)
        #expect(LUTColorPlan(source: pqSource(), input: .cameraLog, output: .sdr).toneMapToSDR)
    }

    // MARK: - The frame's own space

    /// Only a transfer-untagged source arrives as named sRGB; the table must
    /// read those codes back in sRGB to see what was recorded.
    @Test func sdrPlan_frameDecodedAsSRGB_cubeReadsSRGB() {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .sdr)
        #expect(plan.cubeInputSpaceName(forFrameIn: CGColorSpace(name: CGColorSpace.sRGB))
                == CGColorSpace.sRGB)
        #expect(LUTColorPlan(source: sdrSource(), input: .automatic, output: .hlg)
            .cubeInputSpaceName(forFrameIn: CGColorSpace(name: CGColorSpace.sRGB)) == CGColorSpace.sRGB)
    }

    /// Tagged sources arrive in CoreMedia709 (handler) or their own ICC space
    /// (a P3 still). Following the latter would read P3 codes in stills while
    /// the 709 composition hands the video path 709 ones.
    @Test func sdrPlan_taggedFrame_keepsCoreMedia709() {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .sdr)
        for name in [CGColorSpace.coreMedia709, CGColorSpace.displayP3, CGColorSpace.itur_709] {
            #expect(plan.cubeInputSpaceName(forFrameIn: CGColorSpace(name: name)) == CGColorSpace.coreMedia709,
                    "\(name)")
        }
    }

    @Test func sdrPlan_unknownFrameSpace_keepsCoreMedia709() {
        let plan = LUTColorPlan(source: sdrSource(), input: .automatic, output: .sdr)
        #expect(plan.cubeInputSpaceName(forFrameIn: nil) == CGColorSpace.coreMedia709)
    }

    /// An HDR read and a tone-mapped one encode a working-space image the
    /// plan itself defined; the frame's space is not theirs to follow.
    @Test func hdrOrToneMappedPlan_ignoresTheFrameSpace() {
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)
        #expect(LUTColorPlan(source: hlgSource(), input: .automatic, output: .hlg)
            .cubeInputSpaceName(forFrameIn: sRGB) == CGColorSpace.itur_2100_HLG)
        #expect(LUTColorPlan(source: hlgSource(), input: .automatic, output: .sdr)
            .cubeInputSpaceName(forFrameIn: sRGB) == CGColorSpace.coreMedia709)
    }

    /// A frame that arrives in SDR has been tone-mapped already.
    @Test func plan_dropsItsToneMapOnlyForAnAlreadySDRFrame() {
        let toneMapping = LUTColorPlan(source: hlgSource(), input: .automatic, output: .sdr)
        let sdrSpace = CGColorSpace(name: CGColorSpace.sRGB)
        let hlgSpace = CGColorSpace(name: CGColorSpace.itur_2100_HLG)
        let pqSpace = CGColorSpace(name: CGColorSpace.itur_2100_PQ)
        let extended = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)

        #expect(toneMapping.asDelivered(in: sdrSpace).toneMapToSDR == false)
        #expect(toneMapping.asDelivered(in: nil).toneMapToSDR == false)
        #expect(toneMapping.asDelivered(in: hlgSpace) == toneMapping)
        #expect(toneMapping.asDelivered(in: extended) == toneMapping)

        // An HDR→HDR plan is left alone even when the framework re-encoded the
        // frame into the other transfer: the table's input is the recording's.
        let crossHDR = LUTColorPlan(source: hlgSource(), input: .automatic, output: .pq)
        #expect(crossHDR.asDelivered(in: pqSpace) == crossHDR)
        #expect(crossHDR.asDelivered(in: sdrSpace) == crossHDR)
    }
}

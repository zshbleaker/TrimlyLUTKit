import CoreImage
import TrimlyMediaKit

/// The shared media context configured for grading.
public typealias LUTRenderContext = MediaRenderContext

nonisolated extension MediaRenderContext {
    /// The context a plan's stills and video frames are rendered with: linear
    /// working space, half float, and the plan's output space.
    ///
    /// - Parameter memoryTarget: see
    ///   ``context(working:format:output:memoryTarget:)``.
    public static func context(for plan: LUTColorPlan, memoryTarget: Int? = nil) -> CIContext {
        context(working: linearWorkingSpace, format: .RGBAh, output: plan.stillColorSpace, memoryTarget: memoryTarget)
    }
}

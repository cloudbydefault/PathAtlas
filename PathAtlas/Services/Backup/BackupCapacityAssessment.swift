import Foundation

enum BackupCapacityStatus: Equatable, Sendable {
    case sufficient
    case insufficient
    case uncertain
    case unknown
}

struct BackupCapacityAssessment: Equatable, Sendable {
    var availableBytes: Int64?
    var bytesToCopy: Int64
    var safetyMarginBytes: Int64
    var requiredBytes: Int64
    var status: BackupCapacityStatus
    var message: String
}

enum BackupCapacityAssessmentService: Sendable {
    /// Does not assume the destination is larger than the source — uses transfer size + margin only.
    static func assess(bytesToCopy: Int64, destination: URL) -> BackupCapacityAssessment {
        let margin = max(Int64(Double(bytesToCopy) * 0.05), 256_000_000)
        let required = bytesToCopy + margin
        let available = BackupCopyEngine.availableCapacity(at: destination)

        let formatter = ByteCountFormatter()
        formatter.countStyle = .file

        guard let available else {
            return BackupCapacityAssessment(
                availableBytes: nil,
                bytesToCopy: bytesToCopy,
                safetyMarginBytes: margin,
                requiredBytes: required,
                status: .unknown,
                message: "Available space on the destination could not be determined. Verify free space before starting."
            )
        }

        if available < required {
            return BackupCapacityAssessment(
                availableBytes: available,
                bytesToCopy: bytesToCopy,
                safetyMarginBytes: margin,
                requiredBytes: required,
                status: .insufficient,
                message: "May need about \(formatter.string(fromByteCount: required)) including a safety margin, but only \(formatter.string(fromByteCount: available)) is available."
            )
        }

        if available < required + margin {
            return BackupCapacityAssessment(
                availableBytes: available,
                bytesToCopy: bytesToCopy,
                safetyMarginBytes: margin,
                requiredBytes: required,
                status: .uncertain,
                message: "Space looks tight after copy and versioning overhead. Consider freeing \(formatter.string(fromByteCount: margin)) more."
            )
        }

        return BackupCapacityAssessment(
            availableBytes: available,
            bytesToCopy: bytesToCopy,
            safetyMarginBytes: margin,
            requiredBytes: required,
            status: .sufficient,
            message: "About \(formatter.string(fromByteCount: required)) recommended for this update (including margin)."
        )
    }
}
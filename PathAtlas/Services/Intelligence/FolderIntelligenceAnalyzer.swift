import Foundation

struct FolderIntelligenceAnalysisContext: Sendable {
    let rootID: UUID
    let node: IndexedNodeRow
    let indexBuildToken: String
    let extensionBreakdown: [(ext: String, fileCount: Int, logicalBytes: Int64)]
    let directChildren: [(name: String, kind: IndexedNodeKind)]
    let manifestHits: [IndexedNodeRow]
}

enum FolderIntelligenceAnalyzer {
    static func analyze(_ context: FolderIntelligenceAnalysisContext) -> FolderIntelligenceReport {
        let node = context.node
        let totalFiles = max(node.subtreeFileCount, 1)
        let extMap = Dictionary(uniqueKeysWithValues: context.extensionBreakdown.map { ($0.ext, $0) })

        var scores: [FolderPurposeCategory: (score: Int, reasons: [String])] = [:]
        func add(_ category: FolderPurposeCategory, points: Int, reason: String) {
            var entry = scores[category] ?? (0, [])
            entry.score += points
            entry.reasons.append(reason)
            scores[category] = entry
        }

        var verifiedFacts: [String] = [
            "Indexed folder “\(node.name)” at \(node.absolutePath).",
            "\(node.subtreeFileCount) file(s) and \(node.subtreeDirectoryCount) folder(s) in the indexed subtree (\(ByteFormatting.string(for: node.subtreeLogicalSize)) logical size)."
        ]
        if node.directChildCount == 0, node.subtreeFileCount == 0 {
            verifiedFacts.append("The folder has no indexed children (empty directory).")
        }

        let childNames = Set(context.directChildren.map(\.name))
        let lowerChildNames = Set(childNames.map { $0.lowercased() })

        for hit in context.manifestHits {
            verifiedFacts.append("Contains manifest or marker file “\(hit.name)” at \(hit.relativePath).")
        }

        for child in context.directChildren where child.kind == .package {
            verifiedFacts.append("Contains package “\(child.name)” as an immediate child.")
            add(.swiftXcodeProject, points: 3, reason: "Xcode/Swift package “\(child.name)” present.")
            add(.softwareDevelopment, points: 2, reason: "Developer package bundle present.")
        }

        for name in childNames {
            if FolderIntelligenceManifests.pythonChildFolders.contains(where: { name.lowercased() == $0 || name.lowercased().hasSuffix($0) }) {
                add(.pythonProject, points: 4, reason: "Python environment or cache folder “\(name)”.")
            }
            if FolderIntelligenceManifests.nodeChildFolders.contains(name) {
                add(.nodeJavaScriptProject, points: 4, reason: "Node.js layout folder “\(name)”.")
            }
            if FolderIntelligenceManifests.swiftChildFolders.contains(name) {
                add(.swiftXcodeProject, points: 3, reason: "Swift project folder “\(name)”.")
            }
            if FolderIntelligenceManifests.powershellChildFolders.contains(name) {
                add(.powershellModules, points: 3, reason: "PowerShell layout folder “\(name)”.")
            }
        }

        for hit in context.manifestHits {
            let n = hit.name
            if FolderIntelligenceManifests.pythonMarkers.contains(n) {
                add(.pythonProject, points: 6, reason: "Python manifest “\(n)”.")
                add(.softwareDevelopment, points: 2, reason: "Python project manifest.")
            }
            if FolderIntelligenceManifests.nodeMarkers.contains(n) {
                add(.nodeJavaScriptProject, points: 6, reason: "Node/JavaScript manifest “\(n)”.")
                add(.softwareDevelopment, points: 2, reason: "JavaScript project manifest.")
            }
            if FolderIntelligenceManifests.swiftMarkers.contains(n) {
                add(.swiftXcodeProject, points: 6, reason: "Swift/Xcode manifest “\(n)”.")
                add(.softwareDevelopment, points: 2, reason: "Swift project manifest.")
            }
            if FolderIntelligenceManifests.powershellMarkers.contains(n) {
                add(.powershellModules, points: 5, reason: "PowerShell module manifest “\(n)”.")
            }
            if FolderIntelligenceManifests.videoProjectMarkers.contains(n) || n.hasSuffix(".fcpxml") {
                add(.videoMediaProject, points: 6, reason: "Video project file “\(n)”.")
            }
        }

        func extensionShare(_ extensions: Set<String>) -> Double {
            let count = extensions.reduce(0) { partial, ext in
                partial + (extMap[ext]?.fileCount ?? (extMap[".\(ext)"]?.fileCount ?? 0))
            }
            return Double(count) / Double(totalFiles)
        }

        func extensionBytes(_ extensions: Set<String>) -> Int64 {
            extensions.reduce(0) { partial, ext in
                partial + (extMap[ext]?.logicalBytes ?? extMap[".\(ext)"]?.logicalBytes ?? 0)
            }
        }

        let psShare = extensionShare(FolderIntelligenceManifests.powershellExtensions)
        if psShare >= 0.35 {
            add(.powershellModules, points: 5, reason: String(format: "PowerShell scripts are %.0f%% of indexed files.", psShare * 100))
        } else if psShare >= 0.15 {
            add(.powershellModules, points: 2, reason: "Notable PowerShell script count in subtree.")
        }

        let pyShare = extensionShare(FolderIntelligenceManifests.pythonExtensions)
        if pyShare >= 0.25 {
            add(.pythonProject, points: 4, reason: String(format: "Python sources are %.0f%% of files.", pyShare * 100))
        }

        let jsShare = extensionShare(FolderIntelligenceManifests.jsExtensions)
        if jsShare >= 0.25 {
            add(.nodeJavaScriptProject, points: 4, reason: String(format: "JavaScript/TypeScript files are %.0f%% of files.", jsShare * 100))
        }

        let swiftShare = extensionShare(FolderIntelligenceManifests.swiftExtensions)
        if swiftShare >= 0.2 {
            add(.swiftXcodeProject, points: 4, reason: String(format: "Swift/Objective-C sources are %.0f%% of files.", swiftShare * 100))
        }

        let photoShare = extensionShare(FolderIntelligenceManifests.photoExtensions)
        if photoShare >= 0.55 {
            add(.photoCollection, points: 6, reason: String(format: "Photos/images are %.0f%% of files.", photoShare * 100))
        } else if photoShare >= 0.3 {
            add(.photoCollection, points: 3, reason: "Significant image file presence.")
        }

        let videoShare = extensionShare(FolderIntelligenceManifests.videoExtensions)
        if videoShare >= 0.4 {
            add(.videoMediaProject, points: 5, reason: String(format: "Video files are %.0f%% of files.", videoShare * 100))
        }

        let docShare = extensionShare(FolderIntelligenceManifests.documentExtensions)
        if docShare >= 0.45 {
            add(.documentCollection, points: 5, reason: String(format: "Documents are %.0f%% of files.", docShare * 100))
        }

        let archShare = extensionShare(FolderIntelligenceManifests.archiveExtensions)
        if archShare >= 0.4 {
            add(.archivesBackups, points: 5, reason: String(format: "Archive/backup files are %.0f%% of files.", archShare * 100))
        }

        if lowerChildNames.contains("resources") || lowerChildNames.contains("assets.xcassets") {
            add(.applicationResources, points: 3, reason: "Application resource folders detected.")
        }

        let sortedScores = scores.map { FolderCategoryScore(category: $0.key, score: $0.value.score, rationale: $0.value.reasons.joined(separator: " ")) }
            .filter { $0.score > 0 }
            .sorted { $0.score > $1.score }

        var uncertaintyNotes: [String] = []
        var primary: FolderPurposeCategory = .unknown
        var secondary: [FolderPurposeCategory] = []

        if node.directChildCount == 0, node.subtreeFileCount == 0 {
            primary = .unknown
            uncertaintyNotes.append("Empty folders have no content signatures; purpose cannot be inferred.")
        } else if sortedScores.isEmpty {
            primary = .unknown
            uncertaintyNotes.append("No category rules matched strongly enough; listing extension distribution only.")
        } else {
            primary = sortedScores[0].category
            if sortedScores.count >= 2 {
                let lead = sortedScores[0].score - sortedScores[1].score
                if lead <= 2 && sortedScores[1].score >= 4 {
                    primary = .mixedPurpose
                    secondary = sortedScores.prefix(3).map(\.category)
                    uncertaintyNotes.append("Multiple categories scored similarly; this folder appears mixed-purpose.")
                } else {
                    secondary = Array(sortedScores.dropFirst().prefix(2).filter { $0.score >= 3 }.map(\.category))
                }
            }
            if sortedScores[0].score < 3 {
                primary = .unknown
                uncertaintyNotes.append("Top category score is weak; treat purpose as uncertain.")
            }
        }

        let confidence = confidenceLevel(primary: sortedScores.first?.score ?? 0, runnerUp: sortedScores.dropFirst().first?.score ?? 0, isEmpty: node.subtreeFileCount == 0 && node.directChildCount == 0)

        let highlights = context.extensionBreakdown.prefix(12).map {
            ExtensionHighlightRow(ext: $0.ext, fileCount: $0.fileCount, logicalBytes: $0.logicalBytes)
        }

        var technologies: [String] = []
        if sortedScores.contains(where: { $0.category == .pythonProject }) { technologies.append("Python") }
        if sortedScores.contains(where: { $0.category == .nodeJavaScriptProject }) { technologies.append("JavaScript / Node.js") }
        if sortedScores.contains(where: { $0.category == .swiftXcodeProject }) { technologies.append("Swift / Xcode") }
        if sortedScores.contains(where: { $0.category == .powershellModules }) { technologies.append("PowerShell") }

        let notable = buildNotableEvidence(context: context, sortedScores: sortedScores)

        let inferred = inferredPurposeLine(primary: primary, technologies: technologies)
        let explanation = explanationParagraph(
            name: node.name,
            primary: primary,
            sortedScores: sortedScores,
            technologies: technologies,
            confidence: confidence
        )

        return FolderIntelligenceReport(
            rootID: context.rootID,
            nodeID: node.id,
            folderName: node.name,
            absolutePath: node.absolutePath,
            indexBuildToken: context.indexBuildToken,
            analyzedAt: Date(),
            verifiedFacts: verifiedFacts,
            primaryCategory: primary,
            secondaryCategories: secondary,
            categoryScores: sortedScores,
            inferredPurpose: inferred,
            explanation: explanation,
            uncertaintyNotes: uncertaintyNotes,
            confidence: confidence,
            extensionHighlights: Array(highlights),
            notablePaths: notable,
            technologies: technologies
        )
    }

    private static func confidenceLevel(primary: Int, runnerUp: Int, isEmpty: Bool) -> IntelligenceConfidence {
        if isEmpty { return .insufficient }
        if primary >= 8, primary - runnerUp >= 4 { return .high }
        if primary >= 5, primary - runnerUp >= 2 { return .moderate }
        if primary >= 3 { return .low }
        return .insufficient
    }

    private static func inferredPurposeLine(primary: FolderPurposeCategory, technologies: [String]) -> String {
        switch primary {
        case .softwareDevelopment: "Likely a software development workspace."
        case .pythonProject: "Likely a Python project or environment."
        case .powershellModules: "Likely PowerShell modules and automation scripts."
        case .swiftXcodeProject: "Likely a Swift or Xcode project."
        case .nodeJavaScriptProject: "Likely a JavaScript or Node.js project."
        case .photoCollection: "Likely a photo or image collection."
        case .videoMediaProject: "Likely video media or an editing project."
        case .documentCollection: "Likely a document collection."
        case .archivesBackups: "Likely archives or backups."
        case .applicationResources: "Likely application resources or dependencies."
        case .mixedPurpose: "Likely mixed-purpose content."
        case .unknown: "Purpose unclear from indexed metadata alone."
        }
    }

    private static func explanationParagraph(
        name: String,
        primary: FolderPurposeCategory,
        sortedScores: [FolderCategoryScore],
        technologies: [String],
        confidence: IntelligenceConfidence
    ) -> String {
        var parts: [String] = []
        parts.append("This directory “\(name)” is classified as \(primary.displayName.lowercased()) based on indexed filenames, extensions, and folder layout (confidence: \(confidence.displayName.lowercased())).")
        if !technologies.isEmpty {
            parts.append("Detected technologies: \(technologies.joined(separator: ", ")).")
        }
        if let top = sortedScores.first {
            parts.append("Strongest signals: \(top.rationale)")
        }
        parts.append("Conclusions below separate verified index facts from heuristic inferences.")
        return parts.joined(separator: " ")
    }

    private static func buildNotableEvidence(
        context: FolderIntelligenceAnalysisContext,
        sortedScores: [FolderCategoryScore]
    ) -> [FolderIntelligenceEvidence] {
        var items: [FolderIntelligenceEvidence] = []
        for hit in context.manifestHits.prefix(8) {
            items.append(FolderIntelligenceEvidence(
                kind: "Manifest",
                detail: hit.relativePath,
                nodeID: hit.id,
                rootID: context.rootID
            ))
        }
        for child in context.directChildren.prefix(6) where child.kind == .directory || child.kind == .package {
            items.append(FolderIntelligenceEvidence(
                kind: "Child folder",
                detail: child.name,
                nodeID: nil,
                rootID: context.rootID
            ))
        }
        if items.isEmpty, let score = sortedScores.first {
            items.append(FolderIntelligenceEvidence(
                kind: "Heuristic",
                detail: score.rationale,
                nodeID: context.node.id,
                rootID: context.rootID
            ))
        }
        return items
    }
}

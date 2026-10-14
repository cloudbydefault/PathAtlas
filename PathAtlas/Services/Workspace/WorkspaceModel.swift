import Foundation
import Observation
import os

@MainActor
@Observable
final class WorkspaceModel {
    private(set) var roots: [WorkspaceRootState] = []
    var selectedRootID: UUID?
    var selectedSection: AppSection = .overview
    var inspectorPresented: Bool = true
    private(set) var workspaceStats: WorkspaceAggregateStats = WorkspaceAggregateStats()
    var explorer = ExplorerNavigationState()
    private(set) var selectedIndexedNode: IndexedNodeRow?
    private(set) var indexReadyRootIDs: Set<UUID> = []
    private(set) var folderIntelligencePhase: FolderIntelligencePhase = .idle
    private(set) var folderIntelligenceReport: FolderIntelligenceReport?
    private(set) var deepScanPhase: DeepScanPhase = .idle
    private(set) var deepScanReport: DeepScanReport?
    var intelligenceScanMode: IntelligenceScanMode {
        deepScanReport != nil ? .deep : .quick
    }
    private(set) var aiAvailability: AIModelAvailability = .checking
    private(set) var aiExplainPhase: AIGenerationPhase = .idle
    private(set) var aiAskPhase: AIGenerationPhase = .idle
    private(set) var aiExplanation: ValidatedFolderAIInterpretation?
    private(set) var aiAnswer: ValidatedFolderAIAnswer?
    var comparisonSideA = ComparisonSideSelection()
    var comparisonSideB = ComparisonSideSelection()
    private(set) var comparisonPhase: ComparisonPhase = .idle
    private(set) var comparisonResult: DirectoryComparisonResult?
    private(set) var comparisonProgressMessage: String = ""

    private let persistence = WorkspacePersistence()
    private let bookmarks = SecurityScopedBookmarkService()
    private let indexStore = IndexStore()
    private let indexBuilder = IndexBuildScanner()
    private let logger = Logger(subsystem: "com.pathatlas.app", category: "workspace")

    private var scanTasks: [UUID: Task<Void, Never>] = [:]
    private var intelligenceTask: Task<Void, Never>?
    private var deepScanTask: Task<Void, Never>?
    private var aiExplainTask: Task<Void, Never>?
    private var aiAskTask: Task<Void, Never>?
    private var comparisonTask: Task<Void, Never>?
    private var intelligenceTargetNodeID: Int64?
    private var intelligenceTargetRootID: UUID?
    private var aiContextKey: String?
    private var accessedURLs: [UUID: URL] = [:]
    private var rootNodeIDs: [UUID: Int64] = [:]

    init() {
        Task { await loadPersistedWorkspace() }
    }

    var selectedRoot: WorkspaceRootState? {
        guard let selectedRootID else { return nil }
        return roots.first { $0.id == selectedRootID }
    }

    var explorerRootID: UUID? {
        explorer.focusedRootID ?? selectedRootID ?? roots.first?.id
    }

    // MARK: - User actions

    func addURLsFromOpenPanel(_ urls: [URL]) {
        for url in urls {
            addURL(url)
        }
    }

    func addURL(_ url: URL) {
        do {
            let bookmarkData = try bookmarks.createBookmark(for: url)
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            let displayName = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
            let record = WorkspaceRootRecord(
                displayName: displayName,
                bookmarkData: bookmarkData,
                isFileRoot: !isDirectory
            )
            appendRoot(record)
        } catch {
            logger.error("Failed to add URL: \(error.localizedDescription, privacy: .public)")
        }
    }

    func removeRoot(id: UUID) {
        cancelScan(for: id)
        if let url = accessedURLs[id] {
            bookmarks.stopAccess(for: url)
            accessedURLs[id] = nil
        }
        Task {
            try? await indexStore.removeIndex(for: id)
        }
        roots.removeAll { $0.id == id }
        indexReadyRootIDs.remove(id)
        rootNodeIDs[id] = nil
        if selectedRootID == id {
            selectedRootID = roots.first?.id
        }
        if explorer.focusedRootID == id {
            explorer.focusedRootID = roots.first?.id
        }
        persist()
        refreshOverlapWarnings()
        Task { await refreshWorkspaceAggregates() }
    }

    func selectRoot(_ id: UUID?) {
        selectedRootID = id
        explorer.focusedRootID = id
    }

    func rescanSelectedRoot() {
        guard let selectedRootID else { return }
        rescanRoot(selectedRootID)
    }

    func rescanRoot(_ id: UUID) {
        indexReadyRootIDs.remove(id)
        startScan(for: id, forceRebuild: true)
    }

    func cancelScanForSelectedRoot() {
        guard let selectedRootID else { return }
        cancelScan(for: selectedRootID)
    }

    func cancelScan(for id: UUID) {
        scanTasks[id]?.cancel()
        scanTasks[id] = nil
        updateRoot(id) { state in
            if state.scanPhase.isActive {
                state.scanPhase = .cancelled
            }
        }
    }

    func refreshWorkspaceAggregates() async {
        do {
            workspaceStats = try await WorkspaceAggregateCalculator.compute(roots: roots, indexStore: indexStore)
        } catch {
            logger.error("Aggregate refresh failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Explorer

    func setExplorerSort(_ order: ExplorerSortOrder) {
        explorer.sortOrder = order
    }

    func updateExplorerSearch(_ query: String) {
        explorer.searchQuery = query
        explorer.isSearching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard explorer.isSearching, let rootID = explorerRootID else {
            explorer.searchResults = []
            return
        }
        Task {
            await runExplorerSearch(rootID: rootID, query: query)
        }
    }

    private func runExplorerSearch(rootID: UUID, query: String) async {
        do {
            let db = try await indexStore.database(for: rootID)
            let results = try await db.search(query: query)
            explorer.searchResults = results
        } catch {
            logger.error("Search failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func selectIndexedNode(
        _ node: IndexedNodeRow?,
        pushHistory: Bool = false,
        revealInOutline: Bool = true
    ) {
        if pushHistory, let current = selectedIndexedNode {
            let target = ExplorerNavigationTarget(rootID: current.rootID, nodeID: current.id)
            if explorer.backStack.last != target {
                explorer.backStack.append(target)
                explorer.forwardStack.removeAll()
            }
        }

        selectedIndexedNode = node
        explorer.selectedNodeID = node?.id
        if let node {
            selectedRootID = node.rootID
            explorer.focusedRootID = node.rootID
        }

        if revealInOutline, let node {
            explorer.pendingOutlineReveal = ExplorerNavigationTarget(rootID: node.rootID, nodeID: node.id)
        }
        persistExplorerSelection()
        refreshFolderIntelligenceAnalysis()
    }

    func recordExplorerNavigation(to node: IndexedNodeRow, pushHistory: Bool) {
        selectIndexedNode(node, pushHistory: pushHistory, revealInOutline: false)
        explorer.pendingOutlineReveal = ExplorerNavigationTarget(rootID: node.rootID, nodeID: node.id)
        persistExplorerSelection()
    }

    func navigateToNode(id: Int64, rootID: UUID, pushHistory: Bool = true) async {
        do {
            let db = try await indexStore.database(for: rootID)
            guard let node = try await db.node(id: id) else { return }

            if pushHistory, let current = selectedIndexedNode {
                let currentTarget = ExplorerNavigationTarget(rootID: current.rootID, nodeID: current.id)
                if currentTarget.rootID != rootID || currentTarget.nodeID != id {
                    explorer.backStack.append(currentTarget)
                    explorer.forwardStack.removeAll()
                }
            }

            selectedSection = .explorer
            explorer.focusedRootID = rootID
            selectedRootID = rootID
            explorer.isSearching = false
            explorer.searchQuery = ""
            explorer.extensionFilter = nil

            let chain = try await db.ancestorChain(of: id)
            let expandIDs = IndexNavigationPlanner.expansionAncestorIDs(in: chain, targetID: id)
            for ancestorID in expandIDs {
                explorer.expandedNodeIDs.insert(ancestorID)
            }
            if node.kind == .directory || node.kind == .package {
                explorer.expandedNodeIDs.insert(node.id)
            }

            selectedIndexedNode = node
            explorer.selectedNodeID = node.id
            explorer.pendingOutlineReveal = ExplorerNavigationTarget(rootID: rootID, nodeID: id)
            persistExplorerSelection()
        } catch {
            logger.error("Navigation failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func navigateToIndexedFolder(_ folder: LargestFolderRow) async {
        await navigateToNode(id: folder.id, rootID: folder.rootID)
    }

    func explorerGoBack() async {
        guard let target = explorer.backStack.popLast() else { return }
        if let current = selectedIndexedNode {
            explorer.forwardStack.append(ExplorerNavigationTarget(rootID: current.rootID, nodeID: current.id))
        }
        await navigateToNode(id: target.nodeID, rootID: target.rootID, pushHistory: false)
    }

    func explorerGoForward() async {
        guard let target = explorer.forwardStack.popLast() else { return }
        if let current = selectedIndexedNode {
            explorer.backStack.append(ExplorerNavigationTarget(rootID: current.rootID, nodeID: current.id))
        }
        await navigateToNode(id: target.nodeID, rootID: target.rootID, pushHistory: false)
    }

    var folderIntelligenceTargetKey: String {
        guard let target = folderIntelligenceAnalysisTarget else { return "none" }
        return "\(target.rootID.uuidString)-\(target.nodeID)"
    }

    var folderIntelligenceAnalysisTarget: (rootID: UUID, nodeID: Int64)? {
        if let node = selectedIndexedNode {
            if node.kind == .directory || node.kind == .package {
                return (node.rootID, node.id)
            }
            if let parentID = node.parentID {
                return (node.rootID, parentID)
            }
        }
        if let rootID = selectedRootID ?? roots.first?.id,
           let nodeID = rootNodeIDs[rootID] {
            return (rootID, nodeID)
        }
        return nil
    }

    func refreshFolderIntelligenceAnalysis(forceRefresh: Bool = false) {
        intelligenceTask?.cancel()

        guard let target = folderIntelligenceAnalysisTarget else {
            folderIntelligencePhase = roots.isEmpty ? .noSelection : .noSelection
            folderIntelligenceReport = nil
            resetDeepScanIfTargetChanged(rootID: nil, nodeID: nil)
            return
        }

        resetDeepScanIfTargetChanged(rootID: target.rootID, nodeID: target.nodeID)

        guard let root = roots.first(where: { $0.id == target.rootID }) else {
            folderIntelligencePhase = .folderUnavailable
            return
        }

        if root.availability != .available {
            folderIntelligencePhase = .folderUnavailable
            return
        }

        if !indexReadyRootIDs.contains(target.rootID) {
            folderIntelligencePhase = .indexNotReady
            return
        }

        folderIntelligencePhase = .analyzing
        let rootID = target.rootID
        let nodeID = target.nodeID

        intelligenceTask = Task { [weak self] in
            guard let self else { return }
            do {
                let db = try await indexStore.database(for: rootID)
                await loadDeepScanCacheIfAvailable(rootID: rootID, nodeID: nodeID, database: db)
                let report = try await FolderIntelligenceService.shared.analyze(
                    rootID: rootID,
                    nodeID: nodeID,
                    database: db,
                    forceRefresh: forceRefresh
                )
                guard !Task.isCancelled else { return }
                applyIntelligenceReport(report)
            } catch is CancellationError {
                return
            } catch FolderIntelligenceServiceError.nodeNotFound {
                folderIntelligencePhase = .folderUnavailable
            } catch {
                folderIntelligencePhase = .failed(message: error.localizedDescription)
            }
        }
    }

    func startDeepScan(enableOCR: Bool) {
        deepScanTask?.cancel()
        guard let target = folderIntelligenceAnalysisTarget else { return }
        guard indexReadyRootIDs.contains(target.rootID) else { return }
        guard let root = roots.first(where: { $0.id == target.rootID }), root.availability == .available else { return }

        let options = DeepScanOptions(enableOCR: enableOCR)
        deepScanPhase = .running(DeepScanProgress())
        let rootID = target.rootID
        let nodeID = target.nodeID

        deepScanTask = Task { [weak self] in
            guard let self else { return }
            do {
                let db = try await indexStore.database(for: rootID)
                let report = try await DeepScanService.shared.runDeepScan(
                    rootID: rootID,
                    folderNodeID: nodeID,
                    database: db,
                    options: options
                ) { progress in
                    Task { @MainActor in
                        self.deepScanPhase = .running(progress)
                    }
                }
                guard !Task.isCancelled else {
                    deepScanPhase = .cancelled
                    return
                }
                deepScanReport = report
                deepScanPhase = report.wasCancelled ? .cancelled : .completed
                if let quick = try? await FolderIntelligenceService.shared.analyze(
                    rootID: rootID,
                    nodeID: nodeID,
                    database: db,
                    forceRefresh: false
                ) {
                    applyIntelligenceReport(quick)
                }
            } catch is CancellationError {
                deepScanPhase = .cancelled
            } catch {
                deepScanPhase = .failed(message: error.localizedDescription)
            }
        }
    }

    func cancelDeepScan() {
        deepScanTask?.cancel()
        deepScanTask = nil
        if case .running = deepScanPhase {
            deepScanPhase = .cancelled
        }
    }

    func clearDeepScanResults() {
        guard let target = folderIntelligenceAnalysisTarget else { return }
        deepScanReport = nil
        deepScanPhase = .idle
        Task {
            try? await DeepScanService.shared.clearCachedScan(rootID: target.rootID, folderNodeID: target.nodeID)
            refreshFolderIntelligenceAnalysis(forceRefresh: false)
        }
    }

    private func applyIntelligenceReport(_ quick: FolderIntelligenceReport) {
        if let deep = deepScanReport,
           deep.rootID == quick.rootID,
           deep.folderNodeID == quick.nodeID,
           deep.indexBuildToken == quick.indexBuildToken {
            folderIntelligenceReport = IntelligenceEnrichment.merge(quick: quick, deep: deep)
        } else {
            folderIntelligenceReport = quick
        }
        if folderIntelligenceReport?.primaryCategory == .unknown {
            folderIntelligencePhase = .unknownClassification
        } else {
            folderIntelligencePhase = .complete
        }
    }

    private func resetDeepScanIfTargetChanged(rootID: UUID?, nodeID: Int64?) {
        if intelligenceTargetRootID != rootID || intelligenceTargetNodeID != nodeID {
            deepScanReport = nil
            deepScanPhase = .idle
            deepScanTask?.cancel()
            deepScanTask = nil
            clearAIResultsForContextChange()
        }
        intelligenceTargetRootID = rootID
        intelligenceTargetNodeID = nodeID
    }

    private func clearAIResultsForContextChange() {
        aiExplainTask?.cancel()
        aiAskTask?.cancel()
        aiExplainTask = nil
        aiAskTask = nil
        aiExplanation = nil
        aiAnswer = nil
        aiContextKey = nil
        aiExplainPhase = .idle
        aiAskPhase = .idle
    }

    private func loadDeepScanCacheIfAvailable(rootID: UUID, nodeID: Int64, database: SQLiteIndexDatabase) async {
        let token = try? await database.indexBuildToken() ?? ""
        if let cached = try? await DeepScanService.shared.loadValidatedCached(
            rootID: rootID,
            folderNodeID: nodeID,
            buildToken: token ?? "",
            database: database
        ) {
            deepScanReport = cached
            deepScanPhase = switch cached.completionStatus {
            case .complete: .completed
            case .partial: .completed
            case .cancelled: .cancelled
            case .failed: .failed(message: cached.failureMessage ?? "Deep Scan failed")
            }
        }
    }

    func navigateToIntelligenceEvidence(nodeID: Int64, rootID: UUID) async {
        await navigateToNode(id: nodeID, rootID: rootID)
    }

    var aiContextTargetKey: String {
        guard let quick = folderIntelligenceReport else { return "none" }
        let deepToken = deepScanReport?.scanToken ?? "none"
        return "\(quick.rootID.uuidString)-\(quick.nodeID)-\(quick.indexBuildToken)-\(deepToken)"
    }

    func refreshAIModelAvailability() {
        Task {
            let state = await OnDeviceAIService.shared.checkAvailability()
            aiAvailability = state
        }
    }

    func generateAIExplanation() {
        aiExplainTask?.cancel()
        guard let quick = folderIntelligenceReport else { return }
        aiExplainPhase = .preparingEvidence
        let deep = deepScanReport
        let contextKey = aiContextTargetKey
        aiExplainTask = Task { [weak self] in
            guard let self else { return }
            do {
                aiExplainPhase = .generating
                let result = try await OnDeviceAIService.shared.explain(quick: quick, deep: deep)
                guard !Task.isCancelled, contextKey == self.currentAIContextKey() else { return }
                aiExplanation = result
                aiContextKey = contextKey
                aiExplainPhase = .complete
            } catch is CancellationError {
                aiExplainPhase = .cancelled
            } catch {
                aiExplainPhase = .failed(message: error.localizedDescription)
            }
        }
    }

    func askAIQuestion(_ question: String) {
        aiAskTask?.cancel()
        guard let quick = folderIntelligenceReport else { return }
        let contextKey = aiContextTargetKey
        aiAskPhase = .preparingEvidence
        let deep = deepScanReport
        aiAskTask = Task { [weak self] in
            guard let self else { return }
            do {
                aiAskPhase = .generating
                let result = try await OnDeviceAIService.shared.ask(question: question, quick: quick, deep: deep)
                guard !Task.isCancelled, contextKey == self.currentAIContextKey() else { return }
                aiAnswer = result
                aiContextKey = contextKey
                aiAskPhase = .complete
            } catch is CancellationError {
                aiAskPhase = .cancelled
            } catch {
                aiAskPhase = .failed(message: error.localizedDescription)
            }
        }
    }

    func cancelAIExplanation() {
        aiExplainTask?.cancel()
        aiExplainTask = nil
        if aiExplainPhase == .generating || aiExplainPhase == .preparingEvidence {
            aiExplainPhase = .cancelled
        }
    }

    func cancelAIQuestion() {
        aiAskTask?.cancel()
        aiAskTask = nil
        if aiAskPhase == .generating || aiAskPhase == .preparingEvidence {
            aiAskPhase = .cancelled
        }
    }

    func cancelAIGeneration() {
        cancelAIExplanation()
        cancelAIQuestion()
    }

    func clearAIResults() {
        cancelAIGeneration()
        aiExplanation = nil
        aiAnswer = nil
        aiContextKey = nil
        aiExplainPhase = .idle
        aiAskPhase = .idle
    }

    private func currentAIContextKey() -> String {
        aiContextTargetKey
    }

    // MARK: - Compare

    var indexedRootsForComparison: [WorkspaceRootState] {
        roots.filter { indexReadyRootIDs.contains($0.id) && $0.scanPhase == .completed }
    }

    func setComparisonSideAFromExplorer() {
        applyExplorerSelection(to: &comparisonSideA)
    }

    func setComparisonSideBFromExplorer() {
        applyExplorerSelection(to: &comparisonSideB)
    }

    private func applyExplorerSelection(to side: inout ComparisonSideSelection) {
        guard let node = selectedIndexedNode,
              node.kind == .directory || node.kind == .package else { return }
        side.rootID = node.rootID
        side.nodeID = node.id
        side.folderLabel = node.relativePath.isEmpty ? node.name : node.relativePath
    }

    func runDirectoryComparison() {
        comparisonTask?.cancel()
        comparisonResult = nil
        comparisonPhase = .running(progress: 0, message: "Preparing…")
        comparisonProgressMessage = "Preparing…"

        comparisonTask = Task { [weak self] in
            guard let self else { return }
            await self.executeDirectoryComparison()
        }
    }

    func cancelDirectoryComparison() {
        comparisonTask?.cancel()
        comparisonTask = nil
        Task { await DirectoryComparisonService.shared.cancelActiveComparison() }
        if case .running = comparisonPhase {
            comparisonPhase = .cancelled
        }
    }

    func comparisonRevealInFinder(side: ComparisonTableSide, row: ComparisonRow) {
        let reference: ComparisonNodeReference?
        switch side {
        case .a: reference = row.sideA
        case .b: reference = row.sideB
        }
        guard let reference else { return }
        FinderRevealService.reveal(path: reference.absolutePath)
    }

    func comparisonOpenInExplorer(side: ComparisonTableSide, row: ComparisonRow) async {
        let reference: ComparisonNodeReference?
        switch side {
        case .a: reference = row.sideA
        case .b: reference = row.sideB
        }
        guard let reference else { return }
        await navigateToNode(id: reference.nodeID, rootID: reference.rootID)
    }

    private func executeDirectoryComparison() async {
        do {
            guard let sideA = try await buildComparisonSide(from: comparisonSideA, label: "A"),
                  let sideB = try await buildComparisonSide(from: comparisonSideB, label: "B") else {
                comparisonPhase = .failed(message: "Select an indexed folder for both Side A and Side B.")
                return
            }

            let request = DirectoryComparisonRequest(sideA: sideA, sideB: sideB)
            let result = try await DirectoryComparisonService.shared.compare(
                request: request,
                indexStore: indexStore
            ) { progress, message in
                Task { @MainActor in
                    self.comparisonPhase = .running(progress: progress, message: message)
                    self.comparisonProgressMessage = message
                }
            }
            comparisonResult = result
            comparisonPhase = .complete
            comparisonProgressMessage = ""
        } catch is CancellationError {
            comparisonPhase = .cancelled
            comparisonProgressMessage = ""
        } catch {
            comparisonPhase = .failed(message: error.localizedDescription)
            comparisonProgressMessage = ""
        }
        comparisonTask = nil
    }

    private func buildComparisonSide(from selection: ComparisonSideSelection, label: String) async throws -> DirectoryComparisonSide? {
        guard let rootID = selection.rootID, let nodeID = selection.nodeID else { return nil }
        guard let root = roots.first(where: { $0.id == rootID }) else {
            throw DirectoryComparisonError.missingIndex("Side \(label)")
        }
        let db = try await indexStore.database(for: rootID)
        guard let node = try await db.node(id: nodeID) else {
            throw DirectoryComparisonError.sideNotReady(selection.folderLabel.isEmpty ? root.record.displayName : selection.folderLabel)
        }
        guard node.kind == .directory || node.kind == .package else {
            throw DirectoryComparisonError.sideNotReady("Side \(label) must be a folder")
        }
        let token = try await db.indexBuildToken()
        let indexComplete = indexReadyRootIDs.contains(rootID) && root.scanPhase == .completed
        let folderName = selection.folderLabel.isEmpty
            ? (node.relativePath.isEmpty ? root.record.displayName : node.relativePath)
            : selection.folderLabel
        return DirectoryComparisonSide(
            rootID: rootID,
            nodeID: nodeID,
            rootDisplayName: root.record.displayName,
            folderDisplayName: folderName,
            anchorRelativePath: node.relativePath,
            indexBuildToken: token,
            scanPhaseSummary: root.scanPhase.displayName,
            availabilitySummary: root.availability.displayName,
            indexIsComplete: indexComplete
        )
    }

    func searchComparisonFolders(rootID: UUID, query: String) async -> [IndexedNodeRow] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let db = try await indexStore.database(for: rootID)
            if trimmed.isEmpty {
                guard let rootNodeID = try await db.rootNodeID(),
                      let rootNode = try await db.node(id: rootNodeID) else { return [] }
                return [rootNode]
            }
            let hits = try await db.search(query: trimmed, limit: 40)
            return hits.filter { $0.kind == .directory || $0.kind == .package }
        } catch {
            return []
        }
    }

    func openExtensionInExplorer(extension ext: String, scope: ExtensionFilterScope) {
        selectedSection = .explorer
        explorer.extensionFilter = ext
        explorer.extensionFilterScope = scope
        explorer.searchQuery = ""
        explorer.isSearching = false
        switch scope {
        case .root(let id):
            explorer.focusedRootID = id
            selectedRootID = id
        case .workspace:
            break
        }
    }

    func children(for nodeID: Int64, rootID: UUID) async -> [IndexedNodeRow] {
        do {
            let db = try await indexStore.database(for: rootID)
            return try await db.children(of: nodeID, sort: explorer.sortOrder)
        } catch {
            logger.error("Child fetch failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    func rootIndexNodeID(for rootID: UUID) async -> Int64? {
        if let cached = rootNodeIDs[rootID] { return cached }
        do {
            let db = try await indexStore.database(for: rootID)
            let id = try await db.rootNodeID()
            if let id { rootNodeIDs[rootID] = id }
            return id
        } catch {
            return nil
        }
    }

    func indexedNode(id: Int64, rootID: UUID) async -> IndexedNodeRow? {
        do {
            let db = try await indexStore.database(for: rootID)
            return try await db.node(id: id)
        } catch {
            return nil
        }
    }

    func extensionAggregates(for rootID: UUID?) async -> [ExtensionAggregateRow] {
        guard let rootID else { return workspaceStats.extensionDistribution }
        do {
            let db = try await indexStore.database(for: rootID)
            return try await db.extensionAggregates()
        } catch {
            logger.error("Extension aggregate failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    func breadcrumbChain(for nodeID: Int64, rootID: UUID) async -> [IndexedNodeRow] {
        do {
            let db = try await indexStore.database(for: rootID)
            return try await db.ancestorChain(of: nodeID)
        } catch {
            return []
        }
    }

    func filesForExtension(_ ext: String, rootID: UUID) async -> [IndexedNodeRow] {
        do {
            let db = try await indexStore.database(for: rootID)
            return try await db.files(withExtension: ext)
        } catch {
            return []
        }
    }

    func filesForExtensionWorkspaceWide(_ ext: String) async -> [IndexedNodeRow] {
        var merged: [IndexedNodeRow] = []
        var seenPaths = Set<String>()
        let rootPaths: [(id: UUID, path: String)] = roots.compactMap { root in
            guard indexReadyRootIDs.contains(root.id), let path = root.resolvedPath else { return nil }
            return (root.id, PathUtilities.normalizedPath(path))
        }

        for root in roots where indexReadyRootIDs.contains(root.id) {
            let files = await filesForExtension(ext, rootID: root.id)
            for file in files {
                let path = PathUtilities.normalizedPath(file.absolutePath)
                guard let owner = IndexNavigationPlanner.rootID(forAbsolutePath: path, roots: rootPaths),
                      owner == root.id else { continue }
                if seenPaths.insert(path).inserted {
                    merged.append(file)
                }
            }
        }
        return merged.sorted { $0.logicalSize > $1.logicalSize }
    }

    // MARK: - Persistence

    func loadPersistedWorkspace() async {
        do {
            let snapshot = try persistence.load()
            roots = []
            for record in snapshot.roots {
                appendRoot(record, shouldPersist: false, startScanImmediately: false)
            }
            persist()
            refreshOverlapWarnings()
            for root in roots where root.availability == .available {
                await attachExistingIndexIfAvailable(for: root.id)
            }
            await refreshWorkspaceAggregates()
            restoreExplorerSelection(from: snapshot.explorerSelection)
        } catch {
            logger.error("Load failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func persist() {
        let snapshot = WorkspaceSnapshot(
            roots: roots.map(\.record),
            explorerSelection: currentExplorerSelection()
        )
        do {
            try persistence.save(snapshot)
        } catch {
            logger.error("Save failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func persistExplorerSelection() {
        persist()
    }

    private func currentExplorerSelection() -> PersistedExplorerSelection {
        PersistedExplorerSelection(
            focusedRootID: explorer.focusedRootID,
            selectedNodeID: explorer.selectedNodeID,
            expandedNodeIDs: Array(explorer.expandedNodeIDs)
        )
    }

    private func restoreExplorerSelection(from persisted: PersistedExplorerSelection?) {
        guard let persisted else { return }
        explorer.focusedRootID = persisted.focusedRootID
        explorer.expandedNodeIDs = Set(persisted.expandedNodeIDs)
        if let selectedNodeID = persisted.selectedNodeID,
           let rootID = persisted.focusedRootID {
            explorer.selectedNodeID = selectedNodeID
            explorer.pendingOutlineReveal = ExplorerNavigationTarget(rootID: rootID, nodeID: selectedNodeID)
            Task {
                let db = try? await indexStore.database(for: rootID)
                if let node = try? await db?.node(id: selectedNodeID) {
                    selectedIndexedNode = node
                    selectedRootID = rootID
                }
            }
        }
    }

    // MARK: - Roots

    private func appendRoot(
        _ record: WorkspaceRootRecord,
        shouldPersist: Bool = true,
        startScanImmediately: Bool = true
    ) {
        if roots.contains(where: { $0.id == record.id }) { return }

        var state = WorkspaceRootState(record: record)
        state = resolveAvailability(for: state)
        roots.append(state)
        if selectedRootID == nil {
            selectedRootID = state.id
        }
        if explorer.focusedRootID == nil {
            explorer.focusedRootID = state.id
        }
        if shouldPersist {
            persist()
        }
        refreshOverlapWarnings()
        if startScanImmediately, state.availability == .available {
            startScan(for: state.id, forceRebuild: false)
        }
    }

    private func resolveAvailability(for state: WorkspaceRootState) -> WorkspaceRootState {
        var updated = state
        do {
            let resolved = try bookmarks.resolveBookmark(state.record.bookmarkData)
            updated.resolvedPath = resolved.path
            accessedURLs[state.id] = resolved.url

            var isDirectory: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDirectory)
            if !exists {
                updated.availability = .missing
            } else if state.record.isFileRoot && isDirectory.boolValue {
                updated.availability = .notDirectory
            } else if !state.record.isFileRoot && !isDirectory.boolValue {
                updated.availability = .notDirectory
            } else if !FileManager.default.isReadableFile(atPath: resolved.path) {
                updated.availability = .accessDenied
            } else {
                updated.availability = .available
            }
        } catch {
            updated.availability = .missing
            updated.lastErrorMessage = error.localizedDescription
        }

        if updated.availability != .available {
            let message = updated.lastErrorMessage ?? updated.availability.displayName
            if !updated.scanPhase.isActive {
                updated.scanPhase = .failed(message: message)
            }
        }
        return updated
    }

    private func updateRoot(_ id: UUID, _ mutate: (inout WorkspaceRootState) -> Void) {
        guard let index = roots.firstIndex(where: { $0.id == id }) else { return }
        mutate(&roots[index])
    }

    private func attachExistingIndexIfAvailable(for rootID: UUID) async {
        guard let root = roots.first(where: { $0.id == rootID }), root.availability == .available else {
            return
        }
        do {
            if try await indexStore.hasPersistedIndex(for: rootID) {
                let db = try await indexStore.database(for: rootID)
                if try await db.indexBuildToken() == nil {
                    try await db.setIndexBuildToken(UUID().uuidString)
                }
                let inventory = try await db.inventorySummary()
                rootNodeIDs[rootID] = try await db.rootNodeID()
                indexReadyRootIDs.insert(rootID)
                updateRoot(rootID) {
                    $0.inventory = inventory
                    $0.scanPhase = .completed
                }
            } else {
                startScan(for: rootID, forceRebuild: true)
            }
        } catch {
            updateRoot(rootID) {
                $0.scanPhase = .failed(message: error.localizedDescription)
                $0.lastErrorMessage = error.localizedDescription
            }
        }
    }

    /// Re-grant access to a root whose bookmark is stale or missing (same root id).
    func reconnectRoot(id: UUID, url: URL) {
        guard let index = roots.firstIndex(where: { $0.id == id }) else { return }
        do {
            let bookmarkData = try bookmarks.createBookmark(for: url)
            let old = roots[index]
            let displayName = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
            let newRecord = WorkspaceRootRecord(
                id: old.record.id,
                displayName: displayName,
                bookmarkData: bookmarkData,
                addedAt: old.record.addedAt,
                isFileRoot: old.record.isFileRoot
            )
            var refreshed = resolveAvailability(for: WorkspaceRootState(record: newRecord))
            refreshed.scanPhase = .idle
            refreshed.lastErrorMessage = nil
            roots[index] = refreshed
            if let path = refreshed.resolvedPath {
                accessedURLs[id] = URL(fileURLWithPath: path)
            }
            persist()
            refreshOverlapWarnings()
            startScan(for: id, forceRebuild: true)
        } catch {
            updateRoot(id) {
                $0.lastErrorMessage = error.localizedDescription
                $0.scanPhase = .failed(message: error.localizedDescription)
            }
        }
    }

    func reconnectRootViaOpenPanel(id: UUID) {
        let urls = FolderPickerService.pickFilesAndFolders()
        guard let url = urls.first else { return }
        reconnectRoot(id: id, url: url)
    }

    // MARK: - Scanning / indexing

    private func startScan(for id: UUID, forceRebuild: Bool) {
        guard let index = roots.firstIndex(where: { $0.id == id }) else { return }
        let root = roots[index]
        guard root.availability == .available else { return }
        guard let url = accessedURLs[id] else { return }

        if !forceRebuild, indexReadyRootIDs.contains(id) {
            return
        }

        cancelScan(for: id)
        updateRoot(id) { state in
            state.scanPhase = .queued
            state.lastErrorMessage = nil
        }

        let rootID = id
        let isFileRoot = root.record.isFileRoot
        let displayName = root.record.displayName

        scanTasks[id] = Task { [weak self] in
            guard let self else { return }
            await self.runIndexBuild(rootID: rootID, url: url, isFileRoot: isFileRoot, displayName: displayName)
        }
    }

    private func runIndexBuild(rootID: UUID, url: URL, isFileRoot: Bool, displayName: String) async {
        updateRoot(rootID) { $0.scanPhase = .scanning(itemsVisited: 0, progressHint: nil) }

        do {
            let db = try await indexStore.database(for: rootID)
            let result = try await indexBuilder.buildIndex(
                rootURL: url,
                rootID: rootID,
                rootDisplayName: displayName,
                isFileRoot: isFileRoot,
                database: db
            ) { visited, hint in
                Task { @MainActor [weak self] in
                    self?.updateRoot(rootID) {
                        $0.scanPhase = .scanning(itemsVisited: visited, progressHint: hint)
                    }
                }
            }
            rootNodeIDs[rootID] = result.rootNodeID
            try await db.setIndexBuildToken(UUID().uuidString)
            indexReadyRootIDs.insert(rootID)
            updateRoot(rootID) {
                $0.inventory = result.inventory
                $0.scanPhase = .completed
            }
            try? await FolderIntelligenceService.shared.purgeCache(for: rootID)
            await DirectoryComparisonService.shared.invalidateCache(forRootID: rootID)
            await refreshWorkspaceAggregates()
            refreshFolderIntelligenceAnalysis()
        } catch is CancellationError {
            updateRoot(rootID) { $0.scanPhase = .cancelled }
        } catch let error as FileInventoryScanError {
            updateRoot(rootID) {
                $0.scanPhase = .failed(message: error.localizedDescription)
                $0.lastErrorMessage = error.localizedDescription
            }
        } catch {
            updateRoot(rootID) {
                $0.scanPhase = .failed(message: error.localizedDescription)
                $0.lastErrorMessage = error.localizedDescription
            }
        }

        scanTasks[rootID] = nil
    }

    private func refreshOverlapWarnings() {
        let descriptors = roots.compactMap { root -> RootPathDescriptor? in
            guard let path = root.resolvedPath else { return nil }
            return RootPathDescriptor(id: root.id, path: path)
        }
        let overlaps = OverlapDetector.findOverlaps(in: descriptors)
        let pathMap = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.id, $0.path) })

        for index in roots.indices {
            roots[index].overlapWarning = nil
        }

        for overlap in overlaps {
            let message = OverlapDetector.warningMessage(for: overlap, paths: pathMap)
            updateRoot(overlap.rootA) { $0.overlapWarning = message }
            updateRoot(overlap.rootB) { $0.overlapWarning = message }
        }
    }
}

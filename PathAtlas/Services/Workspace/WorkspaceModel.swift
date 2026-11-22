import Foundation
import Observation
import UniformTypeIdentifiers
import os

@MainActor
@Observable
final class WorkspaceModel {
    private(set) var roots: [WorkspaceRootState] = []
    var selectedRootID: UUID?
    var selectedSection: AppSection = .dashboard
    var archivePreferences: WorkspaceArchivePreferences = .empty
    var backupProfiles: [BackupProfile] = []
    var selectedBackupProfileID: UUID?
    var inspectorPresented: Bool = false
    var explorerInspectorPreferred: Bool = true
    var sidebarIndexedFoldersExpanded: Bool = false
    private(set) var standardUserFolders: [StandardUserFolder] = []
    private(set) var workspaceStats: WorkspaceAggregateStats = WorkspaceAggregateStats()
    var explorer = ExplorerNavigationState()
    var storage = StorageNavigationState()
    var history = HistoryNavigationState()
    private(set) var storageDashboard: StorageDashboardSnapshot = .empty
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
    var timelineRootID: UUID?
    private(set) var timelineManifest: RootSnapshotManifest?
    var timelineSnapshotA: UUID?
    var timelineSnapshotB: UUID?
    private(set) var timelineComparisonResult: DirectoryComparisonResult?
    private(set) var timelinePhase: ComparisonPhase = .idle
    private(set) var timelineProgressMessage: String = ""
    private(set) var timelineSnapshotPhase: TimelineSnapshotPhase = .idle
    private(set) var reportExportPhase: ReportExportPhase = .idle
    private(set) var reportPreview: ReportPreviewModel?
    var explorerInventoryExport = ExplorerInventoryExportUIState()
    var backupStudio = BackupStudioModel()

    private let persistence = WorkspacePersistence()
    private let bookmarks = SecurityScopedBookmarkService()
    private let indexStore = IndexStore()
    private let snapshotStore = IndexSnapshotStore.shared
    private let indexBuilder = IndexBuildScanner()
    private let logger = Logger(subsystem: "com.pathatlas.app", category: "workspace")

    private var scanTasks: [UUID: Task<Void, Never>] = [:]
    private var intelligenceTask: Task<Void, Never>?
    private var deepScanTask: Task<Void, Never>?
    private var aiExplainTask: Task<Void, Never>?
    private var aiAskTask: Task<Void, Never>?
    private var comparisonTask: Task<Void, Never>?
    private var timelineCompareTask: Task<Void, Never>?
    private var reportExportTask: Task<Void, Never>?
    private var explorerInventoryExportTask: Task<Void, Never>?
    private let reportGenerator = ReportGenerator()
    private var userInitiatedRescanRootIDs = Set<UUID>()
    private var intelligenceTargetNodeID: Int64?
    private var intelligenceTargetRootID: UUID?
    private var aiContextKey: String?
    private var accessedURLs: [UUID: URL] = [:]
    private var rootNodeIDs: [UUID: Int64] = [:]

    init() {
        refreshStandardUserFolders()
        Task { await loadPersistedWorkspace() }
    }

    var selectedRoot: WorkspaceRootState? {
        guard let selectedRootID else { return nil }
        return roots.first { $0.id == selectedRootID }
    }

    var explorerRootID: UUID? {
        explorer.focusedRootID ?? selectedRootID ?? roots.first?.id
    }

    var inspectorContentAllowed: Bool {
        switch selectedSection {
        case .explorer, .fileTypes, .intelligence: true
        default: false
        }
    }

    // MARK: - User actions

    func refreshStandardUserFolders() {
        standardUserFolders = StandardUserFolderDiscovery.discover()
    }

    func applyInspectorPolicy() {
        switch selectedSection {
        case .dashboard, .backupSync, .storage, .historyReports:
            inspectorPresented = false
        case .explorer:
            inspectorPresented = explorerInspectorPreferred && selectedIndexedNode != nil
        case .fileTypes, .intelligence:
            inspectorPresented = selectedIndexedNode != nil
        }
    }

    func setInspectorPresented(_ presented: Bool) {
        inspectorPresented = presented
        if selectedSection == .explorer {
            explorerInspectorPreferred = presented
            persist()
        }
    }

    func standardFolderIndexStatus(_ folder: StandardUserFolder) -> StandardFolderIndexStatus {
        guard folder.isUsable else {
            return .unavailable(folder.availability == .notReadable ? "Permission needed" : "Unavailable")
        }
        return indexStatusForPath(folder.standardizedPath)
    }

    func indexStatusForPath(_ path: String) -> StandardFolderIndexStatus {
        let normalized = PathUtilities.normalizedPath(path)
        guard let rootID = rootMatchingNormalizedPath(normalized),
              let root = roots.first(where: { $0.id == rootID }) else {
            return .notIndexed
        }
        if root.scanPhase.isActive { return .scanning }
        guard indexReadyRootIDs.contains(rootID), root.scanPhase == .completed else {
            if let message = root.lastErrorMessage { return .unavailable(message) }
            return .notIndexed
        }
        return .ready(scannedAt: root.inventory.scannedAt ?? Date())
    }

    func openStandardFolder(_ folder: StandardUserFolder) {
        guard let url = folder.url else { return }
        openURLInExplorer(url)
    }

    func openURLInExplorer(_ url: URL) {
        addURL(url, startScanImmediately: false)
        if let id = rootMatchingNormalizedPath(PathUtilities.standardizedPath(for: url)) {
            selectRoot(id)
        }
        selectedSection = .explorer
        applyInspectorPolicy()
    }

    func analyzeURL(_ url: URL) {
        let path = PathUtilities.standardizedPath(for: url)
        if let existing = rootMatchingNormalizedPath(path) {
            if indexReadyRootIDs.contains(existing) { return }
            rescanRoot(existing)
            selectedSection = .explorer
            selectRoot(existing)
        } else {
            addURL(url, startScanImmediately: true)
            selectedSection = .explorer
        }
        applyInspectorPolicy()
    }

    func analyzeStandardFolders(_ folders: [StandardUserFolder]) {
        for folder in folders where folder.isUsable {
            if let url = folder.url {
                analyzeURL(url)
            }
        }
    }

    func openStandardFolderAsBackupSource(_ folder: StandardUserFolder) {
        guard let url = folder.url else { return }
        registerBackupSource(url: url)
        selectedSection = .backupSync
        backupStudio.mode = .incremental
        backupStudio.workflowStep = .source
        applyInspectorPolicy()
    }

    func resetBackupStudioForFreshSetup(clearProfileSelection: Bool = false) {
        if clearProfileSelection {
            selectedBackupProfileID = nil
        }
        backupStudio.mode = .incremental
        backupStudio.workflowStep = .source
        backupStudio.sourcePath = ""
        backupStudio.sourceBookmarkData = nil
        backupStudio.destinationPath = archivePreferences.destinationPath ?? ""
        backupStudio.plan = .empty
        backupStudio.phase = .idle
        backupStudio.previewFreshness = nil
        backupStudio.invalidatePreviewFreshness()
        backupStudio.selectedRestoreSourceKey = nil
        backupStudio.selectedRestoreVersion = nil
        persist()
    }

    func rootMatchingNormalizedPath(_ path: String) -> UUID? {
        let target = PathUtilities.normalizedPath(path)
        for root in roots {
            if let resolved = root.resolvedPath, PathUtilities.normalizedPath(resolved) == target {
                return root.id
            }
            if let url = try? bookmarks.resolveBookmark(root.record.bookmarkData),
               PathUtilities.normalizedPath(url.path) == target {
                return root.id
            }
        }
        return nil
    }

    func addURLsFromOpenPanel(_ urls: [URL]) {
        for url in urls {
            addURL(url)
        }
    }

    func addURL(_ url: URL, startScanImmediately: Bool = true) {
        let standardized = PathUtilities.standardizedPath(for: url)
        if let existing = rootMatchingNormalizedPath(standardized) {
            selectRoot(existing)
            if startScanImmediately, !indexReadyRootIDs.contains(existing),
               let root = roots.first(where: { $0.id == existing }),
               !root.scanPhase.isActive {
                rescanRoot(existing)
            }
            return
        }
        do {
            let bookmarkData = try bookmarks.createBookmark(for: url)
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            let displayName = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
            let record = WorkspaceRootRecord(
                displayName: displayName,
                bookmarkData: bookmarkData,
                isFileRoot: !isDirectory
            )
            appendRoot(record, startScanImmediately: startScanImmediately)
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

    func openRootInExplorer(_ id: UUID) {
        selectRoot(id)
        selectedSection = .explorer
        applyInspectorPolicy()
    }

    func setSidebarIndexedFoldersExpanded(_ expanded: Bool) {
        sidebarIndexedFoldersExpanded = expanded
        persist()
    }

    func rescanSelectedRoot() {
        guard let selectedRootID else { return }
        rescanRoot(selectedRootID)
    }

    func rescanRoot(_ id: UUID) {
        userInitiatedRescanRootIDs.insert(id)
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

    var isBackupJobActive: Bool {
        if case .running = backupStudio.phase { return true }
        return false
    }

    func refreshStorageDashboard() async {
        await refreshWorkspaceAggregates()
        do {
            storageDashboard = try await StorageDashboardBuilder.build(
                roots: roots,
                readyIDs: indexReadyRootIDs,
                workspaceStats: workspaceStats,
                indexStore: indexStore
            )
        } catch {
            logger.error("Storage dashboard failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func storageCleanupContext() -> StorageCleanupContext {
        var destinations = backupProfiles.map(\.destinationPath)
        if let path = archivePreferences.destinationPath, !path.isEmpty {
            destinations.append(path)
        }
        return StorageCleanupService.buildContext(
            backupDestinations: destinations,
            backupJobActive: isBackupJobActive
        )
    }

    func openStorageItemInExplorer(_ item: StorageIndexedItem) async {
        storage.returnPanel = storage.panel
        storage.pendingReturnFromExplorer = true
        await navigateToNode(id: item.nodeID, rootID: item.rootID)
        selectedSection = .explorer
    }

    func openStorageFolderInExplorer(_ folder: LargestFolderRow) async {
        storage.returnPanel = storage.panel
        storage.pendingReturnFromExplorer = true
        await navigateToIndexedFolder(folder)
        selectedSection = .explorer
    }

    func returnFromExplorerToStorage() {
        guard storage.pendingReturnFromExplorer else { return }
        selectedSection = .storage
        if let panel = storage.returnPanel {
            storage.panel = panel
        }
        storage.pendingReturnFromExplorer = false
        storage.returnPanel = nil
    }

    func storageBackupEvidence(for item: StorageIndexedItem) -> StorageBackupEvidence? {
        StorageBackupEvidenceService.lookup(absolutePath: item.absolutePath, profiles: backupProfiles)
    }

    func performStorageCleanup(items: [StorageIndexedItem]) async -> StorageCleanupBatchResult {
        let result = StorageCleanupService.moveToTrash(items: items, context: storageCleanupContext())
        if case .completed = result {
            storage.selectedItemIDs.removeAll()
            await refreshStorageDashboard()
            for rootID in Set(items.map(\.rootID)) {
                rescanRoot(rootID)
            }
        }
        return result
    }

    // MARK: - Explorer

    func setExplorerSort(_ order: ExplorerSortOrder) {
        explorer.sortOrder = order
    }

    func updateExplorerSearch(_ query: String) {
        explorer.searchQuery = query
        let active = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        explorer.isSearching = active
        if active {
            explorer.extensionFilter = nil
            explorer.showLargestFiles = false
        }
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
        applyInspectorPolicy()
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
            explorer.showLargestFiles = false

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
        let presence = side == .a ? row.sideALivePresence : row.sideBLivePresence
        if presence == .historicalMetadataOnly { return }

        let reference: ComparisonNodeReference?
        switch side {
        case .a: reference = row.sideA
        case .b: reference = row.sideB
        }
        guard let reference else { return }

        if presence == .inCurrentIndex || presence == .notApplicable {
            if let live = await indexedNodeByRelativePath(reference.relativePath, rootID: reference.rootID) {
                await navigateToNode(id: live.id, rootID: live.rootID)
                return
            }
        }
        await navigateToNode(id: reference.nodeID, rootID: reference.rootID)
    }

    private func indexedNodeByRelativePath(_ relativePath: String, rootID: UUID) async -> IndexedNodeRow? {
        do {
            let db = try await indexStore.database(for: rootID)
            return try await db.node(relativePath: relativePath)
        } catch {
            return nil
        }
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

    // MARK: - Timeline / snapshots

    func refreshTimelineManifest() async {
        guard let rootID = timelineRootID else {
            timelineManifest = nil
            return
        }
        do {
            timelineManifest = try await snapshotStore.manifest(for: rootID)
            try await snapshotStore.cleanupPartialFiles(rootID: rootID)
        } catch {
            logger.error("Timeline manifest load failed: \(error.localizedDescription, privacy: .public)")
            timelineManifest = RootSnapshotManifest(rootID: rootID)
        }
    }

    func setTimelineHistoryEnabled(rootID: UUID, enabled: Bool) async {
        do {
            timelineManifest = try await snapshotStore.setScanHistoryEnabled(enabled, rootID: rootID)
        } catch {
            timelineSnapshotPhase = .failed(message: error.localizedDescription)
        }
    }

    func setTimelineRetention(rootID: UUID, limit: Int) async {
        do {
            timelineManifest = try await snapshotStore.setRetentionLimit(limit, rootID: rootID)
        } catch {
            timelineSnapshotPhase = .failed(message: error.localizedDescription)
        }
    }

    func saveTimelineSnapshot(for rootID: UUID) async {
        timelineSnapshotPhase = .running
        defer {
            if case .running = timelineSnapshotPhase {
                timelineSnapshotPhase = .idle
            }
        }
        do {
            guard indexReadyRootIDs.contains(rootID),
                  let root = roots.first(where: { $0.id == rootID }),
                  root.scanPhase == .completed else {
                throw IndexSnapshotError.scanNotComplete
            }
            let dbURL = try await indexStore.databaseURL(for: rootID)
            let db = try await indexStore.database(for: rootID)
            let token = try await db.indexBuildToken() ?? UUID().uuidString
            await indexStore.releaseDatabase(for: rootID)
            _ = try await snapshotStore.createSnapshot(
                rootID: rootID,
                liveDatabaseURL: dbURL,
                inventory: root.inventory,
                indexBuildToken: token,
                sourceScannedAt: root.inventory.scannedAt
            )
            _ = try? await indexStore.database(for: rootID)
            await refreshTimelineManifest()
        } catch {
            timelineSnapshotPhase = .failed(message: error.localizedDescription)
        }
    }

    func deleteTimelineSnapshot(rootID: UUID, snapshotID: UUID) async {
        do {
            try await snapshotStore.deleteSnapshot(rootID: rootID, snapshotID: snapshotID)
            if timelineSnapshotA == snapshotID { timelineSnapshotA = nil }
            if timelineSnapshotB == snapshotID { timelineSnapshotB = nil }
            await refreshTimelineManifest()
        } catch {
            timelineSnapshotPhase = .failed(message: error.localizedDescription)
        }
    }

    func compareTimelineSnapshots() async {
        timelineCompareTask?.cancel()
        timelineComparisonResult = nil
        timelinePhase = .running(progress: 0, message: "Preparing snapshot comparison…")
        timelineProgressMessage = "Preparing snapshot comparison…"

        timelineCompareTask = Task { [weak self] in
            guard let self else { return }
            await self.executeTimelineComparison()
        }
    }

    func cancelTimelineComparison() {
        timelineCompareTask?.cancel()
        timelineCompareTask = nil
        Task { await DirectoryComparisonService.shared.cancelActiveComparison() }
        if case .running = timelinePhase {
            timelinePhase = .cancelled
        }
    }

    private func executeTimelineComparison() async {
        do {
            guard let rootID = timelineRootID,
                  let snapshotA = timelineSnapshotA,
                  let snapshotB = timelineSnapshotB,
                  let root = roots.first(where: { $0.id == rootID }) else {
                timelinePhase = .failed(message: "Select two snapshots for the same root.")
                return
            }

            let manifest = try await snapshotStore.manifest(for: rootID)
            guard let recordA = manifest.completeSnapshots.first(where: { $0.id == snapshotA }),
                  let recordB = manifest.completeSnapshots.first(where: { $0.id == snapshotB }) else {
                timelinePhase = .failed(message: "One or both snapshots are unavailable.")
                return
            }

            let snapshotDBA = try await snapshotStore.openSnapshotDatabase(rootID: rootID, snapshotID: snapshotA)
            let snapshotDBB = try await snapshotStore.openSnapshotDatabase(rootID: rootID, snapshotID: snapshotB)
            guard let nodeIDA = try await snapshotDBA.rootNodeID(),
                  let nodeIDB = try await snapshotDBB.rootNodeID() else {
                timelinePhase = .failed(message: "Snapshot index data is incomplete.")
                return
            }

            let sideA = DirectoryComparisonSide(
                rootID: rootID,
                nodeID: nodeIDA,
                rootDisplayName: root.record.displayName,
                folderDisplayName: root.record.displayName,
                anchorRelativePath: "",
                indexBuildToken: recordA.indexBuildToken,
                scanPhaseSummary: "Snapshot",
                availabilitySummary: "Historical",
                indexIsComplete: true,
                snapshotID: recordA.id,
                sourceDisplayName: "Snapshot · \(recordA.displayTitle)"
            )
            let sideB = DirectoryComparisonSide(
                rootID: rootID,
                nodeID: nodeIDB,
                rootDisplayName: root.record.displayName,
                folderDisplayName: root.record.displayName,
                anchorRelativePath: "",
                indexBuildToken: recordB.indexBuildToken,
                scanPhaseSummary: "Snapshot",
                availabilitySummary: "Historical",
                indexIsComplete: true,
                snapshotID: recordB.id,
                sourceDisplayName: "Snapshot · \(recordB.displayTitle)"
            )

            let request = DirectoryComparisonRequest(sideA: sideA, sideB: sideB)
            let result = try await DirectoryComparisonService.shared.compare(
                request: request,
                indexStore: indexStore
            ) { progress, message in
                Task { @MainActor in
                    self.timelinePhase = .running(progress: progress, message: message)
                    self.timelineProgressMessage = message
                }
            }
            timelineComparisonResult = result
            timelinePhase = .complete
            timelineProgressMessage = ""
        } catch is CancellationError {
            timelinePhase = .cancelled
            timelineProgressMessage = ""
        } catch {
            timelinePhase = .failed(message: error.localizedDescription)
            timelineProgressMessage = ""
        }
        timelineCompareTask = nil
    }

    private func captureAutoSnapshotIfNeeded(rootID: UUID) async {
        guard userInitiatedRescanRootIDs.remove(rootID) != nil else { return }
        do {
            let manifest = try await snapshotStore.manifest(for: rootID)
            guard manifest.scanHistoryEnabled else { return }
            guard let root = roots.first(where: { $0.id == rootID }),
                  root.scanPhase == .completed,
                  indexReadyRootIDs.contains(rootID) else { return }
            let dbURL = try await indexStore.databaseURL(for: rootID)
            let db = try await indexStore.database(for: rootID)
            let token = try await db.indexBuildToken() ?? UUID().uuidString
            await indexStore.releaseDatabase(for: rootID)
            _ = try await snapshotStore.createSnapshot(
                rootID: rootID,
                liveDatabaseURL: dbURL,
                inventory: root.inventory,
                indexBuildToken: token,
                sourceScannedAt: root.inventory.scannedAt
            )
            _ = try? await indexStore.database(for: rootID)
            if timelineRootID == rootID {
                await refreshTimelineManifest()
            }
        } catch {
            logger.error("Auto snapshot failed: \(error.localizedDescription, privacy: .public)")
        }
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

    func indexedRootNode(for rootID: UUID) async -> IndexedNodeRow? {
        guard let nodeID = await rootIndexNodeID(for: rootID) else { return nil }
        do {
            let db = try await indexStore.database(for: rootID)
            return try await db.node(id: nodeID)
        } catch {
            return nil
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

    func loadExplorerFolderSummary(rootID: UUID) async -> ExplorerFolderSummary? {
        guard let root = roots.first(where: { $0.id == rootID }),
              indexReadyRootIDs.contains(rootID) else { return nil }
        do {
            let db = try await indexStore.database(for: rootID)
            return try await ExplorerSummaryService.load(root: root, database: db)
        } catch {
            logger.error("Explorer summary failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func largestFilesForRoot(_ rootID: UUID, limit: Int = 500) async -> [IndexedNodeRow] {
        do {
            let db = try await indexStore.database(for: rootID)
            return try await db.largestFiles(limit: limit)
        } catch {
            return []
        }
    }

    func showExplorerExtensionFilter(_ ext: String, rootID: UUID) {
        selectedSection = .explorer
        explorer.focusedRootID = rootID
        selectedRootID = rootID
        explorer.extensionFilter = ext
        explorer.extensionFilterScope = .root(rootID)
        explorer.showLargestFiles = false
        explorer.isSearching = false
        explorer.searchQuery = ""
    }

    func showExplorerLargestFiles(rootID: UUID) {
        selectedSection = .explorer
        explorer.focusedRootID = rootID
        selectedRootID = rootID
        explorer.showLargestFiles = true
        explorer.extensionFilter = nil
        explorer.isSearching = false
        explorer.searchQuery = ""
    }

    func clearExplorerListFilters() {
        explorer.showLargestFiles = false
        explorer.extensionFilter = nil
    }

    @discardableResult
    func copyExplorerSummaryToClipboard(rootID: UUID) async -> CopySummaryOutcome {
        guard let summary = await loadExplorerFolderSummary(rootID: rootID) else {
            return .unavailable
        }
        do {
            let db = try await indexStore.database(for: rootID)
            let samples = try await db.relativePathSamples()
            let purpose: String?
            if let target = folderIntelligenceAnalysisTarget, target.rootID == rootID {
                purpose = folderIntelligenceReport?.inferredPurpose
            } else {
                purpose = nil
            }
            let result = ExplorerClipboardSummaryBuilder.build(
                summary: summary,
                pathSamples: samples,
                intelligencePurpose: purpose,
                includeAbsolutePaths: false
            )
            guard ClipboardService.copyText(result.text) else {
                return .failed("Could not write to the clipboard.")
            }
            return .copied
        } catch {
            logger.error("Copy summary failed: \(error.localizedDescription, privacy: .public)")
            return .failed(error.localizedDescription)
        }
    }

    /// Explorer → Backup & Sync: register source and require a fresh preview — never starts copying.
    func beginBackupForExplorerRoot(_ rootID: UUID) {
        guard let root = roots.first(where: { $0.id == rootID }),
              let path = root.resolvedPath else { return }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        registerBackupSource(url: url)
        backupStudio.mode = .incremental
        backupStudio.workflowStep = .destination
        backupStudio.phase = .idle
        backupStudio.invalidatePreviewFreshness()
        selectedSection = .backupSync
    }

    func prepareExplorerInventoryExport(rootID: UUID) async {
        selectRoot(rootID)
        explorer.focusedRootID = rootID
        if let node = await indexedRootNode(for: rootID) {
            selectIndexedNode(node, pushHistory: false, revealInOutline: false)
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
            if let prefs = snapshot.archivePreferences, let path = prefs.destinationPath, !path.isEmpty {
                archivePreferences = prefs
                backupStudio.destinationPath = path
            }
            backupProfiles = snapshot.backupProfiles ?? []
            selectedBackupProfileID = snapshot.selectedBackupProfileID
            if let id = selectedBackupProfileID {
                backupStudio.applyProfile(from: backupProfiles.first { $0.id == id })
            } else {
                resetBackupStudioForFreshSetup()
            }
            if let visible = snapshot.explorerInspectorVisible {
                explorerInspectorPreferred = visible
            }
            sidebarIndexedFoldersExpanded = snapshot.sidebarIndexedFoldersExpanded ?? false
            refreshStandardUserFolders()
            applyInspectorPolicy()
        } catch {
            logger.error("Load failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func setArchiveDestinationPath(_ path: String) {
        let standardized = PathUtilities.standardizedPath(for: URL(fileURLWithPath: path, isDirectory: true))
        archivePreferences.destinationPath = standardized
        backupStudio.destinationPath = standardized
        persist()
        backupStudio.refreshCatalog()
    }

    func reconnectArchiveDestination() {
        guard let url = FolderPickerService.pickDestinationFolder(title: "Choose Archive Destination") else { return }
        registerBackupDestination(url: url, confirmed: true)
    }

    func registerBackupSource(url: URL) {
        let path = PathUtilities.standardizedPath(for: url)
        let bookmark = try? bookmarks.createBookmark(for: url)
        backupStudio.sourcePath = path
        backupStudio.sourceBookmarkData = bookmark
        backupStudio.invalidatePreviewFreshness()
        if backupStudio.workflowStep == .preview || backupStudio.workflowStep == .run {
            backupStudio.workflowStep = backupStudio.destinationPath.isEmpty ? .destination : .source
        }
    }

    func registerBackupDestination(url: URL, confirmed: Bool) {
        let path = PathUtilities.standardizedPath(for: url)
        let bookmark = try? bookmarks.createBookmark(for: url)
        let uuid = VolumeIdentityReader.identity(for: url).volumeUUID
        backupStudio.destinationPath = path
        backupStudio.destinationBookmarkData = bookmark
        if confirmed {
            backupStudio.destinationVolumeUUID = uuid
            backupStudio.destinationTrustConfirmed = true
            backupStudio.destinationTrustMessage = nil
        }
        setArchiveDestinationPath(path)
        backupStudio.evaluateDestinationTrust()
    }

    func suggestHomeFolderForBackup() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        registerBackupSource(url: home)
    }

    func upsertCurrentBackupProfile(named name: String? = nil) {
        guard !backupStudio.sourcePath.isEmpty, !backupStudio.destinationPath.isEmpty else { return }
        let src = URL(fileURLWithPath: backupStudio.sourcePath, isDirectory: true)
        let dst = URL(fileURLWithPath: backupStudio.destinationPath, isDirectory: true)
        let profileName = name ?? BackupProfile.defaultName(sourceURL: src, destinationURL: dst)
        if let id = selectedBackupProfileID, let index = backupProfiles.firstIndex(where: { $0.id == id }) {
            backupProfiles[index].name = profileName
            backupProfiles[index].sourcePath = backupStudio.sourcePath
            backupProfiles[index].sourceBookmarkData = backupStudio.sourceBookmarkData
            backupProfiles[index].destinationPath = backupStudio.destinationPath
            backupProfiles[index].destinationBookmarkData = backupStudio.destinationBookmarkData
            backupProfiles[index].destinationVolumeUUID = backupStudio.destinationVolumeUUID
            backupProfiles[index].preferredMode = backupStudio.mode
            backupProfiles[index].verifySHA256 = backupStudio.verifySHA256
        } else {
            let profile = BackupProfile(
                id: UUID(),
                name: profileName,
                sourcePath: backupStudio.sourcePath,
                sourceBookmarkData: backupStudio.sourceBookmarkData,
                destinationPath: backupStudio.destinationPath,
                destinationBookmarkData: backupStudio.destinationBookmarkData,
                destinationVolumeUUID: backupStudio.destinationVolumeUUID,
                preferredMode: backupStudio.mode,
                verifySHA256: backupStudio.verifySHA256,
                lastCompletedAt: nil,
                lastRunStatus: nil
            )
            backupProfiles.append(profile)
            selectedBackupProfileID = profile.id
        }
        persist()
    }

    func selectBackupProfile(_ id: UUID) {
        if selectedBackupProfileID != id {
            backupStudio.invalidatePreviewFreshness()
        }
        selectedBackupProfileID = id
        guard let profile = backupProfiles.first(where: { $0.id == id }) else { return }
        backupStudio.applyProfile(from: profile)
        archivePreferences.destinationPath = profile.destinationPath
        persist()
    }

    /// Home → Backup & Sync: restore profile, validate, fresh preview only — never starts copying.
    func beginHomePreviewArchiveUpdate(profileID: UUID) async {
        guard let profile = backupProfiles.first(where: { $0.id == profileID }) else { return }
        selectBackupProfile(profileID)
        backupStudio.mode = .incremental
        backupStudio.workflowStep = .preview
        backupStudio.phase = .idle
        backupStudio.invalidatePreviewFreshness()
        _ = await backupStudio.validatePathsForProfile()
        if backupStudio.destinationTrustConfirmed || backupStudio.destinationTrustMessage == nil {
            await backupStudio.buildPreview()
            backupStudio.recordPreviewFreshness(profileID: profileID)
        }
        selectedSection = .backupSync
    }

    func reconnectProfileDestination(profileID: UUID) {
        selectBackupProfile(profileID)
        reconnectArchiveDestination()
        if let index = backupProfiles.firstIndex(where: { $0.id == profileID }) {
            backupProfiles[index].destinationPath = backupStudio.destinationPath
            backupProfiles[index].destinationBookmarkData = backupStudio.destinationBookmarkData
            backupProfiles[index].destinationVolumeUUID = backupStudio.destinationVolumeUUID
        }
        persist()
    }

  func markProfileRunStatus(_ status: BackupProfileRunStatus, completedAt: Date?) {
        guard let id = selectedBackupProfileID,
              let index = backupProfiles.firstIndex(where: { $0.id == id }) else { return }
        backupProfiles[index].lastRunStatus = status
        if let completedAt, status == .success {
            backupProfiles[index].lastCompletedAt = completedAt
        }
        persist()
    }

    private func persist() {
        let snapshot = WorkspaceSnapshot(
            roots: roots.map(\.record),
            explorerSelection: currentExplorerSelection(),
            archivePreferences: archivePreferences.destinationPath == nil ? nil : archivePreferences,
            backupProfiles: backupProfiles.isEmpty ? nil : backupProfiles,
            selectedBackupProfileID: selectedBackupProfileID,
            explorerInspectorVisible: explorerInspectorPreferred,
            sidebarIndexedFoldersExpanded: sidebarIndexedFoldersExpanded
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
            await captureAutoSnapshotIfNeeded(rootID: rootID)
            await refreshWorkspaceAggregates()
            refreshFolderIntelligenceAnalysis()
        } catch is CancellationError {
            userInitiatedRescanRootIDs.remove(rootID)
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

    func openHistory(
        tab: HistoryPrimaryTab = .backups,
        changes: HistoryChangesTab? = nil,
        report: ReportCategory? = nil,
        profileID: UUID? = nil
    ) {
        history.primaryTab = tab
        if let changes { history.changesTab = changes }
        history.preselectedReportCategory = report
        history.selectedProfileID = profileID
        selectedSection = .historyReports
        applyInspectorPolicy()
    }

    func catalogForProfile(_ profile: BackupProfile) -> BackupCatalog {
        let dest = URL(fileURLWithPath: profile.destinationPath, isDirectory: true)
        let studio = BackupPathSafety.studioRoot(under: dest)
        return (try? BackupManifestStore.loadCatalog(studioRoot: studio)) ?? .empty
    }

    func runConfirmedHistoryRestore(
        profile: BackupProfile,
        sourceKey: String,
        version: Int,
        destinationFolder: URL,
        selectedRelativePaths: Set<String>?,
        restoreEntireVersion: Bool,
        conflict: BackupRestoreConflictPolicy,
        verifySHA256: Bool
    ) async -> (summary: BackupJobSummary?, error: String?) {
        let access = BackupScopedJobAccess()
        defer { access.end() }
        do {
            let destRoot = try access.resolveDestination(
                path: profile.destinationPath,
                bookmarkData: profile.destinationBookmarkData
            )
            let studio = BackupPathSafety.studioRoot(under: destRoot)
            let versionDir = BackupManifestStore.versionDirectory(studioRoot: studio, sourceKey: sourceKey, version: version)
            let manifest = try BackupManifestStore.loadManifest(versionDir: versionDir)
            guard manifest.isComplete else {
                return (nil, "This archive version is incomplete and cannot be restored.")
            }
            let summary = try BackupRestoreService.runRestore(
                manifest: manifest,
                versionDir: versionDir,
                studioRoot: studio,
                sourceKey: sourceKey,
                destination: destinationFolder,
                selectedPaths: selectedRelativePaths,
                restoreEntireVersion: restoreEntireVersion,
                conflict: conflict,
                verify: verifySHA256
            )
            return (summary, nil)
        } catch {
            return (nil, error.localizedDescription)
        }
    }

    // MARK: - Reports

    func cancelReportExport() {
        reportExportTask?.cancel()
        reportExportTask = nil
        Task { await reportGenerator.cancel() }
        if case .running = reportExportPhase {
            reportExportPhase = .cancelled
        }
    }

    func cancelExplorerInventoryExport() {
        explorerInventoryExportTask?.cancel()
        explorerInventoryExportTask = nil
        reportExportTask?.cancel()
        if case .exporting = explorerInventoryExport.phase {
            explorerInventoryExport.phase = .cancelled
        }
    }

    func startExplorerInventoryExport(rootID: UUID, format: ReportFormat) {
        explorerInventoryExportTask?.cancel()
        explorerInventoryExportTask = Task { [weak self] in
            await self?.runExplorerInventoryExport(rootID: rootID, format: format)
        }
    }

    func runExplorerInventoryExport(rootID: UUID, format: ReportFormat) async {
        await prepareExplorerInventoryExport(rootID: rootID)
        guard indexReadyRootIDs.contains(rootID) else {
            explorerInventoryExport.phase = .failed(message: ReportError.indexNotReady.localizedDescription ?? "Index not ready.")
            explorerInventoryExport.isSheetPresented = true
            return
        }
        guard let rootNodeID = await rootIndexNodeID(for: rootID) else {
            explorerInventoryExport.phase = .failed(message: "Could not resolve the indexed root for export.")
            explorerInventoryExport.isSheetPresented = true
            return
        }
        let rootName = roots.first(where: { $0.id == rootID })?
            .record.displayName.replacingOccurrences(of: " ", with: "-") ?? "PathAtlas"
        let config = ReportSavePanelConfiguration(
            defaultFilename: "\(rootName)-inventory.\(format.fileExtension)",
            allowedContentType: inventoryContentType(for: format),
            title: "Export Inventory",
            message: "Choose where to save the complete \(format.displayName) inventory. Export may take a few minutes for very large folders."
        )
        guard let destinationURL = await ReportSavePanelService.presentSavePanel(config) else {
            return
        }

        explorerInventoryExport.resetForNewExport(rootID: rootID, format: format)
        var privacy = ReportPrivacyOptions()
        privacy.includeAbsolutePaths = false
        privacy.includeDetailedInventoryRows = true

        do {
            let success = try await performExplorerStreamingInventoryExport(
                destinationURL: destinationURL,
                rootID: rootID,
                rootNodeID: rootNodeID,
                format: format,
                privacy: privacy
            )
            explorerInventoryExport.phase = .succeeded(success)
        } catch is CancellationError {
            explorerInventoryExport.phase = .cancelled
        } catch {
            explorerInventoryExport.phase = .failed(message: error.localizedDescription)
        }
        explorerInventoryExportTask = nil
    }

    private func performExplorerStreamingInventoryExport(
        destinationURL: URL,
        rootID: UUID,
        rootNodeID: Int64,
        format: ReportFormat,
        privacy: ReportPrivacyOptions
    ) async throws -> InventoryExportSuccessInfo {
        let context = try await inventoryExportContext(rootID: rootID, anchorNodeID: rootNodeID)
        let request = inventoryExportRequest(
            rootID: rootID,
            anchorNodeID: rootNodeID,
            format: format,
            privacy: privacy
        )
        let provider = ReportDataProvider()
        let provenance = provider.buildProvenance(
            request: request,
            rootDisplayName: context.rootDisplayName,
            scopeRelativePath: context.scopeRelativePath,
            indexBuildToken: context.indexBuildToken,
            scanTimestamp: context.scanTimestamp,
            indexIsComplete: context.indexIsComplete,
            scanPhaseSummary: context.scanPhaseSummary
        )

        let indexedScopeCount = try await context.database.countComparisonSubtreeRecords(under: rootNodeID)
        let cancelCheck: @Sendable () -> Bool = { Task.isCancelled }

        let progress: StreamingInventoryProgressHandler = { [weak self] fraction, processed, total, status in
            Task { @MainActor in
                guard let self else { return }
                self.explorerInventoryExport.phase = .exporting(
                    progress: fraction,
                    processed: processed,
                    total: total,
                    status: status
                )
            }
        }

        let streamResult: StreamingInventoryExportResult
        switch format {
        case .csv:
            streamResult = try await ReportStreamingInventoryExporter.exportCSV(
                database: context.database,
                anchorNodeID: rootNodeID,
                provenance: provenance,
                privacy: privacy,
                destinationURL: destinationURL,
                indexIsComplete: context.indexIsComplete,
                isCancelled: cancelCheck,
                progress: progress
            )
        case .json:
            streamResult = try await ReportStreamingInventoryExporter.exportJSON(
                database: context.database,
                anchorNodeID: rootNodeID,
                provenance: provenance,
                privacy: privacy,
                destinationURL: destinationURL,
                indexIsComplete: context.indexIsComplete,
                isCancelled: cancelCheck,
                progress: progress
            )
        default:
            throw ReportError.unsupportedFormat
        }

        guard FileManager.default.fileExists(atPath: destinationURL.path) else {
            throw ReportError.writeFailed("Export file was not written.")
        }
        let attrs = try FileManager.default.attributesOfItem(atPath: destinationURL.path)
        let bytes = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        guard bytes > 0 else {
            throw ReportError.writeFailed("Export file is empty.")
        }

        var warnings = streamResult.warnings
        let excludedHidden = max(0, indexedScopeCount - streamResult.totalRows)
        if excludedHidden > 0 {
            warnings.append("\(excludedHidden.formatted()) hidden entries were omitted (enable hidden files in report privacy to include them).")
        }
        if streamResult.totalRows != indexedScopeCount && privacy.includeHiddenFiles {
            warnings.append("Exported \(streamResult.totalRows.formatted()) entries; index subtree count is \(indexedScopeCount.formatted()).")
        }

        return InventoryExportSuccessInfo(
            fileURL: destinationURL,
            entryCount: streamResult.totalRows,
            indexedScopeCount: indexedScopeCount,
            excludedHiddenCount: excludedHidden,
            fileByteCount: bytes,
            format: format,
            rootDisplayName: context.rootDisplayName,
            warnings: warnings
        )
    }

    private func inventoryContentType(for format: ReportFormat) -> UTType {
        switch format {
        case .html: .html
        case .pdf: .pdf
        case .markdown: .plainText
        case .csv: .commaSeparatedText
        case .json: .json
        }
    }

    private func inventoryExportRequest(
        rootID: UUID,
        anchorNodeID: Int64,
        format: ReportFormat,
        privacy: ReportPrivacyOptions
    ) -> ReportExportRequest {
        ReportExportRequest(
            category: .detailedInventory,
            format: format,
            rootID: rootID,
            anchorNodeID: anchorNodeID,
            sections: [.inventoryRows, .provenance],
            privacy: privacy,
            comparisonResult: nil,
            intelligenceReport: nil,
            deepScanReport: nil,
            aiExplanation: nil
        )
    }

    private func inventoryExportContext(rootID: UUID, anchorNodeID: Int64) async throws -> ReportContext {
        let db = try await indexStore.database(for: rootID)
        guard let root = roots.first(where: { $0.id == rootID }) else {
            throw ReportError.indexNotReady
        }
        let node = try await db.node(id: anchorNodeID)
        let scopePath = node?.relativePath ?? ""
        let complete = root.scanPhase == .completed
        return ReportContext(
            database: db,
            rootDisplayName: root.record.displayName,
            scopeRelativePath: scopePath,
            indexBuildToken: try await db.indexBuildToken(),
            scanTimestamp: root.inventory.scannedAt,
            indexIsComplete: complete,
            scanPhaseSummary: complete ? "Complete" : root.scanPhase.displayName,
            intelligence: nil
        )
    }

    func refreshReportPreview(
        category: ReportCategory,
        format: ReportFormat,
        sections: Set<ReportSection>,
        privacy: ReportPrivacyOptions
    ) async {
        reportExportTask?.cancel()
        reportExportPhase = .running(progress: 0, message: "Preparing preview…")
        reportPreview = nil

        reportExportTask = Task { [weak self] in
            guard let self else { return }
            do {
                let request = try await self.makeReportRequest(
                    category: category,
                    format: format,
                    sections: sections,
                    privacy: privacy
                )
                let context = try await self.reportContext(for: request)

                if category == .detailedInventory && (format == .csv || format == .json) {
                    let count = try await context.database.countComparisonSubtreeRecords(under: request.anchorNodeID)
                    let samples = try await context.database.sampleComparisonSubtreeRecords(under: request.anchorNodeID, limit: 40)
                    let provider = ReportDataProvider()
                    let lines = samples.map { provider.mapRecord($0, privacy: privacy).displayPath }
                    var warnings = ["CSV and JSON export all indexed rows via streaming (no 250k cap)."]
                    warnings.append("HTML, PDF and Markdown remain row-limited — use CSV or JSON for exhaustive inventories.")
                    if !context.indexIsComplete {
                        warnings.append("Index scan is incomplete.")
                    }
                    await MainActor.run {
                        self.reportPreview = ReportPreviewModel(
                            title: "Detailed Inventory",
                            subtitle: context.rootDisplayName,
                            format: format,
                            lineSamples: lines,
                            estimatedRows: count,
                            warnings: warnings
                        )
                        self.reportExportPhase = .idle
                    }
                    await MainActor.run { self.reportExportTask = nil }
                    return
                }

                let (_, preview) = try await self.reportGenerator.generate(
                    request: request,
                    database: context.database,
                    rootDisplayName: context.rootDisplayName,
                    scopeRelativePath: context.scopeRelativePath,
                    indexBuildToken: context.indexBuildToken,
                    scanTimestamp: context.scanTimestamp,
                    indexIsComplete: context.indexIsComplete,
                    scanPhaseSummary: context.scanPhaseSummary,
                    intelligence: context.intelligence,
                    progress: { progress, message in
                        Task { @MainActor in
                            self.reportExportPhase = .running(progress: progress, message: message)
                        }
                    }
                )
                await MainActor.run {
                    self.reportPreview = preview
                    self.reportExportPhase = .idle
                }
            } catch is CancellationError {
                await MainActor.run { self.reportExportPhase = .cancelled }
            } catch {
                await MainActor.run {
                    self.reportExportPhase = .failed(message: error.localizedDescription)
                }
            }
            await MainActor.run { self.reportExportTask = nil }
        }
    }

    func exportReport(
        to destinationURL: URL,
        category: ReportCategory,
        format: ReportFormat,
        sections: Set<ReportSection>,
        privacy: ReportPrivacyOptions
    ) async {
        reportExportTask?.cancel()
        reportExportPhase = .running(progress: 0, message: "Generating report…")

        reportExportTask = Task { [weak self] in
            guard let self else { return }
            do {
                let request = try await self.makeReportRequest(
                    category: category,
                    format: format,
                    sections: sections,
                    privacy: privacy
                )
                let context = try await self.reportContext(for: request)

                if category == .detailedInventory && (format == .csv || format == .json) {
                    let provider = ReportDataProvider()
                    let provenance = provider.buildProvenance(
                        request: request,
                        rootDisplayName: context.rootDisplayName,
                        scopeRelativePath: context.scopeRelativePath,
                        indexBuildToken: context.indexBuildToken,
                        scanTimestamp: context.scanTimestamp,
                        indexIsComplete: context.indexIsComplete,
                        scanPhaseSummary: context.scanPhaseSummary
                    )
                    let cancelCheck: @Sendable () -> Bool = { Task.isCancelled }
                    let progress: StreamingInventoryProgressHandler = { progress, _, _, message in
                        Task { @MainActor in
                            self.reportExportPhase = .running(progress: progress, message: message)
                        }
                    }
                    let result: StreamingInventoryExportResult
                    if format == .csv {
                        result = try await ReportStreamingInventoryExporter.exportCSV(
                            database: context.database,
                            anchorNodeID: request.anchorNodeID,
                            provenance: provenance,
                            privacy: privacy,
                            destinationURL: destinationURL,
                            indexIsComplete: context.indexIsComplete,
                            isCancelled: cancelCheck,
                            progress: progress
                        )
                    } else {
                        result = try await ReportStreamingInventoryExporter.exportJSON(
                            database: context.database,
                            anchorNodeID: request.anchorNodeID,
                            provenance: provenance,
                            privacy: privacy,
                            destinationURL: destinationURL,
                            indexIsComplete: context.indexIsComplete,
                            isCancelled: cancelCheck,
                            progress: progress
                        )
                    }
                    await MainActor.run {
                        self.reportPreview = ReportPreviewModel(
                            title: "Detailed Inventory",
                            subtitle: context.rootDisplayName,
                            format: format,
                            lineSamples: [],
                            estimatedRows: result.totalRows,
                            warnings: result.warnings
                        )
                        self.reportExportPhase = .complete
                    }
                } else {
                    let (document, preview) = try await self.reportGenerator.generate(
                        request: request,
                        database: context.database,
                        rootDisplayName: context.rootDisplayName,
                        scopeRelativePath: context.scopeRelativePath,
                        indexBuildToken: context.indexBuildToken,
                        scanTimestamp: context.scanTimestamp,
                        indexIsComplete: context.indexIsComplete,
                        scanPhaseSummary: context.scanPhaseSummary,
                        intelligence: context.intelligence,
                        progress: { progress, message in
                            Task { @MainActor in
                                self.reportExportPhase = .running(progress: progress, message: message)
                            }
                        }
                    )
                    let data = try await self.reportGenerator.serialize(
                        document: document,
                        format: format,
                        sections: sections,
                        privacy: privacy
                    )
                    try ReportExportService.writeAtomically(data: data, to: destinationURL)
                    await MainActor.run {
                        self.reportPreview = preview
                        self.reportExportPhase = .complete
                    }
                }
            } catch is CancellationError {
                await MainActor.run { self.reportExportPhase = .cancelled }
            } catch {
                await MainActor.run {
                    self.reportExportPhase = .failed(message: error.localizedDescription)
                }
            }
            await MainActor.run { self.reportExportTask = nil }
        }
    }

    private struct ReportContext {
        let database: SQLiteIndexDatabase
        let rootDisplayName: String
        let scopeRelativePath: String
        let indexBuildToken: String?
        let scanTimestamp: Date?
        let indexIsComplete: Bool
        let scanPhaseSummary: String
        let intelligence: FolderIntelligenceReport?
    }

    private func makeReportRequest(
        category: ReportCategory,
        format: ReportFormat,
        sections: Set<ReportSection>,
        privacy: ReportPrivacyOptions
    ) async throws -> ReportExportRequest {
        guard let rootID = selectedRootID ?? explorerRootID else {
            throw ReportError.indexNotReady
        }
        guard indexReadyRootIDs.contains(rootID) else {
            throw ReportError.indexNotReady
        }
        let anchorNodeID: Int64
        if let selected = explorer.selectedNodeID {
            anchorNodeID = selected
        } else if let rootNode = await rootIndexNodeID(for: rootID) {
            anchorNodeID = rootNode
        } else {
            throw ReportError.indexNotReady
        }

        let comparison: DirectoryComparisonResult?
        switch category {
        case .comparison:
            comparison = comparisonResult
        case .timeline:
            comparison = timelineComparisonResult
        default:
            comparison = nil
        }
        if category == .comparison, comparison == nil { throw ReportError.missingComparison }
        if category == .timeline, comparison == nil { throw ReportError.missingComparison }

        let token = try await indexStore.database(for: rootID).indexBuildToken() ?? ""
        let intel: FolderIntelligenceReport?
        let deep: DeepScanReport?
        if category == .detailedInventory {
            intel = nil
            deep = nil
        } else {
            let intelligenceCache = FolderIntelligenceCache()
            intel = try intelligenceCache.load(rootID: rootID, nodeID: anchorNodeID, buildToken: token)
            let deepCache = DeepScanCache()
            deep = try deepCache.load(rootID: rootID, folderNodeID: anchorNodeID, buildToken: token)
        }

        return ReportExportRequest(
            category: category,
            format: format,
            rootID: rootID,
            anchorNodeID: anchorNodeID,
            sections: sections,
            privacy: privacy,
            comparisonResult: comparison,
            intelligenceReport: intel ?? (category == .detailedInventory ? nil : folderIntelligenceReport),
            deepScanReport: deep ?? (category == .detailedInventory ? nil : deepScanReport),
            aiExplanation: privacy.includeAIExplanations ? aiExplanation : nil
        )
    }

    private func reportContext(for request: ReportExportRequest) async throws -> ReportContext {
        let db = try await indexStore.database(for: request.rootID)
        guard let root = roots.first(where: { $0.id == request.rootID }) else {
            throw ReportError.indexNotReady
        }
        let node = try await db.node(id: request.anchorNodeID)
        let scopePath = node?.relativePath ?? ""
        let complete = root.scanPhase == .completed
        return ReportContext(
            database: db,
            rootDisplayName: root.record.displayName,
            scopeRelativePath: scopePath,
            indexBuildToken: try await db.indexBuildToken(),
            scanTimestamp: root.inventory.scannedAt,
            indexIsComplete: complete,
            scanPhaseSummary: complete ? "Complete" : root.scanPhase.displayName,
            intelligence: request.intelligenceReport
        )
    }
}

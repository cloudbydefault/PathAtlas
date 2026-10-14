import SwiftUI

struct FolderUnderstandingAISection: View {
    @Environment(WorkspaceModel.self) private var workspaceModel

    var body: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                HStack {
                    Label("Folder Understanding", systemImage: "brain")
                        .font(PathAtlasDesign.Typography.headline)
                    Spacer()
                    aiAvailabilityBadge
                    explainStatusBadge
                }

                Text("Verified structural summary comes from Quick Scan. AI text is generated locally and is not verified filesystem truth.")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)

                if let report = workspaceModel.folderIntelligenceReport {
                    Text(report.inferredPurpose)
                        .font(PathAtlasDesign.Typography.body)
                    Label("Verified · structural", systemImage: "checkmark.shield")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }

                deepScanStatusLine

                HStack {
                    Button("Explain with AI") {
                        workspaceModel.generateAIExplanation()
                    }
                    .disabled(!canExplain)
                    if isExplainBusy {
                        ProgressView().controlSize(.small)
                        Button("Cancel") { workspaceModel.cancelAIExplanation() }
                    }
                    if workspaceModel.aiExplanation != nil {
                        Button("Clear AI") { workspaceModel.clearAIResults() }
                    }
                }

                aiExplanationBody
                aiExplainErrorBody
            }
        }
    }

    private var canExplain: Bool {
        workspaceModel.folderIntelligenceReport != nil
            && !isExplainBusy
            && workspaceModel.aiAvailability == .available
    }

    private var isExplainBusy: Bool {
        workspaceModel.aiExplainPhase == .preparingEvidence || workspaceModel.aiExplainPhase == .generating
    }

    @ViewBuilder
    private var explainStatusBadge: some View {
        switch workspaceModel.aiExplainPhase {
        case .preparingEvidence:
            Text("Preparing evidence").font(PathAtlasDesign.Typography.caption).foregroundStyle(.secondary)
        case .generating:
            Text("Generating").font(PathAtlasDesign.Typography.caption).foregroundStyle(.secondary)
        case .complete:
            Text("Answer complete").font(PathAtlasDesign.Typography.caption)
        case .failed:
            Text("Failed").font(PathAtlasDesign.Typography.caption).foregroundStyle(.secondary)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var aiAvailabilityBadge: some View {
        switch workspaceModel.aiAvailability {
        case .available:
            Text("AI ready").font(PathAtlasDesign.Typography.caption)
        case .checking:
            Text("Checking AI…").font(PathAtlasDesign.Typography.caption).foregroundStyle(.secondary)
        case .unavailable(let reason):
            Text("AI unavailable").font(PathAtlasDesign.Typography.caption).foregroundStyle(.secondary)
                .help(reason)
        }
    }

    @ViewBuilder
    private var deepScanStatusLine: some View {
        if let deep = workspaceModel.deepScanReport {
            Label("Deep Scan: \(deep.completionStatus.rawValue)", systemImage: "doc.text.magnifyingglass")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(deep.completionStatus == .complete ? Color.secondary : Color.orange)
        } else {
            Text("Deep Scan not run — AI uses structural evidence only.")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var aiExplanationBody: some View {
        if let explanation = workspaceModel.aiExplanation {
            Divider()
            if let note = explanation.evidenceSamplingNote {
                Text(note)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
            Text(explanation.purposeSummary)
                .font(PathAtlasDesign.Typography.body)
            Label("AI-generated · interpret with evidence", systemImage: "sparkles")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
            if !explanation.importantContents.isEmpty {
                Text("Important contents")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                ForEach(explanation.importantContents, id: \.self) { line in
                    Text("• \(line)")
                        .font(PathAtlasDesign.Typography.caption)
                }
            }
            if !explanation.navigableEvidence.isEmpty {
                Text("Supporting files")
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
                ForEach(explanation.navigableEvidence) { item in
                    if let nodeID = item.nodeID {
                        Button(item.detail) {
                            Task { await workspaceModel.navigateToIntelligenceEvidence(nodeID: nodeID, rootID: item.rootID) }
                        }
                        .buttonStyle(.plain)
                        .font(PathAtlasDesign.Typography.mono)
                    }
                }
            }
            if !explanation.limitations.isEmpty {
                Text(explanation.limitations)
                    .font(PathAtlasDesign.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var aiExplainErrorBody: some View {
        if case .failed(let message) = workspaceModel.aiExplainPhase {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(PathAtlasDesign.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct AskPathAtlasSection: View {
    @Environment(WorkspaceModel.self) private var workspaceModel
    @State private var questionText = ""

    private let suggestions = [
        "What is this directory used for?",
        "What are the most important files?",
        "How is this project organized?",
        "Which technologies does it use?",
        "Where should I start exploring?",
        "What information is missing to understand it?"
    ]

    var body: some View {
        PACard {
            VStack(alignment: .leading, spacing: PathAtlasDesign.Spacing.sm) {
                HStack {
                    Label("Ask PathAtlas", systemImage: "text.bubble")
                        .font(PathAtlasDesign.Typography.headline)
                    Spacer()
                    askStatusBadge
                }

                FlowSuggestionChips(suggestions: suggestions) { q in
                    questionText = q
                    workspaceModel.askAIQuestion(q)
                }

                HStack {
                    TextField("Ask about this folder…", text: $questionText)
                        .textFieldStyle(.roundedBorder)
                    Button("Ask") {
                        workspaceModel.askAIQuestion(questionText)
                    }
                    .disabled(questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || workspaceModel.aiAvailability != .available
                              || isAskBusy)
                }

                if isAskBusy {
                    HStack {
                        ProgressView(askProgressLabel)
                        Button("Cancel") { workspaceModel.cancelAIQuestion() }
                    }
                }

                if let answer = workspaceModel.aiAnswer {
                    Divider()
                    if let note = answer.evidenceSamplingNote {
                        Text(note)
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(answer.answer)
                        .font(PathAtlasDesign.Typography.body)
                    Label("AI-generated answer", systemImage: "sparkles")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                    ForEach(answer.navigableEvidence) { item in
                        if let nodeID = item.nodeID {
                            Button(item.detail) {
                                Task { await workspaceModel.navigateToIntelligenceEvidence(nodeID: nodeID, rootID: item.rootID) }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if !answer.limitations.isEmpty {
                        Text(answer.limitations)
                            .font(PathAtlasDesign.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if case .failed(let message) = workspaceModel.aiAskPhase {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(PathAtlasDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onChange(of: workspaceModel.aiContextTargetKey) { _, _ in
            questionText = ""
        }
    }

    private var isAskBusy: Bool {
        workspaceModel.aiAskPhase == .preparingEvidence || workspaceModel.aiAskPhase == .generating
    }

    private var askProgressLabel: String {
        workspaceModel.aiAskPhase == .preparingEvidence ? "Preparing evidence…" : "Generating answer…"
    }

    @ViewBuilder
    private var askStatusBadge: some View {
        switch workspaceModel.aiAskPhase {
        case .preparingEvidence:
            Text("Preparing").font(PathAtlasDesign.Typography.caption).foregroundStyle(.secondary)
        case .generating:
            Text("Generating").font(PathAtlasDesign.Typography.caption).foregroundStyle(.secondary)
        case .complete:
            Text("Complete").font(PathAtlasDesign.Typography.caption)
        case .failed:
            Text("Failed").font(PathAtlasDesign.Typography.caption).foregroundStyle(.secondary)
        default:
            EmptyView()
        }
    }
}

private struct FlowSuggestionChips: View {
    let suggestions: [String]
    let onSelect: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(suggestions, id: \.self) { q in
                    Button(q) { onSelect(q) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
    }
}

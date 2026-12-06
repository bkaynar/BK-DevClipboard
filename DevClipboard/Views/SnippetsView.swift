import SwiftUI
import AppKit
#if canImport(DevClipboardCore)
import DevClipboardCore
#endif

@MainActor
struct SnippetsView: View {
    let viewModel: ClipboardViewModel
    @Binding var isEditingSnippet: Bool

    @State private var editorMode: EditorMode = .inspect
    @State private var draftTitle: String = ""
    @State private var draftCommand: String = ""
    @State private var draftTagsText: String = ""
    @State private var draftPinned: Bool = true
    @State private var editingSnippetID: UUID?

    private enum EditorMode: Equatable {
        case inspect
        case create
        case edit
    }

    private let leftPaneWidth: CGFloat = 342

    var body: some View {
        HStack(spacing: 0) {
            snippetListPane
                .frame(width: leftPaneWidth)

            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(width: 1)

            snippetDetailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: editorMode) { _, newMode in
            isEditingSnippet = (newMode != .inspect)
        }
        .onChange(of: isEditingSnippet) { _, editing in
            if !editing && editorMode != .inspect {
                editorMode = .inspect
            }
        }
        .onDisappear {
            isEditingSnippet = false
        }
    }

    // MARK: - Left Pane (List)

    private var snippetListPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("\(viewModel.filteredSnippets.count) \(viewModel.filteredSnippets.count == 1 ? "Snippet" : "Snippets")")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    beginCreatingSnippet()
                } label: {
                    Label("New", systemImage: "plus")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(InspectorSecondaryButtonStyle())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 1)

            if viewModel.filteredSnippets.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "terminal")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(.tertiary)

                    Text(viewModel.searchText.isEmpty ? "No Snippets Yet" : "No Matching Snippets")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)

                    Text(viewModel.searchText.isEmpty ? "Save reusable terminal commands and scripts." : "Try another search query or tag.")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)

                    if viewModel.searchText.isEmpty {
                        Button {
                            beginCreatingSnippet()
                        } label: {
                            Label("Create Snippet", systemImage: "plus")
                        }
                        .buttonStyle(InspectorPrimaryButtonStyle())
                        .padding(.top, 4)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(viewModel.filteredSnippets.enumerated()), id: \.element.id) { index, snippet in
                                SnippetRowView(
                                    snippet: snippet,
                                    isSelected: viewModel.selectedSnippet?.id == snippet.id && editorMode == .inspect,
                                    shortcutIndex: index < 9 ? index + 1 : nil,
                                    onSelect: {
                                        editorMode = .inspect
                                        viewModel.selectedSnippetID = snippet.id
                                    },
                                    onCopy: {
                                        viewModel.copyAndDismiss(snippet.command, label: "Copied \(snippet.title)")
                                    },
                                    onEdit: {
                                        beginEditingSnippet(snippet)
                                    },
                                    onTogglePin: {
                                        viewModel.toggleSnippetPin(snippet)
                                    },
                                    onDelete: {
                                        if editingSnippetID == snippet.id {
                                            editorMode = .inspect
                                        }
                                        viewModel.deleteSnippet(snippet)
                                    }
                                )
                                .id(snippet.id)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: viewModel.selectedSnippetID) { _, newID in
                        guard let id = newID else { return }
                        withAnimation(.easeInOut(duration: 0.12)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Right Pane (Inspector / Editor)

    @ViewBuilder
    private var snippetDetailPane: some View {
        switch editorMode {
        case .create:
            snippetEditorForm(isNew: true)
        case .edit:
            snippetEditorForm(isNew: false)
        case .inspect:
            if let snippet = viewModel.selectedSnippet {
                snippetInspector(for: snippet)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "terminal")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(.tertiary)

                    Text("No Snippet Selected")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)

                    Text("Select a snippet or click New to create one.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func snippetInspector(for snippet: Snippet) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(snippet.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if snippet.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.orange.opacity(0.85))
                        }
                    }

                    Text("Updated \(RelativeTimeHelper.string(for: snippet.updatedAt))")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    IconActionButton(
                        systemImage: snippet.isPinned ? "pin.fill" : "pin",
                        tint: snippet.isPinned ? .orange : .secondary,
                        helpText: snippet.isPinned ? "Unpin Snippet" : "Pin Snippet"
                    ) {
                        viewModel.toggleSnippetPin(snippet)
                    }

                    IconActionButton(
                        systemImage: "pencil",
                        tint: .secondary,
                        helpText: "Edit Snippet"
                    ) {
                        beginEditingSnippet(snippet)
                    }

                    IconActionButton(
                        systemImage: "trash",
                        tint: .secondary,
                        hoverTint: .red,
                        helpText: "Delete Snippet"
                    ) {
                        viewModel.deleteSnippet(snippet)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Command")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        Text(snippet.command)
                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                            .foregroundStyle(.primary.opacity(0.92))
                            .textSelection(.enabled)
                            .lineSpacing(2.5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.035))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                            )
                    }

                    if !snippet.tags.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Tags")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)

                            SnippetTagsRow(tags: snippet.tags)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(height: 1)

            HStack(spacing: 6) {
                Button {
                    viewModel.copyAndDismiss(snippet.command, label: "Copied \(snippet.title)")
                } label: {
                    Label(
                        viewModel.autoPasteOnSelect ? "Copy & Paste" : "Copy Command",
                        systemImage: "doc.on.doc"
                    )
                }
                .buttonStyle(InspectorPrimaryButtonStyle())

                Button {
                    beginEditingSnippet(snippet)
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .buttonStyle(InspectorSecondaryButtonStyle())

                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    private func snippetEditorForm(isNew: Bool) -> some View {
        let canSave = !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !draftCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(spacing: 0) {
            HStack {
                Text(isNew ? "New Snippet" : "Edit Snippet")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Button("Cancel") {
                    editorMode = .inspect
                }
                .buttonStyle(InspectorSecondaryButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Title")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)

                        TextField("e.g. Docker Prune Everything", text: $draftTitle)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.11), lineWidth: 1)
                            )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Command / Script")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)

                        TextEditor(text: $draftCommand)
                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 108, maxHeight: 140)
                            .padding(6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.11), lineWidth: 1)
                            )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Tags (comma-separated)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)

                        TextField("docker, cleanup, cli", text: $draftTagsText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, design: .monospaced))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.11), lineWidth: 1)
                            )
                    }

                    Toggle(isOn: $draftPinned) {
                        Text("Pin snippet to top")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.88))
                    }
                    .toggleStyle(.checkbox)
                }
                .padding(14)
            }

            Rectangle()
                .fill(Color.primary.opacity(0.09))
                .frame(height: 1)

            HStack(spacing: 8) {
                Spacer()

                Button("Cancel") {
                    editorMode = .inspect
                }
                .buttonStyle(InspectorSecondaryButtonStyle())

                Button {
                    saveDraft(isNew: isNew)
                } label: {
                    Label(isNew ? "Save Snippet" : "Update Snippet", systemImage: "checkmark")
                }
                .buttonStyle(InspectorPrimaryButtonStyle())
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.45)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    // MARK: - Actions

    private func beginCreatingSnippet() {
        editingSnippetID = nil
        draftTitle = ""
        draftCommand = ""
        draftTagsText = ""
        draftPinned = true
        editorMode = .create
    }

    private func beginEditingSnippet(_ snippet: Snippet) {
        editingSnippetID = snippet.id
        draftTitle = snippet.title
        draftCommand = snippet.command
        draftTagsText = snippet.tags.joined(separator: ", ")
        draftPinned = snippet.isPinned
        viewModel.selectedSnippetID = snippet.id
        editorMode = .edit
    }

    private func saveDraft(isNew: Bool) {
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let command = draftCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !command.isEmpty else { return }

        let tags = draftTagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if isNew {
            viewModel.addSnippet(title: title, command: command, tags: tags, isPinned: draftPinned)
        } else if let editingID = editingSnippetID,
                  var existing = viewModel.snippets.first(where: { $0.id == editingID }) {
            existing.title = title
            existing.command = command
            existing.tags = tags
            existing.isPinned = draftPinned
            existing.updatedAt = Date()
            viewModel.updateSnippet(existing)
            viewModel.selectedSnippetID = existing.id
        }

        editorMode = .inspect
    }
}

// MARK: - SnippetRowView

private struct SnippetRowView: View {
    let snippet: Snippet
    let isSelected: Bool
    let shortcutIndex: Int?
    let onSelect: () -> Void
    let onCopy: () -> Void
    let onEdit: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                if snippet.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.orange.opacity(0.85))
                } else {
                    Image(systemName: "terminal")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                Text(snippet.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let shortcutIndex {
                    ShortcutCapView(label: "⌘\(shortcutIndex)")
                }
            }

            Text(snippet.command)
                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            if !snippet.tags.isEmpty {
                HStack(spacing: 4) {
                    ForEach(snippet.tags.prefix(3), id: \.self) { tag in
                        Text("#\(tag)")
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.primary.opacity(0.055))
                            )
                    }
                    if snippet.tags.count > 3 {
                        Text("+\(snippet.tags.count - 3)")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isSelected
                        ? Color.accentColor.opacity(0.14)
                        : (isHovered ? Color.primary.opacity(0.05) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.28) : Color.clear, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) {
            onSelect()
            onCopy()
        }
        .onTapGesture(count: 1) {
            onSelect()
        }
        .contextMenu {
            Button {
                onCopy()
            } label: {
                Label("Copy Command", systemImage: "doc.on.doc")
            }

            Button {
                onEdit()
            } label: {
                Label("Edit", systemImage: "pencil")
            }

            Button {
                onTogglePin()
            } label: {
                Label(snippet.isPinned ? "Unpin" : "Pin to Top", systemImage: snippet.isPinned ? "pin.slash" : "pin")
            }

            Divider()

            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

private struct SnippetTagsRow: View {
    let tags: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tags, id: \.self) { tag in
                    Text("#\(tag)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
                        )
                }
            }
        }
    }
}

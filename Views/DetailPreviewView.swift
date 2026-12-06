import SwiftUI
import AppKit
#if canImport(DevClipboardCore)
import DevClipboardCore
#endif

@MainActor
struct DetailPreviewView: View {
    let viewModel: ClipboardViewModel
    @Binding var activePrimaryText: String?

    @State private var jsonMode: JSONDisplayMode = .pretty
    @State private var base64Mode: Base64DisplayMode = .split
    @State private var showJWTHeader: Bool = true
    @State private var showJWTPayload: Bool = true
    @State private var showJWTSignature: Bool = false

    private enum JSONDisplayMode: String, CaseIterable, Identifiable {
        case pretty = "Pretty"
        case minified = "Minified"
        case raw = "Raw"

        var id: String { rawValue }
    }

    private enum Base64DisplayMode: String, CaseIterable, Identifiable {
        case split = "Both"
        case decoded = "Decoded"
        case raw = "Raw"

        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if let item = viewModel.selectedItem {
                VStack(spacing: 0) {
                    inspectorHeader(for: item)

                    Rectangle()
                        .fill(Color.primary.opacity(0.09))
                        .frame(height: 1)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            inspectorContent(for: item)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Rectangle()
                        .fill(Color.primary.opacity(0.09))
                        .frame(height: 1)

                    actionBar(for: item)
                }
                .onAppear {
                    syncActivePrimaryText(for: item)
                }
                .onChange(of: item.id) { _, _ in
                    jsonMode = .pretty
                    base64Mode = .split
                    syncActivePrimaryText(for: item)
                }
                .onChange(of: jsonMode) { _, _ in
                    syncActivePrimaryText(for: item)
                }
                .onChange(of: base64Mode) { _, _ in
                    syncActivePrimaryText(for: item)
                }
            } else {
                emptyState
                    .onAppear {
                        activePrimaryText = nil
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Header

    private func inspectorHeader(for item: ClipboardItem) -> some View {
        HStack(spacing: 8) {
            ContentTypeBadge(contentType: item.contentType, compact: false)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.timestamp.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text("\(item.characterCount.formatted()) chars")
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                IconActionButton(
                    systemImage: item.isPinned ? "pin.fill" : "pin",
                    tint: item.isPinned ? .orange : .secondary,
                    helpText: item.isPinned ? "Unpin Item" : "Pin Item"
                ) {
                    viewModel.togglePin(for: item)
                }

                IconActionButton(
                    systemImage: "trash",
                    tint: .secondary,
                    hoverTint: .red,
                    helpText: "Delete Item"
                ) {
                    viewModel.deleteItem(item)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Type-Specific Inspectors

    @ViewBuilder
    private func inspectorContent(for item: ClipboardItem) -> some View {
        switch item.contentType {
        case .json:
            jsonInspector(for: item)
        case .jwt:
            jwtInspector(for: item)
        case .base64:
            base64Inspector(for: item)
        case .url:
            urlInspector(for: item)
        case .command:
            commandInspector(for: item)
        case .code, .plainText:
            monospaceCodeBlock(text: item.content)
        }
    }

    private func jsonInspector(for item: ClipboardItem) -> some View {
        let displayedText = resolvedJSONText(for: item, mode: jsonMode)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("JSON View")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Picker("JSON View", selection: $jsonMode) {
                    ForEach(JSONDisplayMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 196)
            }

            monospaceCodeBlock(text: displayedText)
        }
    }

    @ViewBuilder
    private func jwtInspector(for item: ClipboardItem) -> some View {
        if let jwt = item.metadata.jwtDetails {
            VStack(alignment: .leading, spacing: 10) {
                jwtMetadataCard(jwt: jwt)

                collapsibleCodeCard(
                    title: "Header",
                    subtitle: "JSON",
                    isExpanded: $showJWTHeader,
                    code: jwt.headerJSON,
                    onQuickCopy: {
                        viewModel.copyAndDismiss(jwt.headerJSON, label: "Copied JWT Header")
                    }
                )

                collapsibleCodeCard(
                    title: "Payload",
                    subtitle: "Claims",
                    isExpanded: $showJWTPayload,
                    code: jwt.payloadJSON,
                    onQuickCopy: {
                        viewModel.copyAndDismiss(jwt.payloadJSON, label: "Copied JWT Payload")
                    }
                )

                collapsibleCodeCard(
                    title: "Signature",
                    subtitle: "Base64URL",
                    isExpanded: $showJWTSignature,
                    code: jwt.signature,
                    onQuickCopy: {
                        viewModel.copyAndDismiss(jwt.signature, label: "Copied JWT Signature")
                    }
                )
            }
        } else {
            monospaceCodeBlock(text: item.content)
        }
    }

    private func jwtMetadataCard(jwt: JWTDetails) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                jwtStatusBadge(jwt: jwt)

                Spacer()

                if let exp = jwt.expiresAt {
                    Text(RelativeTimeHelper.string(for: exp))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(jwt.isExpired ? Color.red.opacity(0.9) : Color.secondary)
                }
            }

            if jwt.issuedAt != nil || jwt.expiresAt != nil {
                Rectangle()
                    .fill(Color.primary.opacity(0.07))
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 4) {
                    if let iat = jwt.issuedAt {
                        jwtTimestampRow(label: "Issued At (iat)", date: iat)
                    }
                    if let exp = jwt.expiresAt {
                        jwtTimestampRow(label: "Expires At (exp)", date: exp)
                    }
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func jwtStatusBadge(jwt: JWTDetails) -> some View {
        let title: String
        let icon: String
        let tint: Color

        if !jwt.hasExpiration {
            title = "No Expiry"
            icon = "clock"
            tint = .secondary
        } else if jwt.isExpired {
            title = "Expired"
            icon = "xmark.seal.fill"
            tint = .red
        } else {
            title = "Valid"
            icon = "checkmark.seal.fill"
            tint = .green
        }

        return HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(title)
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(0.12))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(tint.opacity(0.24), lineWidth: 0.75)
        )
    }

    private func jwtTimestampRow(label: String, date: Date) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text(date.formatted(date: .abbreviated, time: .standard))
                .font(.system(size: 11, weight: .regular, design: .monospaced))
                .foregroundStyle(.primary.opacity(0.88))
        }
    }

    private func base64Inspector(for item: ClipboardItem) -> some View {
        let decoded = viewModel.decodedBase64(for: item) ?? item.metadata.decodedBase64

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Base64 Inspector")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Picker("Base64 View", selection: $base64Mode) {
                    ForEach(Base64DisplayMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 196)
            }

            if base64Mode == .split || base64Mode == .decoded {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Decoded UTF-8")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    monospaceCodeBlock(text: decoded ?? "Unable to decode as UTF-8 text.")
                }
            }

            if base64Mode == .split || base64Mode == .raw {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Raw Base64")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    monospaceCodeBlock(text: item.content)
                }
            }
        }
    }

    private func urlInspector(for item: ClipboardItem) -> some View {
        let trimmed = item.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedURL = URL(string: trimmed)

        return VStack(alignment: .leading, spacing: 10) {
            if let host = item.metadata.urlHost ?? resolvedURL?.host, !host.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "globe")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.indigo)
                    Text(host)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.primary.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    if let url = resolvedURL {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Label("Open in Browser", systemImage: "arrow.up.right.square")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .buttonStyle(InspectorSecondaryButtonStyle())
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.035))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }

            monospaceCodeBlock(text: item.content)
        }
    }

    private func commandInspector(for item: ClipboardItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let prefix = item.metadata.detectedCommandPrefix, !prefix.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "terminal.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.orange)
                    Text("Detected CLI prefix:")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(prefix.trimmingCharacters(in: .whitespaces))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.orange.opacity(0.12))
                        )
                    Spacer()
                }
            }

            monospaceCodeBlock(text: item.content)
        }
    }

    // MARK: - Reusable Code Cards

    private func collapsibleCodeCard(
        title: String,
        subtitle: String,
        isExpanded: Binding<Bool>,
        code: String,
        onQuickCopy: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        isExpanded.wrappedValue.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 10)

                        Text(title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary)

                        Text(subtitle)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    onQuickCopy()
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .help("Copy \(title)")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)

            if isExpanded.wrappedValue {
                Rectangle()
                    .fill(Color.primary.opacity(0.07))
                    .frame(height: 1)

                Text(code)
                    .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(.primary.opacity(0.92))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func monospaceCodeBlock(text: String) -> some View {
        Text(text)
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

    // MARK: - Action Bar

    private func actionBar(for item: ClipboardItem) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                switch item.contentType {
                case .json:
                    Button {
                        let text = viewModel.prettyJSON(for: item) ?? item.metadata.prettyJSON ?? item.content
                        viewModel.copyAndDismiss(text, label: "Copied Pretty JSON")
                    } label: {
                        Label("Copy Pretty JSON", systemImage: "curlybraces")
                    }
                    .buttonStyle(InspectorPrimaryButtonStyle())

                    Button {
                        let text = viewModel.minifiedJSON(for: item) ?? item.metadata.minifiedJSON ?? item.content
                        viewModel.copyAndDismiss(text, label: "Copied Minified JSON")
                    } label: {
                        Label("Copy Minified", systemImage: "arrow.down.right.and.arrow.up.left")
                    }
                    .buttonStyle(InspectorSecondaryButtonStyle())

                    Button {
                        viewModel.copyAndDismiss(item.content, label: "Copied Raw JSON")
                    } label: {
                        Label("Copy Raw", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(InspectorSecondaryButtonStyle())

                case .jwt:
                    if let jwt = item.metadata.jwtDetails {
                        Button {
                            viewModel.copyAndDismiss(jwt.payloadJSON, label: "Copied JWT Payload")
                        } label: {
                            Label("Copy Decoded Payload", systemImage: "doc.text")
                        }
                        .buttonStyle(InspectorPrimaryButtonStyle())

                        Button {
                            viewModel.copyAndDismiss(jwt.headerJSON, label: "Copied JWT Header")
                        } label: {
                            Label("Copy Header", systemImage: "list.bullet.rectangle")
                        }
                        .buttonStyle(InspectorSecondaryButtonStyle())
                    }

                    Button {
                        viewModel.copyAndDismiss(item.content, label: "Copied Raw Token")
                    } label: {
                        Label("Copy Raw Token", systemImage: "key.fill")
                    }
                    .buttonStyle(InspectorSecondaryButtonStyle())

                case .base64:
                    if let decoded = viewModel.decodedBase64(for: item) ?? item.metadata.decodedBase64 {
                        Button {
                            viewModel.copyAndDismiss(decoded, label: "Copied Decoded Text")
                        } label: {
                            Label("Copy Decoded", systemImage: "lock.open")
                        }
                        .buttonStyle(InspectorPrimaryButtonStyle())
                    }

                    Button {
                        viewModel.copyAndDismiss(item.content, label: "Copied Encoded Base64")
                    } label: {
                        Label("Copy Encoded", systemImage: "lock.doc")
                    }
                    .buttonStyle(InspectorSecondaryButtonStyle())

                case .command, .code, .url, .plainText:
                    Button {
                        viewModel.copyAndDismiss(item.content, label: "Copied")
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(InspectorPrimaryButtonStyle())

                    Button {
                        let encoded = viewModel.encodedBase64(for: item.content)
                        viewModel.copyAndDismiss(encoded, label: "Copied Base64 Encoded")
                    } label: {
                        Label("Copy Base64 Encoded", systemImage: "lock.doc")
                    }
                    .buttonStyle(InspectorSecondaryButtonStyle())
                }

                Button {
                    viewModel.saveItemAsSnippet(item)
                } label: {
                    Label("Save as Snippet", systemImage: "terminal")
                }
                .buttonStyle(InspectorSecondaryButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.tertiary)

            Text("No Item Selected")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)

            Text("Select a clipboard item on the left to inspect\nJSON, JWT claims, Base64, or CLI commands.")
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Helpers

    private func resolvedJSONText(for item: ClipboardItem, mode: JSONDisplayMode) -> String {
        switch mode {
        case .pretty:
            return viewModel.prettyJSON(for: item) ?? item.metadata.prettyJSON ?? item.content
        case .minified:
            return viewModel.minifiedJSON(for: item) ?? item.metadata.minifiedJSON ?? item.content
        case .raw:
            return item.content
        }
    }

    private func syncActivePrimaryText(for item: ClipboardItem) {
        switch item.contentType {
        case .json:
            activePrimaryText = resolvedJSONText(for: item, mode: jsonMode)
        case .base64:
            if base64Mode == .decoded,
               let decoded = viewModel.decodedBase64(for: item) ?? item.metadata.decodedBase64 {
                activePrimaryText = decoded
            } else {
                activePrimaryText = item.content
            }
        case .jwt, .command, .url, .code, .plainText:
            activePrimaryText = item.content
        }
    }
}

// MARK: - Shared Inspector Button Styles

struct InspectorPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(configuration.isPressed ? 0.8 : 0.95))
            )
    }
}

struct InspectorSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.primary.opacity(0.9))
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
            )
    }
}

struct IconActionButton: View {
    let systemImage: String
    var tint: Color = .secondary
    var hoverTint: Color? = nil
    let helpText: String
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isHovered ? (hoverTint ?? tint) : tint)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovered ? Color.primary.opacity(0.07) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(helpText)
    }
}

import SwiftUI
import AppKit
#if canImport(DevClipboardCore)
import DevClipboardCore
#endif

// MARK: - Shared Design System Helpers

extension ContentType {
    var badgeTint: Color {
        switch self {
        case .json:
            return Color.blue
        case .jwt:
            return Color.purple
        case .base64:
            return Color.teal
        case .command:
            return Color.orange
        case .url:
            return Color.indigo
        case .code:
            return Color.green
        case .plainText:
            return Color.secondary
        }
    }

    var usesMonospacePreview: Bool {
        switch self {
        case .json, .jwt, .base64, .command, .url, .code:
            return true
        case .plainText:
            return false
        }
    }
}

struct ContentTypeBadge: View {
    let contentType: ContentType
    var compact: Bool = true

    var body: some View {
        HStack(spacing: compact ? 3.5 : 4.5) {
            Image(systemName: contentType.symbolName)
                .font(.system(size: compact ? 9.5 : 10.5, weight: .semibold))
            Text(contentType.displayName)
                .font(.system(size: compact ? 10 : 11, weight: .medium))
        }
        .foregroundStyle(contentType == .plainText ? Color.secondary : contentType.badgeTint)
        .padding(.horizontal, compact ? 6 : 7.5)
        .padding(.vertical, compact ? 2 : 3)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(contentType.badgeTint.opacity(contentType == .plainText ? 0.10 : 0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(contentType.badgeTint.opacity(contentType == .plainText ? 0.14 : 0.20), lineWidth: 0.75)
        )
    }
}

struct ShortcutCapView: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
            )
    }
}

@MainActor
enum RelativeTimeHelper {
    private static let formatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    static func string(for date: Date, relativeTo now: Date = Date()) -> String {
        let elapsed = now.timeIntervalSince(date)
        if abs(elapsed) < 5 {
            return "Just now"
        }
        return formatter.localizedString(for: date, relativeTo: now)
    }
}

// MARK: - ItemRowView

@MainActor
struct ItemRowView: View {
    let item: ClipboardItem
    let isSelected: Bool
    let shortcutIndex: Int?
    let onSelect: () -> Void
    let onCopy: () -> Void
    let onTogglePin: () -> Void
    let onSaveAsSnippet: () -> Void
    let onDelete: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                ContentTypeBadge(contentType: item.contentType, compact: true)

                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.orange.opacity(0.85))
                        .help("Pinned")
                }

                if let jwt = item.metadata.jwtDetails, jwt.hasExpiration {
                    Circle()
                        .fill(jwt.isExpired ? Color.red.opacity(0.85) : Color.green.opacity(0.85))
                        .frame(width: 6, height: 6)
                        .help(jwt.isExpired ? "Expired JWT" : "Valid JWT")
                }

                Spacer(minLength: 4)

                Text(RelativeTimeHelper.string(for: item.timestamp))
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)

                if let shortcutIndex {
                    ShortcutCapView(label: "⌘\(shortcutIndex)")
                }
            }

            Text(item.previewText)
                .font(
                    item.contentType.usesMonospacePreview
                        ? .system(size: 12, weight: .regular, design: .monospaced)
                        : .system(size: 12.5, weight: .regular)
                )
                .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.88))
                .lineLimit(2)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(rowBackground)
        .overlay(rowBorder)
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onHover { hovering in
            isHovered = hovering
        }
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
                Label("Copy", systemImage: "doc.on.doc")
            }

            Button {
                onTogglePin()
            } label: {
                Label(item.isPinned ? "Unpin" : "Pin to Top", systemImage: item.isPinned ? "pin.slash" : "pin")
            }

            Button {
                onSaveAsSnippet()
            } label: {
                Label("Save as Snippet", systemImage: "terminal")
            }

            Divider()

            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private var rowBackground: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.accentColor.opacity(0.14))
        } else if isHovered {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.clear)
        }
    }

    @ViewBuilder
    private var rowBorder: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 1)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.clear, lineWidth: 1)
        }
    }
}

//
//  DeleteConfirmSheet.swift
//  Minis - home screen (session list, navigation, settings entry)
//
//  Confirmation sheet for deleting sessions, listing what will be removed
//  (DeleteInfo from ContentView+SessionActions).
//
//  Map of the ContentView files: ContentView/ContentView.swift.
//

import SwiftUI

// MARK: - Delete Confirm Sheet

struct DeleteConfirmSheet: View {
    @Binding var info: ContentView.DeleteInfo?
    let isLoading: Bool
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var openedAt = Date()

    init(info: Binding<ContentView.DeleteInfo?>, isLoading: Bool, onDelete: @escaping () -> Void) {
        self._info = info
        self.isLoading = isLoading
        self.onDelete = onDelete
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            panel
                .background(VantaCrown(openedAt: openedAt, small: true, level: 0.96, sideGap: 18, bottomGap: 28))
                .background(VantaShellBackground(cornerRadius: 30)
                    .shadow(color: .black.opacity(0.67), radius: 18, x: 0, y: 20))
                .padding(.horizontal, 18)
                .padding(.bottom, 28)
        }
        .ignoresSafeArea(edges: .bottom)
        .environment(\.colorScheme, .dark)
        .vantaClearSheet()
    }

    private var panel: some View {
        VStack(spacing: 0) {
            Text("Confirm Deletion")
                .font(.headline)
                .foregroundStyle(VantaPalette.gray(238))
                .frame(minHeight: 68)
                .accessibilityAddTraits(.isHeader)

            if isLoading || info == nil {
                ProgressView("Calculating…")
                    .controlSize(.large)
                    .padding(.vertical, 40)
                    .frame(maxWidth: .infinity)
                let _ = print("[DELETE] DeleteConfirmSheet showing ProgressView. isLoading=\(isLoading), info is \(info == nil ? "nil" : "non-nil")")
            } else if let info {
                let _ = print("[DELETE] DeleteConfirmSheet showing info. sessionCount=\(info.sessionCount)")
                ViewThatFits(in: .vertical) {
                    details(info)
                    ScrollView { details(info) }
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 8)

                VStack(spacing: 2) {
                    Button(role: .destructive) {
                        onDelete()
                        dismiss()
                    } label: {
                        Text("Delete (\(info.formattedSize))")
                    }
                    .buttonStyle(VantaDangerButtonStyle())
                    .padding(.bottom, 6)

                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel")
                            .foregroundStyle(VantaPalette.gray(204))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 12)
            }
        }
    }

    private func details(_ info: ContentView.DeleteInfo) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            // Sessions
            infoRow(
                title: "Sessions",
                value: info.childCount > 0
                    ? "\(info.sessionCount - info.childCount) session\(info.sessionCount - info.childCount == 1 ? "" : "s") + \(info.childCount) agent session\(info.childCount == 1 ? "" : "s") and all messages"
                    : "\(info.sessionCount) session\(info.sessionCount == 1 ? "" : "s") and all messages"
            )

            // Files
            if info.totalFileCount > 0 {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Associated Files")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(VantaPalette.gray(170))
                    ForEach(info.fileNames, id: \.self) { name in
                        HStack(spacing: 6) {
                            Image(systemName: "doc")
                                .font(.caption)
                                .foregroundStyle(VantaPalette.gray(170))
                            Text(name)
                                .font(.subheadline)
                                .foregroundStyle(VantaPalette.gray(238))
                        }
                    }
                    if info.totalFileCount > info.fileNames.count {
                        Text("and \(info.totalFileCount - info.fileNames.count) more file\(info.totalFileCount - info.fileNames.count == 1 ? "" : "s")")
                            .font(.caption)
                            .foregroundStyle(VantaPalette.gray(140))
                    }
                }
            }

            // Storage
            infoRow(title: "Releases Storage", value: info.formattedSize)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(5.0 / 255)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(19.0 / 255), lineWidth: 1))
    }

    private func infoRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(VantaPalette.gray(170))
            Text(value)
                .font(.body)
                .foregroundStyle(VantaPalette.gray(238))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension View {
    /// 透明 sheet 背景要 iOS 16.4；更低版本退回深色实底（托丝外扩部分落在实底上）。
    @ViewBuilder
    func vantaClearSheet() -> some View {
        if #available(iOS 16.4, *) {
            presentationBackground(.clear)
        } else {
            background(VantaPalette.gray(8).ignoresSafeArea())
        }
    }
}

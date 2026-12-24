import SwiftUI

struct UpdateAlertView: View {
    @ObservedObject var updateService: GitHubUpdateService
    @ObservedObject private var settings = ShortcutSettings.shared
    @Environment(\.dismiss) var dismiss

    private var lang: AppLanguage {
        settings.appLanguage
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 30))
                    .foregroundColor(AppTheme.accent)

                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.text("New Version Available", zh: "发现新版本", language: lang))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(AppTheme.textPrimary)

                    if let latest = updateService.latestVersion {
                        Text("v\(latest)")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(AppTheme.textSecondary)
                    }
                }

                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)

            Rectangle()
                .fill(AppTheme.divider)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.text("Current Version", zh: "当前版本", language: lang))
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textMuted)
                        Text("v\(updateService.currentVersion)")
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundColor(AppTheme.textSecondary)
                    }

                    Spacer()

                    Image(systemName: "arrow.right")
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.textPlaceholder)

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text(L10n.text("Latest Version", zh: "最新版本", language: lang))
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textMuted)
                        if let latest = updateService.latestVersion {
                            Text("v\(latest)")
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundColor(AppTheme.accent)
                        }
                    }
                }

                HStack(spacing: 14) {
                    if let date = updateService.formattedReleaseDate() {
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.textMuted)
                            Text(L10n.text("Released: \(date)", zh: "发布日期：\(date)", language: lang))
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.textMuted)
                        }
                    }

                    if let size = updateService.formattedFileSize() {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.fill")
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.textMuted)
                            Text(size)
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.textMuted)
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(AppTheme.surfaceSecondary)

            if let notes = updateService.releaseNotes, !notes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.text("Release Notes", zh: "更新说明", language: lang))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(AppTheme.textSecondary)

                    ScrollView {
                        Text(notes)
                            .font(.system(size: 12))
                            .foregroundColor(AppTheme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 200)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(AppTheme.surfaceInput)
                    )
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }

            if updateService.isDownloading {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.text("Downloading installer...", zh: "正在下载安装包...", language: lang))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(AppTheme.textSecondary)
                        Spacer()
                        Text("\(Int(updateService.downloadProgress * 100))%")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(AppTheme.accent)
                    }
                    ProgressView(value: updateService.downloadProgress)
                        .tint(AppTheme.accent)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            } else if let downloaded = updateService.downloadedFileURL {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(AppTheme.accent)
                    Text(L10n.text("Downloaded \(downloaded.lastPathComponent)", zh: "已下载 \(downloaded.lastPathComponent)", language: lang))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(AppTheme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button(L10n.text("Show in Finder", zh: "在访达中显示", language: lang)) {
                        updateService.revealDownloadedInstaller()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AppTheme.accent)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            } else if let error = updateService.downloadError {
                Text(L10n.text("Download failed: \(error)", zh: "下载失败：\(error)", language: lang))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(AppTheme.danger)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
            }

            Rectangle()
                .fill(AppTheme.divider)
                .frame(height: 1)

            HStack(spacing: 10) {
                if updateService.isDownloading {
                    Button {
                        updateService.cancelDownload()
                    } label: {
                        Text(L10n.text("Cancel Download", zh: "取消下载", language: lang))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AppTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(AppTheme.surfaceInput)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        dismiss()
                    } label: {
                        Text(L10n.text("Later", zh: "稍后", language: lang))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AppTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(AppTheme.surfaceInput)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)

                    if updateService.downloadedFileURL != nil {
                        Button {
                            updateService.openDownloadedInstaller()
                            dismiss()
                        } label: {
                            Text(L10n.text("Open Installer", zh: "打开安装包", language: lang))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(AppTheme.accentForeground)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(AppTheme.accent)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    } else if updateService.downloadURL != nil {
                        Button {
                            updateService.startInAppDownload()
                        } label: {
                            Text(L10n.text("Download DMG", zh: "下载安装包", language: lang))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(AppTheme.accentForeground)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(AppTheme.accent)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            updateService.openReleasePage()
                            dismiss()
                        } label: {
                            Text(L10n.text("Open Release Page", zh: "打开发布页面", language: lang))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(AppTheme.accentForeground)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(AppTheme.accent)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .frame(width: 480)
        .background(AppTheme.surfacePrimary)
        .tint(AppTheme.accent)
    }
}

//
//  MultiSelectionView.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 22.12.22.
//

import SwiftUI

struct MultiSelectionView: View {
    @Environment(\.interfaceLocalization) private var localization
    @Binding var selected: [String]
    let detectedLanguages: [String]
    let close: () -> Void

    @State private var search = ""
    @State private var inventory = Inventory.loading

    private enum Inventory {
        case loading
        case loaded(Set<String>)
        case failed

        var installed: Set<String> {
            if case .loaded(let codes) = self { return codes }
            return []
        }
    }

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let entries = OCRLanguageCatalog.entries(installed: inventory.installed, selected: selected, locale: localization.locale)
            .filter { $0.matches(query) }

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField(localization.string("Search languages or codes"), text: $search)
                    .accessibilityIdentifier("ocr-language-search")
            }

            Button {
                selected.removeAll()
            } label: {
                Label {
                    Text(verbatim: OCRLanguageOptions.autoDetectTitle(selected.isEmpty ? detectedLanguages : [], localization: localization))
                } icon: {
                    Image(systemName: selected.isEmpty ? "largecircle.fill.circle" : "circle")
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected.isEmpty ? .isSelected : [])
            .accessibilityIdentifier("ocr-language-auto")

            if entries.isEmpty {
                Text(verbatim: localization.string("No matching languages"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 250)
            } else {
                List(entries) { entry in
                    languageRow(entry)
                }
                .listStyle(.plain)
                .frame(height: 250)
            }

            if case .loading = inventory {
                ProgressView(localization.string("Checking language packs…"))
                    .controlSize(.small)
            }
            if case .failed = inventory {
                Text(verbatim: OCRFailure.languageInventoryUnavailable.description(localization: localization))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Link(localization.string("Install language packs"), destination: OCRLanguageCatalog.installationGuide)
                    .accessibilityIdentifier("ocr-language-install-help")
                Spacer()
                Button(localization.string("Done"), action: close)
                    .accessibilityIdentifier("ocr-language-done")
            }
        }
        .padding(12)
        .frame(width: 380)
        .task {
            inventory = .loading
            do {
                let codes = try await Shell.installedLanguages()
                if !Task.isCancelled { inventory = .loaded(codes) }
            } catch {
                if !Task.isCancelled { inventory = .failed }
            }
        }
    }

    private func languageRow(_ entry: OCRLanguageCatalog.Entry) -> some View {
        let isInstalled = inventory.installed.contains(entry.code)

        return HStack(spacing: 8) {
            Toggle(entry.name, isOn: Binding(
                get: { selected.contains(entry.code) },
                set: { checked in
                    if !checked {
                        selected.removeAll { $0 == entry.code }
                    } else if isInstalled && !selected.contains(entry.code) {
                        selected.append(entry.code)
                    }
                }
            ))
            .toggleStyle(.checkbox)
            .disabled(!isInstalled && !selected.contains(entry.code))
            .accessibilityIdentifier("ocr-language-\(entry.code)")

            if case .loaded = inventory, !isInstalled {
                Text(verbatim: localization.string("Not installed"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
                    .fixedSize()
                    .accessibilityIdentifier("ocr-language-unavailable-\(entry.code)")
            }
            Spacer(minLength: 0)
            Text(entry.code)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
        }
    }
}

import SwiftUI

struct ProjectPackageExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let projectName: String
    let onExport: (Bool) -> Void
    @State private var includeMedia = true

    var body: some View {
        NavigationView {
            Form {
                Section("Package contents") {
                    Toggle("Include imported media", isOn: $includeMedia)
                    Text(includeMedia
                         ? "The project, compositions and imported source files will be packaged together."
                         : "Only the project structure and editable layers will be included. Media layers will be omitted.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Project file format") {
                    Label("No password required", systemImage: "checkmark.shield")
                    Text("Aether stores project data in a compact, reversible encoded format. This is not encryption and does not prevent someone from reverse engineering or extracting the contents.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Export Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Export") {
                        onExport(includeMedia)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct ProjectPackageImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let requiresLegacyPassword: Bool
    let onImport: (String?) -> Void
    @State private var legacyPassword = ""

    var body: some View {
        NavigationView {
            Form {
                if requiresLegacyPassword {
                    Section("Legacy password-protected file") {
                        SecureField("Original project password", text: $legacyPassword)
                        Text("This file uses the previous encrypted format. Enter its original password to import it. Newly exported files no longer use password encryption.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Import project") {
                        Label("Ready to import", systemImage: "checkmark.circle")
                        Text("The app will decode and validate this Aether project file automatically. No password is required.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Import Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(requiresLegacyPassword ? "Import Legacy File" : "Import") {
                        onImport(requiresLegacyPassword ? legacyPassword : nil)
                        dismiss()
                    }
                    .disabled(requiresLegacyPassword && legacyPassword.count < 8)
                }
            }
        }
    }
}

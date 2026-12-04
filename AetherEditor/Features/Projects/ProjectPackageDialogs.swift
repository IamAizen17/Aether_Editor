import SwiftUI

struct ProjectPackageExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let projectName: String
    let onExport: (Bool, String) -> Void
    @State private var includeMedia = true
    @State private var password = ""
    @State private var confirmation = ""
    @State private var revealPassword = false

    private var passwordsMatch: Bool { password == confirmation }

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
                Section("Encryption") {
                    Group {
                        if revealPassword {
                            TextField("Password", text: $password)
                            TextField("Confirm password", text: $confirmation)
                        } else {
                            SecureField("Password", text: $password)
                            SecureField("Confirm password", text: $confirmation)
                        }
                    }
                    Button(revealPassword ? "Hide Password" : "Show Password") {
                        revealPassword.toggle()
                    }
                    .font(.footnote)
                    Text("AES-256-GCM encryption. Use at least 8 characters. You will need this password to import the file on another device.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if !confirmation.isEmpty && !passwordsMatch {
                        Text("Passwords do not match.").font(.footnote).foregroundStyle(.red)
                    }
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
                        onExport(includeMedia, password)
                        dismiss()
                    }
                    .disabled(password.count < 8 || !passwordsMatch)
                }
            }
        }
    }
}

struct ProjectPackageImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onImport: (String) -> Void
    @State private var password = ""
    @State private var revealPassword = false

    var body: some View {
        NavigationView {
            Form {
                Section("Decrypt project") {
                    Group {
                        if revealPassword {
                            TextField("Project password", text: $password)
                        } else {
                            SecureField("Project password", text: $password)
                        }
                    }
                    Button(revealPassword ? "Hide Password" : "Show Password") {
                        revealPassword.toggle()
                    }
                    .font(.footnote)
                    Text("Enter the password used when this .aetherpjf file was exported. The file is authenticated before its contents are imported.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Import Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Decrypt") {
                        onImport(password)
                        dismiss()
                    }
                    .disabled(password.count < 8)
                }
            }
        }
    }
}

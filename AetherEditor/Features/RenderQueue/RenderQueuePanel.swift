import SwiftUI

struct RenderQueuePanel: View {
    @EnvironmentObject private var queue: RenderQueueService
    @Environment(\.dismiss) private var dismiss

    private var activeJobs: [RenderQueueJob] {
        queue.jobs.filter { $0.state == .queued || $0.state == .rendering }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if queue.jobs.isEmpty {
                    emptyState
                } else {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(activeJobs.count) active jobs")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(AetherTheme.primaryText)
                            Text(queue.isWorking ? "Rendering in the background" : "Your render history")
                                .font(.system(size: 11))
                                .foregroundStyle(AetherTheme.secondaryText)
                        }
                        Spacer()
                        Button(queue.isPaused ? "Resume" : "Pause after current") {
                            if queue.isPaused {
                                queue.resume()
                            } else {
                                queue.pauseAfterCurrentRender()
                            }
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(AetherTheme.accent)
                        .disabled(activeJobs.isEmpty && !queue.isPaused)
                    }
                    .padding(.bottom, 4)

                    ForEach(queue.jobs) { job in
                        jobRow(job)
                    }
                }

                if let error = queue.persistenceError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: "#F59E0B"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(16)
        }
        .background(AetherTheme.background)
        .navigationTitle("Render Queue")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
                    .foregroundStyle(AetherTheme.accent)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(AetherTheme.accent)
            Text("Nothing in the queue")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(AetherTheme.primaryText)
            Text("Queued exports will appear here while you continue editing.")
                .font(.system(size: 12))
                .foregroundStyle(AetherTheme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 250)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
    }

    private func jobRow(_ job: RenderQueueJob) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(AetherTheme.control)
                        .frame(width: 36, height: 36)
                    Image(systemName: job.state == .done ? "checkmark" : "film")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(job.state == .done ? AetherTheme.accent : AetherTheme.secondaryText)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(job.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AetherTheme.primaryText)
                        .lineLimit(1)
                    Text("\(job.state.title) · \(job.createdAt.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(AetherTheme.secondaryText)
                }
                Spacer(minLength: 4)
                Menu {
                    if job.state == .queued || job.state == .rendering {
                        Button(role: .destructive) {
                            queue.cancel(job.id)
                        } label: {
                            Label("Cancel Render", systemImage: "xmark.circle")
                        }
                    }
                    if job.state == .failed || job.state == .cancelled {
                        Button {
                            queue.retry(job.id)
                        } label: {
                            Label("Retry", systemImage: "arrow.clockwise")
                        }
                    }
                    if job.state.isTerminal {
                        Button(role: .destructive) {
                            queue.remove(job.id)
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AetherTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
            }

            if job.state == .queued || job.state == .rendering {
                ProgressView(value: job.progress)
                    .tint(AetherTheme.accent)
                HStack {
                    Text("\(Int(job.progress * 100))%")
                    Spacer()
                    if let remaining = job.remainingSeconds, remaining.isFinite, remaining >= 0 {
                        Text("About \(Int(remaining.rounded(.up)))s remaining")
                    } else {
                        Text(job.state.title)
                    }
                }
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(AetherTheme.secondaryText)
            } else if let error = job.errorMessage, !error.isEmpty {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: "#F87171"))
                    .lineLimit(2)
            }
        }
        .padding(12)
        .background(AetherTheme.surface, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(AetherTheme.separator, lineWidth: 1))
    }
}

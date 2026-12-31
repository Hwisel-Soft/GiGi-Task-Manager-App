import SwiftUI

struct WaitingView: View {
    @Environment(AppStore.self) var store
    @Environment(SubscriptionStore.self) var subStore
    private var C: GColors { store.C }

    var body: some View {
        Group {
            if !subStore.isPro {
                ProLockedView(featureName: "Waiting Workflow", icon: "hourglass")
            } else {
                waitingContent
            }
        }
        .background(C.bg)
        .hideNavigationBar()
    }

    var waitingContent: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Waiting")
                    .font(.title.weight(.heavy))
                    .foregroundColor(C.text)
                    .tracking(-1)
                Text("\(store.waitingTasks.count) tasks waiting")
                    .font(.footnote.weight(.medium))
                    .foregroundColor(C.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 20)
            .background(C.card)

            if store.waitingTasks.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    ArtBadge.celebrate()
                    Text("No dependencies.")
                        .font(.headline.bold())
                        .foregroundColor(C.text)
                    Text("Nothing's blocking you.")
                        .font(.callout)
                        .foregroundColor(C.muted)
                }
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(store.waitingTasks) { task in
                            waitingCard(task)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 40)
                }
            }
        }
    }

    @ViewBuilder
    func waitingCard(_ task: GTask) -> some View {
        HStack(spacing: 0) {
            // Priority bar
            Rectangle()
                .fill(C.priorityColor(task.priority))
                .frame(width: 4)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16))

            VStack(alignment: .leading, spacing: 4) {
                if store.isFollowUpDue(task) {
                    Text("⏰ FOLLOW UP TODAY")
                        .font(.caption2.weight(.heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(C.med)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .padding(.bottom, 2)
                }
                Text(task.title)
                    .font(.subheadline.bold())
                    .foregroundColor(C.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Waiting on \(task.waitingOn ?? String(localized: "someone"))")
                    .font(.caption)
                    .foregroundColor(C.muted)
                if let label = followUpLabel(task) {
                    Text(label)
                        .font(.caption)
                        .foregroundColor(C.purple)
                }
                Text("\(task.waitingDays)d waiting")
                    .font(.caption.bold())
                    .foregroundColor(C.purple)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { store.openTask(task.id) }

            // Nudge button
            Button {
                store.selectedTaskId = task.id
                store.showNudgeSheet = true
            } label: {
                ZStack {
                    Circle()
                        .fill(C.purpleLight)
                        .frame(width: 36, height: 36)
                    Image(systemName: "envelope")
                        .font(.callout)
                        .foregroundColor(C.purple)
                }
            }
            .buttonStyle(.plain)
            .padding(.trailing, 14)
        }
        .background(C.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.07), radius: 5, x: 0, y: 2)
    }

    func followUpLabel(_ task: GTask) -> String? {
        guard let dateStr = task.followUpDate, !store.isFollowUpDue(task) else { return nil }
        let isoFmt = ISO8601DateFormatter.localDate(); isoFmt.formatOptions = [.withFullDate]; isoFmt.timeZone = .current
        guard let date = isoFmt.date(from: dateStr) else { return nil }
        let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .none
        return String(format: String(localized: "Follow up: %@"), df.string(from: date))
    }
}

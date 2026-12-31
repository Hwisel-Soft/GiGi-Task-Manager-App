import SwiftUI
import Speech

struct AddTaskSheet: View {
    @Environment(AppStore.self) var store
    private var C: GColors { store.C }

    @State private var speechRec = SpeechRecognizer()
    @State private var titleSnapshot = ""
    @State private var micDenied = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Title input
                    HStack(spacing: 10) {
                        TextField("Task title…", text: $store.addForm.title)
                            .font(.subheadline)
                            .foregroundColor(C.text)
                            .tint(C.primary)
                            .submitLabel(.done)
                            .onSubmit { if !store.addForm.title.trimmingCharacters(in: .whitespaces).isEmpty { store.addTask() } }

                        Button {
                            Task { await handleMicTap() }
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(speechRec.isRecording ? Color.red.opacity(0.15) : C.primaryLight)
                                    .frame(width: 34, height: 34)
                                    .scaleEffect(speechRec.isRecording ? 1.15 : 1.0)
                                    .animation(
                                        speechRec.isRecording
                                            ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true)
                                            : .default,
                                        value: speechRec.isRecording
                                    )
                                Image(systemName: speechRec.isRecording ? "stop.fill" : "mic")
                                    .font(.callout)
                                    .foregroundColor(speechRec.isRecording ? .red : C.primary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(speechRec.isRecording ? "Stop dictation" : "Dictate task title")
                    }
                    .onChange(of: speechRec.transcript) { _, text in
                        store.addForm.title = text
                    }
                    .onChange(of: speechRec.isRecording) { _, recording in
                        if !recording && speechRec.transcript.isEmpty {
                            store.addForm.title = titleSnapshot
                        }
                    }
                    .alert("Microphone Access Required", isPresented: $micDenied) {
                        #if os(iOS)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                gigiOpenURL(url)
                            }
                        }
                        #endif
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Enable microphone and speech recognition in Settings to use voice dictation.")
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 14)
                    .background(C.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(store.addForm.title.isEmpty ? C.border : C.primary, lineWidth: 2)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    if titleIsBlank {
                        Text("Enter a title to add the task")
                            .font(.caption)
                            .foregroundColor(C.muted)
                            .padding(.top, -12)
                    }

                    // Priority
                    label("Priority")
                    PriorityPickerView(selected: $store.addForm.priority, C: C)

                    // Duration — hidden when adding directly from the calendar (BookTimeSheet shows it)
                    if store.calendarAddDay == nil {
                        label("Duration")
                        DurationChips(selected: $store.addForm.duration)
                    }

                    // Category
                    label("Category")
                    CategoryChips(selected: $store.addForm.category)

                    // Deadline
                    label("Deadline (optional)")
                    DeadlineField(deadline: $store.addForm.deadline)

                    // Notes
                    label("Notes")
                    HStack(alignment: .top, spacing: 8) {
                        TextField("Add notes…", text: $store.addForm.notes, axis: .vertical)
                            .font(.callout)
                            .foregroundColor(C.text)
                            .tint(C.primary)
                            .lineLimit(3...6)
                        DictationButton(text: $store.addForm.notes)
                    }
                    .padding(14)
                    .background(C.card)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(C.border, lineWidth: 1.5))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    // Motivation (why)
                    label("Why does this matter? (optional)")
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lightbulb")
                            .font(.callout)
                            .foregroundColor(store.addForm.motivation.isEmpty ? C.muted : C.primary)
                            .padding(.top, 1)
                        TextField("e.g. Keeps the team unblocked…", text: $store.addForm.motivation, axis: .vertical)
                            .font(.callout)
                            .foregroundColor(C.text)
                            .tint(C.primary)
                            .lineLimit(2...4)
                    }
                    .padding(14)
                    .background(C.card)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(
                        store.addForm.motivation.isEmpty ? C.border : C.primary, lineWidth: 1.5))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    // Add button. The Mac has it in the sheet's footer, next to Cancel.
                    #if os(iOS)
                    Button { store.addTask() } label: {
                        Text("Add Task")
                            .font(.headline.weight(.heavy))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 17)
                            .background(addButtonBg)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .disabled(titleIsBlank)
                    #endif
                }
                .padding(24)
            }
            .background(C.bg)
            .navigationTitle("New Task")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        store.showAddTask = false
                        store.addForm = AddForm()
                    }
                    .foregroundColor(C.primary)
                }
                #if os(macOS)
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add Task") { store.addTask() }
                        .disabled(store.addForm.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                #endif
            }
        }
        #if os(iOS)
        .presentationDetents([.fraction(0.88)])
        .presentationDragIndicator(.visible)
        .presentationBackground(C.bg)
        #endif
        .onDisappear { speechRec.stop() }
    }

    private var titleIsBlank: Bool { store.addForm.title.trimmingCharacters(in: .whitespaces).isEmpty }

    private func handleMicTap() async {
        if speechRec.isRecording {
            speechRec.stop()
            return
        }

        let needsPermission = !SpeechRecognizer.speechAuthorized || !SpeechRecognizer.micGranted
        if needsPermission {
            let granted = await SpeechRecognizer.requestPermissions()
            guard granted else { micDenied = true; return }
        }

        titleSnapshot = store.addForm.title
        do {
            try speechRec.start()
        } catch {
            speechRec.stop()
            micDenied = true
        }
    }

    @ViewBuilder var addButtonBg: some View {
        if titleIsBlank {
            C.border
        } else {
            LinearGradient(colors: [C.primary, C.primaryDark], startPoint: .leading, endPoint: .trailing)
        }
    }

    @ViewBuilder func label(_ s: LocalizedStringKey) -> some View {
        Text(s)
            .textCase(.uppercase)
            .font(.caption2.bold())
            .foregroundColor(C.muted)
            .tracking(0.8)
    }
}

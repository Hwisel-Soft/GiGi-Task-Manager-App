import SwiftUI
import Speech

struct DictationButton: View {
    @Binding var text: String
    var label: LocalizedStringKey = "Dictate notes"
    @Environment(AppStore.self) var store

    @State private var speech = SpeechRecognizer()
    @State private var baseText = ""
    @State private var micDenied = false

    private var C: GColors { store.C }

    var body: some View {
        Button {
            Task { await toggle() }
        } label: {
            ZStack {
                Circle()
                    .fill(speech.isRecording ? Color.red.opacity(0.15) : C.primaryLight)
                    .frame(width: 34, height: 34)
                    .scaleEffect(speech.isRecording ? 1.15 : 1.0)
                    .animation(
                        speech.isRecording
                            ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true)
                            : .default,
                        value: speech.isRecording
                    )
                Image(systemName: speech.isRecording ? "stop.fill" : "mic")
                    .font(.callout)
                    .foregroundColor(speech.isRecording ? .red : C.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(speech.isRecording ? "Stop dictation" : label)
        .onChange(of: speech.transcript) { _, transcript in
            guard speech.isRecording else { return }
            text = baseText.isEmpty ? transcript : baseText + " " + transcript
        }
        .onDisappear { speech.stop() }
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
    }

    private func toggle() async {
        if speech.isRecording {
            speech.stop()
            return
        }
        if !SpeechRecognizer.speechAuthorized || !SpeechRecognizer.micGranted {
            guard await SpeechRecognizer.requestPermissions() else { micDenied = true; return }
        }
        baseText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try speech.start()
        } catch {
            speech.stop()
            micDenied = true
        }
    }
}

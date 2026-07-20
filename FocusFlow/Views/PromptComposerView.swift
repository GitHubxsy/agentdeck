import AVFoundation
import Observation
import Speech
import SwiftUI

struct PromptComposerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AgentDeckStore.self) private var store
    @State private var draft: String
    @State private var depth: ReasoningDepth
    @State private var voice = VoiceInputService()
    @State private var isSubmitting = false
    @FocusState private var isFocused: Bool

    init(prefill: String, initialDepth: ReasoningDepth) {
        _draft = State(initialValue: prefill)
        _depth = State(initialValue: initialDepth)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("What should the agent do?")
                            .font(.title2.weight(.bold))
                        TextEditor(text: $draft)
                            .focused($isFocused)
                            .frame(minHeight: 160)
                            .padding(10)
                            .scrollContentBackground(.hidden)
                            .background(DeckTheme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .accessibilityIdentifier("agent-prompt")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Reasoning depth")
                            .font(.headline)
                        Picker("Reasoning depth", selection: $depth) {
                            ForEach(ReasoningDepth.allCases) { depth in
                                Text(depth.title).tag(depth)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text(depth.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let errorMessage = voice.errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    Button {
                        voice.toggle()
                        Haptics.impact(enabled: store.hapticsEnabled)
                    } label: {
                        Label(
                            voice.isListening ? "Listening… tap to stop" : "Voice prompt",
                            systemImage: voice.isListening ? "waveform.circle.fill" : "mic.circle.fill"
                        )
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            voice.isListening ? Color.red.opacity(0.22) : DeckTheme.cyan.opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 17, style: .continuous)
                        )
                        .foregroundStyle(voice.isListening ? .red : DeckTheme.cyan)
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
            }
            .background(DeckTheme.background)
            .navigationTitle("New Agent")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") { submit() }
                        .fontWeight(.bold)
                        .disabled(trimmedDraft.isEmpty || isSubmitting)
                        .accessibilityIdentifier("start-agent")
                }
            }
            .onAppear { isFocused = draft.isEmpty }
            .onChange(of: voice.transcript) { _, transcript in
                guard !transcript.isEmpty else { return }
                draft = transcript
            }
            .onDisappear { voice.stop() }
        }
    }

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func submit() {
        let prompt = trimmedDraft
        guard !prompt.isEmpty else { return }
        isSubmitting = true
        voice.stop()
        dismiss()
        Task { await store.startAgent(prompt: prompt, depth: depth) }
    }
}

@MainActor
@Observable
final class VoiceInputService: NSObject {
    var transcript = ""
    var isListening = false
    var errorMessage: String?

    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale.current)
    @ObservationIgnored private let audioEngine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var recognitionTask: SFSpeechRecognitionTask?
    @ObservationIgnored private var hasTap = false

    func toggle() {
        if isListening {
            stop()
        } else {
            Task { await start() }
        }
    }

    func stop() {
        guard isListening || hasTap else { return }
        audioEngine.stop()
        request?.endAudio()
        recognitionTask?.cancel()
        if hasTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasTap = false
        }
        isListening = false
    }

    private func start() async {
        errorMessage = nil
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Speech recognition is temporarily unavailable."
            return
        }
        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard speechStatus == .authorized else {
            errorMessage = "Enable Speech Recognition in Settings to use voice prompts."
            return
        }

        let canRecord = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission {
                continuation.resume(returning: $0)
            }
        }
        guard canRecord else {
            errorMessage = "Enable microphone access in Settings to use voice prompts."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            self.request = request

            let inputNode = audioEngine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                errorMessage = "No microphone input is available on this device."
                return
            }
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            hasTap = true

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    if let result {
                        self?.transcript = result.bestTranscription.formattedString
                    }
                    if error != nil || result?.isFinal == true {
                        self?.stop()
                    }
                }
            }

            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
        } catch {
            stop()
            errorMessage = "Voice input couldn't start: \(error.localizedDescription)"
        }
    }
}

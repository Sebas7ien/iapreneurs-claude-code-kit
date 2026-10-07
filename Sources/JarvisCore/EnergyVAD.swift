/// Energy-threshold voice activity detector over 16 kHz mono samples.
/// Feed it audio as it arrives; it returns each completed utterance so that
/// only speech (never silence or room noise) reaches the STT.
public struct EnergyVAD: Sendable {
    public struct Config: Sendable {
        public var frameSize = 480              // 30 ms at 16 kHz
        public var threshold: Float = 0.01      // frame RMS considered as voiced
        public var startFrames = 3              // consecutive voiced frames to open an utterance
        public var endSilenceFrames = 25        // ~750 ms of silence closes it
        public var prerollFrames = 10           // audio kept before the detected start
        public var minRunFrames = 4             // only voiced runs this long count as speech (not key clicks)
        public var minSpeechFrames = 8          // sustained voiced frames needed to keep an utterance
        public var maxFrames = 500              // 15 s hard cap
        public init() {}
    }

    private let config: Config
    private var pending: [Float] = []
    private var preroll: [[Float]] = []
    private var utterance: [Float] = []
    private var inSpeech = false
    private var voicedRun = 0
    private var silentRun = 0
    private var speechFrames = 0       // voiced frames belonging to sustained runs
    private var currentRun = 0
    private var frameCount = 0

    public init(config: Config = Config()) {
        self.config = config
    }

    /// Returns the utterances completed by this audio chunk.
    public mutating func process(_ samples: [Float]) -> [[Float]] {
        pending += samples
        var finished: [[Float]] = []
        while pending.count >= config.frameSize {
            let frame = Array(pending.prefix(config.frameSize))
            pending.removeFirst(config.frameSize)
            if let done = handle(frame) { finished.append(done) }
        }
        return finished
    }

    private mutating func handle(_ frame: [Float]) -> [Float]? {
        let voiced = Self.rms(frame) >= config.threshold
        if !inSpeech {
            preroll.append(frame)
            if preroll.count > config.prerollFrames + config.startFrames { preroll.removeFirst() }
            voicedRun = voiced ? voicedRun + 1 : 0
            guard voicedRun >= config.startFrames else { return nil }
            inSpeech = true
            utterance = preroll.flatMap { $0 }
            currentRun = voicedRun
            speechFrames = voicedRun >= config.minRunFrames ? voicedRun : 0
            frameCount = preroll.count
            silentRun = 0
            preroll.removeAll()
            return nil
        }
        utterance += frame
        frameCount += 1
        if voiced {
            currentRun += 1
            silentRun = 0
            if currentRun == config.minRunFrames { speechFrames += currentRun }
            else if currentRun > config.minRunFrames { speechFrames += 1 }
        } else {
            currentRun = 0
            silentRun += 1
        }
        guard silentRun >= config.endSilenceFrames || frameCount >= config.maxFrames else { return nil }
        let done = speechFrames >= config.minSpeechFrames ? utterance : nil
        reset()
        return done
    }

    private mutating func reset() {
        inSpeech = false
        voicedRun = 0
        silentRun = 0
        speechFrames = 0
        currentRun = 0
        frameCount = 0
        utterance = []
        preroll = []
    }

    static func rms(_ frame: [Float]) -> Float {
        (frame.reduce(0) { $0 + $1 * $1 } / Float(max(frame.count, 1))).squareRoot()
    }
}

import XCTest
@testable import EcoInference

/// On-device router corpus run — the measurement the standalone AIiOSTests
/// bundle structurally cannot make: the REAL Needle engine, real embeddings,
/// real latency (docs/ROUTING.md §2/§4). Mirrors Android's
/// RouterOnDeviceCorpusTest.kt line for line: same shared corpus
/// (tests/router/corpus.jsonl, copied into this bundle as a resource — a
/// physical iPhone cannot read the Mac's repo the way AIiOSTests does via
/// #filePath), same bundled v2 rules the production RouterService uses.
///
/// Unlike AIiOSTests, this bundle is HOSTED in the app (TEST_HOST), so the
/// app launches, AIiOSApp's .task calls NeedleEmbedder.shared.start(), and the
/// test waits for readiness — exactly as Android waits on
/// EcoInferenceApp.onCreate.
///
/// Run (device attached):
///   xcodebuild test -project AIiOS.xcodeproj -scheme AIiOSDeviceTests \
///     -destination 'id=<device-id>' -allowProvisioningUpdates
/// Report prints to the test log (stdout).
///
/// Hard-fails only on labeled regressions; known_miss conversion and latency
/// are reported (the conversion count is the instrument, not a gate — the
/// Mac measurement is the GO record).
final class RouterOnDeviceCorpusTests: XCTestCase {

    private struct CaseContext: Decodable {
        var turns = 0
        var hasImage = false
        var localSupportsImage = true

        private enum CodingKeys: String, CodingKey { case turns, hasImage, localSupportsImage }

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            turns = try c.decodeIfPresent(Int.self, forKey: .turns) ?? 0
            hasImage = try c.decodeIfPresent(Bool.self, forKey: .hasImage) ?? false
            localSupportsImage = try c.decodeIfPresent(Bool.self, forKey: .localSupportsImage) ?? true
        }
    }

    private struct CorpusCase: Decodable {
        let id: String
        let prompt: String
        let expect: String
        let context: CaseContext
        let knownMiss: Bool
        let holdout: Bool

        private enum CodingKeys: String, CodingKey {
            case id, prompt, expect, context
            case knownMiss = "known_miss"
            case holdout
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            prompt = try c.decode(String.self, forKey: .prompt)
            expect = try c.decode(String.self, forKey: .expect)
            context = try c.decodeIfPresent(CaseContext.self, forKey: .context) ?? CaseContext()
            knownMiss = try c.decodeIfPresent(Bool.self, forKey: .knownMiss) ?? false
            holdout = try c.decodeIfPresent(Bool.self, forKey: .holdout) ?? false
        }
    }

    private var deviceModel: String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }

    func testCorpusThroughRealNeedleEngine() throws {
        let corpusURL = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "corpus", withExtension: "jsonl"),
            "corpus.jsonl not bundled into AIiOSDeviceTests"
        )
        let cases = try String(contentsOf: corpusURL, encoding: .utf8)
            .split(separator: "\n").map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { try JSONDecoder().decode(CorpusCase.self, from: Data($0.utf8)) }

        // Bundle.main is the host app — the same rules file RouterService ships.
        let rulesURL = try XCTUnwrap(
            Bundle.main.url(forResource: "default_router_rules", withExtension: "json"),
            "default_router_rules.json not in the host app bundle"
        )
        let ruleSet = try JSONDecoder().decode(RouterRuleSet.self, from: Data(contentsOf: rulesURL))

        // The app's launch .task already called NeedleEmbedder.shared.start() —
        // just wait for readiness (same 90 s budget as Android).
        let deadline = Date().addingTimeInterval(90)
        while !NeedleEmbedder.shared.isAvailable && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertTrue(NeedleEmbedder.shared.isAvailable, "Needle engine not ready within 90 s on device")
        guard NeedleEmbedder.shared.isAvailable else { return }

        var regressions = 0
        var converted = 0, convertedTuning = 0
        var misses = 0, missesTuning = 0
        var latencies: [Double] = []
        var failures: [String] = []
        var convertedIds: [String] = []

        for c in cases {
            let history = (0..<c.context.turns).map { InferenceMessage(role: "user", text: "turn \($0)") }
            var facts = RouterFactExtractor.extract(prompt: c.prompt, history: history, hasImage: c.context.hasImage)
            facts["localSupportsImage"] = .bool(c.context.localSupportsImage)

            let t0 = DispatchTime.now().uptimeNanoseconds
            let semantic = NeedleEmbedder.shared.semanticFacts(prompt: c.prompt)
            latencies.append(Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000)
            let sem = try XCTUnwrap(semantic, "\(c.id): semanticFacts nil with engine available")
            RouterFactExtractor.mergeSemantic(sem, into: &facts)

            let decision = RuleEngine().decide(facts: facts, ruleSet: ruleSet).decision

            // Raw scores for threshold tuning — one parseable line per case.
            if let scores = NeedleEmbedder.shared.semanticScores(prompt: c.prompt) {
                let cols = scores.keys.sorted().map { "\($0)=\(String(format: "%.4f", scores[$0]!))" }
                print("SCORE \(c.id) expect=\(c.expect) got=\(decision) " +
                      "holdout=\(c.holdout) \(cols.joined(separator: " "))")
            }
            if c.knownMiss {
                misses += 1
                if !c.holdout { missesTuning += 1 }
                if decision == c.expect {
                    converted += 1
                    if !c.holdout { convertedTuning += 1 }
                    convertedIds.append(c.id)
                }
            } else if decision != c.expect {
                regressions += 1
                failures.append("\(c.id): expected \(c.expect), got \(decision)")
            }
        }

        latencies.sort()
        let ms = { (v: Double) in String(format: "%.1f", v) }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        print("── on-device corpus run (\(deviceModel), iOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)) ──")
        print("cases: \(cases.count) | labeled regressions: \(regressions) \(failures)")
        print("known_miss converted: \(converted)/\(misses) " +
              "(tuning split \(convertedTuning)/\(missesTuning)) \(convertedIds)")
        print("embed latency ms: min \(ms(latencies.first!)) " +
              "median \(ms(latencies[latencies.count / 2])) max \(ms(latencies.last!))")
        print("─────────────────────────────────────────────────────────────")
        XCTAssertEqual(regressions, 0, "labeled regressions on device: \(failures)")
    }
}

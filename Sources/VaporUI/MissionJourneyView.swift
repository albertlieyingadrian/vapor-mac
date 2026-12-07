#if DEBUG
import SwiftUI
import VaporMacCore

/// Shared synthetic ledger projection for the real Mac and iPhone Mission detail views.
public struct MissionJourneyView: View {
    public enum Scene { case detail, recovery, poolUpdate }
    let scene: Scene
    let report: (Bool) -> Void
    @State private var model: MissionWorkspaceModel

    public init(_ scene: Scene, report: @escaping (Bool) -> Void = { _ in }) {
        self.scene = scene
        self.report = report
        let client = VaporClient(mode: .local(.defaultLocal))
        let model = MissionWorkspaceModel(client: client, host: "studio")
        let payload = #"""
        {"id":"onboarding","host":"studio","revision":7,"status":"active","balance_microfuel":65000000,"pending_wake":false,"funding_pool":"release",
         "brief":{"title":"Keep onboarding clear","instructions":"Review the first five minutes for new users.","project":"app",
          "cwd":"/work/app","work_class":"taste","daily_microfuel":40000000,"capacity_microfuel":80000000,"estimate_microfuel":15000000,
          "wake":{"kind":"question","question_id":"q-23"}},"last_result":"Reviewed the welcome screen.","goals":[{"title":"Review sign-in","done":false}]}
        """#
        do {
            let mission = try MissionWire.decode(VaporMission.self, from: Data(payload.utf8))
            let question = #"{"id":"q-23","project":"app","audience":"owner","author":"designer","question":"Can people try the app before connecting an account?","created_at_secs":12,"updated_at_secs":12}"#
            model.current = mission
            model.rows = [mission]
            model.loaded = true
            model.screen = .detail
            model.question = try JSONDecoder().decode(ForumQuestion.self, from: Data(question.utf8))
            switch scene {
            case .detail:
                let pool = #"{"id":"release","host":"studio","revision":3,"daily_microfuel":60000000,"weights":{"onboarding":2,"guides":1}}"#
                model.fuelPool = try MissionWire.decode(MissionFuelPool.self, from: Data(pool.utf8))
            case .recovery:
                model.pending = .init(missionId: mission.id, host: mission.host, expectedRevision: mission.revision, action: .init(.pause))
                model.alert = "The host disconnected before confirming your change."
            case .poolUpdate:
                let refusal = #"{"error":{"code":"HOST_UPDATE_REQUIRED","message":"Remote fuel pools require a stable Vapor host 0.7.2 or later. Update the selected host or run vapor mission pool and vapor mission share directly on it."}}"#
                model.alert = VaporClient.classifyHTTPError(statusCode: 409, data: Data(refusal.utf8)).localizedDescription
            }
        } catch { preconditionFailure("Invalid Mission journey fixture: \(error)") }
        _model = State(initialValue: model)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Missions").font(VaporFont.bold(15)); Spacer(); Text("Mac Studio").font(VaporFont.regular(12)) }
            MissionPageView(journey: model)
        }.padding(14).background(VaporTheme.panelBg).foregroundStyle(VaporTheme.ink).allowsHitTesting(false)
            .onAppear {
                let consistent = model.current?.brief.wake.questionId == model.question?.id && model.question?.project == model.current?.brief.project
                let valid: Bool
                switch scene {
                case .detail: valid = model.pending == nil && model.fuelPool?.weights[model.current?.id ?? ""] == 2
                case .recovery: valid = model.pending?.missionId == model.current?.id && model.pending?.expectedRevision == 7
                case .poolUpdate: valid = model.pending == nil && model.fuelPool == nil && model.alert?.contains("vapor mission pool") == true
                }
                report(consistent && valid)
            }
    }
}
#endif

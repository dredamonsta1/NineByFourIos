import Foundation
import Testing
@testable import NineByFour

// Story 48 round 1: while signup is open, anyone joins with an email code and
// a username, and the open spots count down. When it's invite-only, the
// invite code is back.

struct SignupStatusTests {
    @Test func readsTheCountdown() throws {
        let open = try JSONDecoder().decode(SignupStatus.self, from: Data(#"{"mode":"open","cap":200,"remaining":143,"invite_required":false}"#.utf8))
        #expect(open.isOpen)
        #expect(open.spotsLeftText == "143 of 200 spots left")

        let last = SignupStatus(mode: "open", cap: 200, remaining: 1, inviteRequired: false)
        #expect(last.spotsLeftText == "Last spot of 200 left")
    }

    @Test func invitesOnlyHaveNoCountdown() throws {
        let invite = try JSONDecoder().decode(SignupStatus.self, from: Data(#"{"mode":"invite","cap":200,"remaining":null,"invite_required":true}"#.utf8))
        #expect(!invite.isOpen)
        #expect(invite.spotsLeftText == nil)
        #expect(APIEndpoint.signupStatus.path == "/auth/signup-status")
        #expect(APIEndpoint.signupStatus.requiresAuth == false)
    }

    @Test func sendsNoInviteCodeWhenThereIsntOne() {
        let vm = AuthViewModel()
        vm.inviteCode = "  "
        #expect(vm.signupInviteCode == nil)
        vm.inviteCode = " abc123 "
        #expect(vm.signupInviteCode == "ABC123")
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct OpenSignupFlowTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        @Test func treatsAFailedStatusCheckAsInviteOnly() async {
            let vm = AuthViewModel()
            await vm.loadSignupStatus()
            #expect(vm.inviteRequired)
        }

        @Test func openSignupNeedsOnlyAUsername() async {
            StubURLProtocol.stub("GET", "/auth/signup-status", body: #"{"mode":"open","cap":200,"remaining":143,"invite_required":false}"#)
            StubURLProtocol.stub("POST", "/auth/send-code", body: #"{"message":"sent"}"#)
            let vm = AuthViewModel()
            vm.mode = .signup
            await vm.loadSignupStatus()
            vm.email = "new@fan.com"
            vm.username = "newfan"

            await vm.sendOTPCode(authManager: AuthManager())

            #expect(vm.errorMessage == nil)
            #expect(vm.otpStep == .code)
        }

        @Test func inviteOnlyStillAsksForTheCode() async {
            StubURLProtocol.stub("GET", "/auth/signup-status", body: #"{"mode":"invite","cap":200,"remaining":null,"invite_required":true}"#)
            let vm = AuthViewModel()
            vm.mode = .signup
            await vm.loadSignupStatus()
            vm.email = "new@fan.com"
            vm.username = "newfan"

            await vm.sendOTPCode(authManager: AuthManager())

            #expect(vm.errorMessage == "Username and invite code are required.")
            #expect(!StubURLProtocol.calls.contains("POST /auth/send-code"))
        }

        @Test func aNewAccountSeesWhyItCantPostYet() async {
            KeychainHelper.shared.saveToken("test-token")
            StubURLProtocol.stub("POST", "/feed/text", status: 403, body: #"{"reason":"needs_three_artists","message":"Add 2 more artists to your Top 20 to post and go live."}"#)
            let vm = FeedViewModel()
            vm.newPostContent = "first post"

            let ok = await vm.createTextPost()

            #expect(!ok)
            #expect(vm.errorMessage == "Add 2 more artists to your Top 20 to post and go live.")
        }
    }
}

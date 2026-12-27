import Foundation
import Testing
@testable import NineByFour

// A taken username shows up while typing on the signup screen, and a clash
// at the last step keeps the code.
struct UsernameCheckTests {
    @Test func readsTheServersAnswer() {
        #expect(UsernameCheck(UsernameAvailability(available: true, message: nil, suggestions: [])) == .available)
        let taken = UsernameCheck(UsernameAvailability(available: false, message: "That username is taken.", suggestions: ["andre_27"]))
        #expect(taken == .taken(message: "That username is taken.", suggestions: ["andre_27"]))
        #expect(taken.isTaken)
        #expect(UsernameCheck(nil) == .unknown)
        #expect(APIEndpoint.usernameAvailable.requiresAuth == false)
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct UsernameCheckFlowTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        @Test func aTakenNameStopsTheCodeBeingSent() async {
            StubURLProtocol.stub("GET", "/auth/username-available", body: #"{"available":false,"reason":"taken","message":"That username is taken.","suggestions":["andre_27"]}"#)
            let vm = AuthViewModel()
            vm.mode = .signup
            vm.signupStatus = SignupStatus(mode: "open", cap: 200, remaining: 150, inviteRequired: false)
            vm.email = "a@b.com"
            vm.username = "andre"

            await vm.checkUsername()
            await vm.sendOTPCode(authManager: AuthManager())

            #expect(vm.nameCheck.isTaken)
            #expect(vm.errorMessage == "That username is taken.")
            #expect(!StubURLProtocol.calls.contains("POST /auth/send-code"))
        }

        @Test func aFailedCheckNeverBlocks() async {
            let vm = AuthViewModel()
            vm.username = "newfan"
            await vm.checkUsername()
            #expect(vm.nameCheck == .unknown)
        }

        @Test func aLateClashKeepsTheCodeForAnotherName() async {
            StubURLProtocol.stub("POST", "/auth/verify-code", status: 409, body: #"{"message":"That username is taken.","reason":"username_taken"}"#)
            let vm = AuthViewModel()
            vm.mode = .signup
            vm.email = "a@b.com"
            vm.username = "andre"
            vm.code = "123456"

            await vm.verifyOTPCode(authManager: AuthManager())

            #expect(vm.usernameTakenAtVerify)
            #expect(vm.errorMessage == "That username was just taken. Pick another and finish with the same code.")
        }
    }
}

import SwiftUI

/// Passwordless sign-up.
///
/// Was a username/email/password/confirm form posting to `/users/register`
/// and then `/users/login`. The app no longer calls either route (deleting
/// them backend-side is the follow-up), and neither was reachable from the
/// UI anyway — nothing ever presented this view, which meant an
/// approved waitlist user with an invite code had **no way to create an
/// account in the app at all**. They had to sign up on the web first.
///
/// Same two-step shape as `LoginView`: collect details, get a code, verify.
/// The account is created by the verify call itself — the backend inserts
/// the user when a username and invite code arrive alongside the code, so
/// there's no separate register round trip.
struct RegisterView: View {
    @Environment(AuthManager.self) private var authManager
    @State private var viewModel: AuthViewModel
    @State private var invite: InviteInfo?
    @FocusState private var focusedField: Field?

    /// From an invite link (onstanbox.com/i/CODE): filled in, and the screen
    /// says who invited them.
    private let linkInviteCode: String?

    init(inviteCode: String? = nil) {
        let vm = AuthViewModel()
        if let inviteCode { vm.inviteCode = inviteCode }
        _viewModel = State(initialValue: vm)
        linkInviteCode = inviteCode
    }

    private enum Field { case email, username, invite, code }

    var body: some View {
        ZStack {
            Color.Theme.bgBase.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    Spacer().frame(height: 20)

                    Text(viewModel.otpStep == .email ? "Join StanBox" : "Confirm your email")
                        .font(.title.bold())
                        .foregroundStyle(Color.Theme.textPrimary)

                    if let invite, viewModel.otpStep == .email {
                        Label(invite.headline, systemImage: "envelope.open.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.Theme.contrast)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.Theme.bgCard, in: Capsule())
                    }

                    Text(viewModel.otpStep == .code
                         ? "We sent a 6-digit code to \(viewModel.email)."
                         : linkInviteCode != nil
                            ? "Pick a username and enter your email. We'll send you a 6-digit code to finish."
                            : viewModel.inviteRequired
                            ? "Use the email you joined the waitlist with and the invite code we emailed you when you were approved."
                            : "Build your Top 20 and shape the rankings. We'll email you a 6-digit code to finish.")
                        .font(.subheadline)
                        .foregroundStyle(Color.Theme.textSecondary)
                        .multilineTextAlignment(.center)


                    if let error = viewModel.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)

                        // When it's invite-only, the usual cause is skipping the
                        // waitlist, so give the way out right where the error is.
                        if viewModel.inviteRequired {
                            NavigationLink {
                                WaitlistView()
                            } label: {
                                Text("Not on the waitlist yet? Join it first →")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.Theme.accentLight)
                            }
                        }
                    }

                    if let info = viewModel.infoMessage {
                        Text(info)
                            .font(.footnote)
                            .foregroundStyle(Color.Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }

                    if viewModel.otpStep == .email {
                        detailsForm
                    } else {
                        codeForm
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            viewModel.mode = .signup
            if viewModel.otpStep == .email { focusedField = .email }
        }
        .task { await viewModel.loadSignupStatus() }
        .task {
            guard let code = linkInviteCode else { return }
            invite = try? await APIClient.shared.request(endpoint: .invite(code: code))
        }
        // Check the username after a short pause in typing.
        .task(id: viewModel.username) {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await viewModel.checkUsername()
        }
    }

    private var detailsForm: some View {
        VStack(spacing: 16) {
            field("Email", text: $viewModel.email, focus: .email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)

            field("Username", text: $viewModel.username, focus: .username)
                .textContentType(.username)
            usernameStatus

            // Shown when it's needed, or when a link filled it in.
            if viewModel.inviteRequired || linkInviteCode != nil {
                field("Invite code", text: $viewModel.inviteCode, focus: .invite)
                    .textInputAutocapitalization(.characters)
            }

            Button {
                Task { await viewModel.sendOTPCode(authManager: authManager) }
            } label: {
                HStack {
                    if viewModel.isLoading { ProgressView().tint(.white) }
                    Text(viewModel.isLoading ? "Sending…" : "Send code")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(14)
                .background(Color.Theme.contrast)
                .foregroundStyle(Color.Theme.bgBase)
                .cornerRadius(8)
            }
            .disabled(viewModel.isLoading || !detailsComplete)
        }
    }

    /// "✓ available", or "taken" with free alternatives to tap.
    @ViewBuilder
    private var usernameStatus: some View {
        switch viewModel.nameCheck {
        case .available:
            Text("✓ \(viewModel.username.trimmingCharacters(in: .whitespaces)) is available")
                .font(.footnote)
                .foregroundStyle(Color.Theme.contrast)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .taken(let message, let suggestions):
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
                if !suggestions.isEmpty {
                    HStack(spacing: 6) {
                        Text("Try:").font(.footnote).foregroundStyle(Color.Theme.textSecondary)
                        ForEach(suggestions, id: \.self) { name in
                            Button(name) { viewModel.username = name }
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.Theme.bgInput)
                                .clipShape(Capsule())
                                .foregroundStyle(Color.Theme.accentLight)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .unknown:
            EmptyView()
        }
    }

    private var codeForm: some View {
        VStack(spacing: 16) {
            if viewModel.usernameTakenAtVerify {
                field("New username", text: $viewModel.username, focus: .username)
                    .textContentType(.username)
                usernameStatus
            }

            TextField("123456", text: $viewModel.code)
                .textFieldStyle(.plain)
                .padding(12)
                .background(Color.Theme.bgInput)
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.Theme.borderDefault, lineWidth: 1)
                )
                .foregroundStyle(Color.Theme.textPrimary)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focusedField, equals: .code)
                .onChange(of: viewModel.code) { _, newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(6))
                    if digits != newValue { viewModel.code = digits }
                }
                .onAppear { focusedField = .code }

            Button {
                Task { await viewModel.verifyOTPCode(authManager: authManager) }
            } label: {
                HStack {
                    if viewModel.isLoading { ProgressView().tint(.white) }
                    Text(viewModel.isLoading ? "Creating account…" : "Create account")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(14)
                .background(Color.Theme.contrast)
                .foregroundStyle(Color.Theme.bgBase)
                .cornerRadius(8)
            }
            .disabled(viewModel.isLoading || viewModel.code.count != 6
                      || (viewModel.usernameTakenAtVerify && viewModel.nameCheck.isTaken))

            Button {
                Task { await viewModel.sendOTPCode(authManager: authManager, silent: true) }
            } label: {
                Text(viewModel.resendCooldown > 0
                     ? "Resend in \(viewModel.resendCooldown)s"
                     : "Resend code")
                    .font(.subheadline)
                    .foregroundStyle(viewModel.resendCooldown > 0
                                     ? Color.Theme.textSecondary
                                     : Color.Theme.accent)
            }
            .disabled(viewModel.resendCooldown > 0 || viewModel.isLoading)

            Button("Use different details") { viewModel.backToEmailStep() }
                .font(.subheadline)
                .foregroundStyle(Color.Theme.textSecondary)
        }
    }

    private var detailsComplete: Bool {
        !viewModel.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !viewModel.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !viewModel.nameCheck.isTaken
            && (!viewModel.inviteRequired
                || !viewModel.inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private func field(
        _ placeholder: String,
        text: Binding<String>,
        focus: Field
    ) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .padding(12)
            .background(Color.Theme.bgInput)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.Theme.borderDefault, lineWidth: 1)
            )
            .foregroundStyle(Color.Theme.textPrimary)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .focused($focusedField, equals: focus)
    }
}

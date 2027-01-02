import Foundation
import Testing
@testable import NineByFour

// Story 67: verified artists share a track of their own in a group chat
// (nineByFourApi #221). JSON shapes are the API's.

private let trackMessageJSON = #"""
{"id":90,"group_id":1,"sender_id":5,"kind":"audio","content":"shared a track: Midnight Run","share_type":null,"share_id":null,
 "created_at":"2027-01-02T16:09:00.000Z","sender_username":"mojo","sender_image":null,"share":null,
 "track":{"title":"Midnight Run","duration_seconds":201,"artist_id":12,"artist_name":"MOJO","artist_image":"https://i.scdn.co/x.jpg"}}
"""#

private let pageJSON = #"""
{"messages":[
 {"id":21,"group_id":1,"sender_id":4,"kind":"audio","content":"shared a track: Old Demo","created_at":"2027-01-02T16:00:00.000Z",
  "sender_username":"fanone","share":null,"track":{"title":"Old Demo","duration_seconds":90,"artist_id":7,"artist_name":"Fan One","artist_image":null}},
 \#(trackMessageJSON)
],"has_more":false}
"""#

private let signatureJSON = #"""
{"upload_url":"https://api.cloudinary.com/api/v1_1/demo/video/upload","api_key":"key","signature":"sig","timestamp":1,
 "folder":"group-audio/1/4","public_id":"track_1","type":"authenticated","allowed_formats":"mp3,m4a,wav,aac",
 "max_bytes":52428800,"max_seconds":900}
"""#

/// A request's JSON body, whether URLSession kept it as data or a stream.
private func jsonBody(_ request: URLRequest) -> [String: String]? {
    var data = request.httpBody
    if data == nil, let stream = request.httpBodyStream {
        stream.open(); defer { stream.close() }
        var d = Data(); var buf = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable { let n = stream.read(&buf, maxLength: 1024); if n <= 0 { break }; d.append(buf, count: n) }
        data = d
    }
    return data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] }
}

private func decode<T: Decodable>(_ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

@MainActor
struct GroupTrackTests {
    @Test func decodesATrackMessage() throws {
        let m: GroupMessage = try decode(trackMessageJSON)
        #expect(m.isTrack)
        #expect(m.track?.title == "Midnight Run")
        #expect(m.track?.artistName == "MOJO")
        #expect(m.track?.durationText == "3:21")
    }

    @Test func oldMessagesStillDecodeWithoutATrack() throws {
        let m: GroupMessage = try decode(#"{"id":1,"kind":"text","content":"yo","created_at":"x"}"#)
        #expect(m.track == nil)
        #expect(!m.isTrack)
    }

    @Test func knowsAVerifiedArtistFromMe() throws {
        let artist: User = try decode(#"{"user_id":4,"username":"mojo","artist_id":12}"#)
        #expect(artist.isVerifiedArtist)
        let fan: User = try decode(#"{"user_id":5,"username":"fan","artist_id":null}"#)
        #expect(!fan.isVerifiedArtist)
        // Kept when the signed-in user is saved and read back.
        let again: User = try decode(String(decoding: try JSONEncoder().encode(artist), as: UTF8.self))
        #expect(again.artistId == 12)
    }

    @Test func checksFilesBeforeUploading() {
        #expect(GroupTrackLimits.problem(fileName: "a.M4A", bytes: 10) == nil)
        #expect(GroupTrackLimits.problem(fileName: "a.flac", bytes: 10)?.contains("MP3") == true)
        #expect(GroupTrackLimits.problem(fileName: "a.mp3", bytes: 51 * 1024 * 1024)?.contains("50 MB") == true)
        #expect(GroupTrackLimits.title(fromFileName: "Late_Night (demo).wav") == "Late Night (demo)")
        #expect(GroupTrackLimits.mimeType(fileName: "x.m4a") == "audio/mp4")
    }

    @Test func routes() {
        #expect(APIEndpoint.groupTrackSignature(id: 1).path == "/groups/1/track/signature")
        #expect(APIEndpoint.groupTrackSignature(id: 1).method == .POST)
        #expect(APIEndpoint.shareGroupTrack(id: 1).path == "/groups/1/track")
        #expect(APIEndpoint.shareGroupTrack(id: 1).method == .PUT)
        #expect(APIEndpoint.removeGroupTrack(id: 1).method == .DELETE)
        #expect(APIEndpoint.groupTrackStream(groupId: 1, messageId: 90).path == "/groups/1/messages/90/stream")
        #expect(APIEndpoint.groupTrackStream(groupId: 1, messageId: 90).requiresAuth)
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct GroupTrackRequestTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
        }

        private func signedIn<T>(_ work: () async throws -> T) async rethrows -> T {
            let before = KeychainHelper.shared.getToken()
            KeychainHelper.shared.saveToken("test-token")
            defer { if let before { KeychainHelper.shared.saveToken(before) } else { KeychainHelper.shared.deleteToken() } }
            return try await work()
        }

        private func loaded() async -> GroupChatViewModel {
            StubURLProtocol.stub("GET", "/groups/1/messages", body: pageJSON)
            StubURLProtocol.stub("POST", "/groups/1/read", body: #"{"unread_count":0}"#)
            let vm = GroupChatViewModel(groupId: 1)
            await signedIn { await vm.loadLatest() }
            return vm
        }

        @Test func sharesPrivatelyAndSwapsOutTheOldOne() async throws {
            let vm = await loaded()
            #expect(vm.myTrack(userId: 4)?.track?.title == "Old Demo")
            StubURLProtocol.stub("POST", "/groups/1/track/signature", body: signatureJSON)
            StubURLProtocol.stub("POST", "/v1_1/demo/video/upload", body: #"{"public_id":"group-audio/1/4/track_1"}"#)
            let newMessage = trackMessageJSON
                .replacingOccurrences(of: #""id":90"#, with: #""id":95"#)
                .replacingOccurrences(of: #""sender_id":5"#, with: #""sender_id":4"#)
                .replacingOccurrences(of: "Midnight Run", with: "New Single")
            StubURLProtocol.stub("PUT", "/groups/1/track", status: 201, body: #"{"message":\#(newMessage),"replaced_message_id":21}"#)

            try await signedIn {
                try await vm.shareTrack(data: Data(repeating: 1, count: 100), fileName: "New_Single.mp3", title: " New Single ")
            }

            #expect(StubURLProtocol.calls.suffix(3) == ["POST /groups/1/track/signature", "POST /v1_1/demo/video/upload", "PUT /groups/1/track"])
            let upload = try #require(StubURLProtocol.requests.first { $0.url?.host == "api.cloudinary.com" })
            // Never the StanBox login token to another site.
            #expect(upload.value(forHTTPHeaderField: "Authorization") == nil)
            #expect(upload.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data") == true)
            let put = try #require(StubURLProtocol.requests.last)
            #expect(jsonBody(put) == ["public_id": "group-audio/1/4/track_1", "title": "New Single"])
            #expect(vm.messages.map(\.id) == [90, 95])
            #expect(vm.myTrack(userId: 4)?.track?.title == "New Single")
        }

        @Test func refusesAFileThatIsntAudioWithoutUploading() async {
            let vm = await loaded()
            let count = StubURLProtocol.calls.count
            await #expect(throws: GroupTrackError("The track must be an MP3, M4A, WAV or AAC file.")) {
                try await vm.shareTrack(data: Data([1]), fileName: "cover.png", title: "x")
            }
            #expect(StubURLProtocol.calls.count == count)
        }

        @Test func showsTheServersReason() async {
            let vm = await loaded()
            StubURLProtocol.stub("POST", "/groups/1/track/signature", status: 403, body: #"{"message":"Only verified artists can share tracks."}"#)
            await #expect(throws: GroupTrackError("Only verified artists can share tracks.")) {
                try await signedIn { try await vm.shareTrack(data: Data([1]), fileName: "a.mp3", title: "x") }
            }
        }

        @Test func takesYourTrackDown() async throws {
            let vm = await loaded()
            StubURLProtocol.stub("DELETE", "/groups/1/track", body: #"{"removed_message_id":21}"#)
            try await signedIn { try await vm.takeDownTrack() }
            #expect(vm.messages.map(\.id) == [90])
        }

        @Test func playsThroughASignedLinkWithNoPublicAnchor() async throws {
            let vm = await loaded()
            StubURLProtocol.stub("GET", "/groups/1/messages/90/stream",
                                 body: #"{"url":"https://res.cloudinary.com/demo/video/authenticated/s--x--/t.mp3","expires_at":1798910000,"format":"mp3"}"#)
            let message = try #require(vm.messages.first { $0.id == 90 })
            let track = try await signedIn { try await vm.nowPlaying(message) }
            #expect(track.id == "group-track-90")
            #expect(track.title == "Midnight Run")
            #expect(track.subtitle == "MOJO")
            #expect(track.audioUrl.absoluteString.hasSuffix("t.mp3"))
            #expect(track.commentAnchor == nil)
            #expect(track.audioUrlExpiresAt == Date(timeIntervalSince1970: 1798910000))
            #expect(track.refreshAudioUrl != nil)
        }
    }
}

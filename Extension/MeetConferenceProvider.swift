import EventKit

/// Adds "Google Meet" to the Location or Video Call list in Calendar.
class MeetConferenceProvider: EKVirtualConferenceProvider {
    private let roomID = "google-meet"

    override func fetchAvailableRoomTypes() async throws -> [EKVirtualConferenceRoomTypeDescriptor] {
        [EKVirtualConferenceRoomTypeDescriptor(title: "Google Meet", identifier: roomID)]
    }

    override func fetchVirtualConference(identifier: EKVirtualConferenceRoomTypeIdentifier) async throws -> EKVirtualConferenceDescriptor {
        let url = try await GoogleAPI.createMeeting()
        return EKVirtualConferenceDescriptor(
            title: "Google Meet",
            urlDescriptors: [EKVirtualConferenceURLDescriptor(title: "Join with Google Meet", url: url)],
            conferenceDetails: "Join with Google Meet: \(url.absoluteString)"
        )
    }
}

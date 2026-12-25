import Observation

@MainActor @Observable
final class AppModel {
    var lastLine = ""

    func submit(_ text: String) {
        lastLine = text
    }
}

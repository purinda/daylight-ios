/// Why a computer's desktop couldn't be opened.
public enum DesktopError: Error, Equatable, Sendable {
    /// The computer couldn't be found, or couldn't prove who it is, or
    /// doesn't accept this device. Nothing was started there.
    case host(GameStreamError)
    /// The computer is running an application other than its desktop.
    case otherAppRunning
    /// The computer was found, but its desktop didn't start.
    case didNotStart(Cause)

    public enum Cause: Equatable, Sendable {
        /// Its list has no application named Desktop, or more than one.
        case noDesktop
        /// It can't send a picture this device can show, or not at the size
        /// that was asked for.
        case unsupported
        case invalidReply
        /// It was asked to start, and no answer came.
        case noAnswer
        /// It refused, with this status.
        case refused(Int)
        /// The streaming library couldn't connect, at this stage of its own
        /// and with this code.
        case library(stage: Int32, code: Int32)
        /// It ended before its first picture, with the library's code.
        case ended(Int32)
    }
}

extension DesktopError {
    /// What a failure means once the computer was asked to start.
    init(starting error: GameStreamError) {
        switch error {
        case .unreachable, .timedOut: self = .didNotStart(.noAnswer)
        case .refused(let status): self = .didNotStart(.refused(status))
        case .invalidReply: self = .didNotStart(.invalidReply)
        default: self = .host(error)
        }
    }
}

// Shared tracking-state presentation for the menu and visualizer.

import SwiftUI

enum TrackingStatus {
    case disconnected
    case paused
    case waiting
    case lookingAway
    case active

    init(isConnected: Bool, isActive: Bool, isReceivingData: Bool, isLookingAway: Bool) {
        if !isConnected {
            self = .disconnected
        } else if !isActive {
            self = .paused
        } else if !isReceivingData {
            self = .waiting
        } else if isLookingAway {
            self = .lookingAway
        } else {
            self = .active
        }
    }

    var menuLabel: String {
        switch self {
        case .disconnected: "AirPods Not Connected"
        case .paused: "Head Tracking Paused"
        case .waiting: "Waiting for Motion..."
        case .lookingAway: "Looking Away (Paused)"
        case .active: "Tracking Active"
        }
    }

    var systemImage: String {
        switch self {
        case .disconnected: "airpodspro"
        case .paused: "pause.circle"
        case .waiting: "hourglass"
        case .lookingAway: "eye.slash"
        case .active: "checkmark.circle.fill"
        }
    }

    /// Dimmed menu styling for the not-usable states
    var menuColor: Color? {
        switch self {
        case .disconnected, .lookingAway: .secondary
        case .paused, .waiting, .active: nil
        }
    }

    var shortLabel: String {
        switch self {
        case .disconnected: "AirPods not connected"
        case .paused: "Tracking paused"
        case .waiting: "Waiting for motion..."
        case .lookingAway: "Looking away"
        case .active: "Tracking active"
        }
    }

    var color: Color {
        switch self {
        case .disconnected, .lookingAway: .orange
        case .paused, .waiting: .secondary
        case .active: .green
        }
    }
}

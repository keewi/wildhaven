import Foundation
import WildCore

/// Guests and staff. `GuestSystem` spawns, moves and serves guests; `StaffSystem` runs keepers and
/// maintenance workers. Both keep only derived, rebuildable caches outside `GameWorld`, so loading a save works.
public enum PeopleModule {
    public static func systems() -> [GameSystem] { [GuestSystem(), StaffSystem()] }
}

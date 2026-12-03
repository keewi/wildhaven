import SwiftUI
import WildArt
import WildCore

/// Everyone on the payroll: what each is doing, who looks after which enclosure, and gaps in cover.
struct StaffPanel: View {
    let env: HUDEnv

    var body: some View {
        let w = env.world
        let staff = w.staff.values.sorted { ($0.role.rawValue, $0.name) < ($1.role.rawValue, $1.name) }
        let payroll = staff.reduce(0) { $0 + $1.role.salaryPerMonth }
        let uncovered = Self.enclosuresWithoutKeeper(w)
        VStack(alignment: .leading, spacing: 10) {
            PanelHeader(title: "Staff",
                        subtitle: staff.isEmpty ? "Nobody hired yet" : "\(staff.count) on staff · \(Fmt.money(payroll)) / month",
                        icon: .staff) {
                env.ui.close(session: env.session)
            }
            if !uncovered.isEmpty {
                Notice(text: "No keeper looks after \(Self.list(uncovered.map(\.name))). Hire one, or assign a keeper there.",
                       bad: true)
            }
            if !w.animals.isEmpty, !staff.contains(where: { $0.role == .maintenance }), !w.fences.isEmpty {
                Notice(text: "No maintenance worker: fences will wear out and litter will pile up.", bad: false)
            }
            HUDScroll(maxHeight: 360) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(StaffRole.allCases, id: \.self) { role in
                        let people = staff.filter { $0.role == role }
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(role.displayName + (people.count == 1 ? "" : "s")).hudText(12, weight: .bold)
                                Text("\(people.count)").hudText(11).foregroundStyle(Theme.inkFaint).monospacedDigit()
                                Spacer()
                                Button { env.send(.hireStaff(role, at: nil)) } label: {
                                    Label("Hire", systemImage: "plus").labelStyle(.titleAndIcon)
                                }
                                .buttonStyle(.hud(.ghost))
                                .help("Hire a \(role.displayName.lowercased()) for \(Fmt.money(role.salaryPerMonth)) / month")
                            }
                            if people.isEmpty {
                                Text(role.blurb).hudText(11).foregroundStyle(Theme.inkFaint).padding(.leading, 2)
                            }
                            ForEach(people) { s in StaffRow(env: env, staff: s) }
                        }
                    }
                }
            }
            Text("Click someone to find them on the map, assign enclosures or let them go.")
                .hudText(10.5).foregroundStyle(Theme.inkFaint)
        }
        .padding(14)
        .frame(width: 360)
        .paintedPanel(radius: 16)
    }

    /// Enclosures with animals that no keeper covers (a keeper with no assignments covers every enclosure).
    static func enclosuresWithoutKeeper(_ w: GameWorld) -> [Enclosure] {
        let keepers = w.staff.values.filter { $0.role == .keeper }
        if keepers.contains(where: { $0.assignedEnclosures.isEmpty }) { return [] }
        let covered = Set(keepers.flatMap(\.assignedEnclosures))
        let occupied = Set(w.animals.values.compactMap(\.enclosureId))
        return w.enclosures.values.filter { occupied.contains($0.id) && !covered.contains($0.id) }.sorted { $0.name < $1.name }
    }

    static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default: return names.dropLast().joined(separator: ", ") + " and \(names.last!)"
        }
    }
}

private struct Notice: View {
    let text: String
    let bad: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10.5))
                .foregroundStyle(bad ? Theme.clay : Theme.sun).padding(.top, 1)
            Text(text).hudText(11).fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(Theme.well.opacity(0.7)))
    }
}

private struct StaffRow: View {
    let env: HUDEnv
    let staff: Staff
    @State private var hovered = false

    var body: some View {
        let s = staff
        let w = env.world
        let task = WorldQuery.taskDescription(s.task, world: w)
        let idle = s.task == nil || s.task == .wander
        let selected = env.session.selection == .staff(s.id)
        HStack(spacing: 8) {
            SpriteThumb(key: .person(.staff(s.role), pose: .stand, frame: 0), size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.name).hudText(12, weight: .semibold)
                HStack(spacing: 4) {
                    Circle().fill(idle ? Theme.inkFaint : Theme.leaf).frame(width: 6, height: 6)
                    Text(task).hudText(10.5).foregroundStyle(Theme.inkSoft).lineLimit(1)
                }
                if s.role == .keeper {
                    Text(assignment(s, w)).hudText(10).foregroundStyle(Theme.inkFaint).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "scope").font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(hovered ? Theme.leafDark : Theme.inkFaint)
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 9)
            .fill(selected ? Theme.leafLight.opacity(0.6) : hovered ? Theme.well.opacity(0.7) : .clear))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture { env.select(.staff(s.id), focus: true) }
        .help("Show \(s.name) on the map")
    }

    private func assignment(_ s: Staff, _ w: GameWorld) -> String {
        if s.assignedEnclosures.isEmpty { return "Looks after every enclosure" }
        let names = s.assignedEnclosures.compactMap { w.enclosures[$0]?.name }.sorted()
        return "Looks after " + (names.isEmpty ? "nothing (enclosure removed)" : StaffPanel.list(names))
    }
}

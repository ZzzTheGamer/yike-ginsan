import SwiftUI

// The grid uses wall-clock positions, while stored task durations use elapsed minutes.
struct WeekGridScale {
    static let hourHeight: CGFloat = 64
    static let rail: CGFloat = 55
    static let height = hourHeight * 24
    let calendar: Calendar
    let monday: Date
    let days: [Date]

    init(weekStart: Date, calendar: Calendar = .autoupdatingCurrent) {
        self.calendar = calendar
        let start = calendar.startOfDay(for: weekStart)
        let daysAfterMonday = (calendar.component(.weekday, from: start) + 5) % 7
        let first = calendar.date(byAdding: .day, value: -daysAfterMonday, to: start)!
        monday = first
        days = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: first)! }
    }

    func nextDay(_ day: Date) -> Date {
        calendar.date(byAdding: .day, value: 1, to: day)!
    }

    func minute(_ date: Date) -> Double {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) + Double(parts.second ?? 0) / 60
    }

    func date(day: Date, minute: Int) -> Date {
        if minute >= 1440 { return nextDay(day) }
        let value = max(0, minute)
        return calendar.date(bySettingHour: value / 60, minute: value % 60, second: 0, of: day,
                             matchingPolicy: .nextTimePreservingSmallerComponents) ?? day
    }

    func dayIndex(x: CGFloat, width: CGFloat) -> Int {
        let dayWidth = max(1, (width - Self.rail) / 7)
        return max(0, min(6, Int(floor((x - Self.rail) / dayWidth))))
    }

    func pointDate(_ point: CGPoint, width: CGFloat, rounding: FloatingPointRoundingRule) -> Date {
        let day = days[dayIndex(x: point.x, width: width)]
        let y = rounding == .down ? point.y + 2 : point.y
        let quarter = (y / Self.hourHeight * 4).rounded(rounding)
        let limit = rounding == .down ? 95 : 96
        let minute = Int(min(CGFloat(limit), max(0, quarter))) * 15
        return date(day: day, minute: minute)
    }

    func creation(from anchor: CGPoint, to point: CGPoint, width: CGFloat) -> (start: Date, minutes: Int) {
        let start = pointDate(anchor, width: width, rounding: .down)
        if hypot(point.x - anchor.x, point.y - anchor.y) < 4 { return (start, 30) }
        let end = pointDate(point, width: width, rounding: .toNearestOrAwayFromZero)
        let minutes = min(7 * 1440, max(15, Int(abs(end.timeIntervalSince(start)) / 60)))
        return (end < start ? start.addingTimeInterval(-Double(minutes) * 60) : start, minutes)
    }

    func movedStart(_ original: Date, from anchor: CGPoint, to point: CGPoint, width: CGFloat) -> Date {
        let dayDelta = dayIndex(x: point.x, width: width) - dayIndex(x: anchor.x, width: width)
        let shiftedDay = calendar.date(byAdding: .day, value: dayDelta, to: original)!
        let minuteDelta = (point.y - anchor.y) / Self.hourHeight * 60
        let targetMinute = Int(((minute(original) + minuteDelta) / 15).rounded()) * 15
        let offset = Int(floor(Double(targetMinute) / 1440))
        let targetDay = calendar.date(byAdding: .day, value: offset, to: shiftedDay)!
        return date(day: targetDay, minute: targetMinute - offset * 1440)
    }
}

enum WeekGridEvent {
    case plan(PlannedBlock)
    case history(FinishedBlock)

    var id: String {
        switch self {
        case .plan(let block): return "p" + block.id.uuidString
        case .history(let block): return "h" + block.id.uuidString
        }
    }
    var task: String {
        switch self {
        case .plan(let block): return block.task
        case .history(let block): return block.task
        }
    }
    var start: Date {
        switch self {
        case .plan(let block): return block.startsAt
        case .history(let block): return block.startedAt
        }
    }
    var end: Date {
        switch self {
        case .plan(let block): return block.endsAt
        case .history(let block): return block.endedAt
        }
    }
    var done: Bool {
        switch self {
        case .plan(let block): return block.completedAt != nil
        case .history(let block): return block.completed
        }
    }
    var isHistory: Bool {
        if case .history = self { return true }
        return false
    }
}

struct WeekGridPiece: Identifiable {
    let event: WeekGridEvent
    let day: Int
    let top: CGFloat
    let height: CGFloat
    var lane = 0
    var laneCount = 1
    var id: String { "\(event.id)-\(day)" }
}

extension WeekGridScale {
    func canResize(_ piece: WeekGridPiece) -> Bool {
        guard case .plan(let plan) = piece.event else { return false }
        return plan.endsAt <= nextDay(days[piece.day])
    }

    func hitsResizeEdge(_ piece: WeekGridPiece, localY: CGFloat) -> Bool {
        canResize(piece) && localY >= piece.height - min(7, piece.height / 3)
    }

    func edit(_ piece: WeekGridPiece, from anchor: CGPoint, to point: CGPoint, width: CGFloat) -> (start: Date, minutes: Int)? {
        guard case .plan(let plan) = piece.event else { return nil }
        if hitsResizeEdge(piece, localY: anchor.y - piece.top) {
            guard abs(point.y - anchor.y) >= 4 else { return nil }
            let verticalPoint = CGPoint(x: anchor.x, y: point.y)
            let end = movedStart(plan.endsAt, from: anchor, to: verticalPoint, width: width)
            let minutes = Int((end.timeIntervalSince(plan.startsAt) / 60).rounded())
            return (plan.startsAt, min(7 * 1440, max(15, minutes)))
        }
        return (movedStart(plan.startsAt, from: anchor, to: point, width: width), plan.minutes)
    }

    func frame(start: Date, end: Date, dayIndex: Int) -> (top: CGFloat, height: CGFloat)? {
        let day = days[dayIndex], tomorrow = nextDay(day)
        let end = max(start.addingTimeInterval(1), end)
        guard start < tomorrow, end > day else { return nil }
        let first = start <= day ? 0 : minute(start)
        let last = end >= tomorrow ? 1440 : minute(end)
        let actualHeight: CGFloat = CGFloat(max(0, last - first)) / 60 * Self.hourHeight
        let height = min(Self.height, max(15, actualHeight))
        return (min(first / 60 * Self.hourHeight, Self.height - height), height)
    }

    func pieces(_ events: [WeekGridEvent]) -> [WeekGridPiece] {
        let weekEnd = nextDay(days[6])
        let visible = events.filter { $0.start < weekEnd && max($0.start.addingTimeInterval(1), $0.end) > monday }
        var result: [WeekGridPiece] = []
        for day in days.indices {
            let segments = visible.compactMap { event -> WeekGridPiece? in
                guard let rect = frame(start: event.start, end: event.end, dayIndex: day) else { return nil }
                return WeekGridPiece(event: event, day: day, top: rect.top, height: rect.height)
            }.sorted {
                if $0.top != $1.top { return $0.top < $1.top }
                if $0.height != $1.height { return $0.height > $1.height }
                return $0.id < $1.id
            }
            var cluster: [WeekGridPiece] = []
            var laneEnds: [CGFloat] = []
            func flush() {
                for var item in cluster {
                    item.laneCount = laneEnds.count
                    result.append(item)
                }
                cluster.removeAll(keepingCapacity: true)
                laneEnds.removeAll(keepingCapacity: true)
            }
            for var piece in segments {
                if let latest = laneEnds.max(), latest <= piece.top { flush() }
                let lane = laneEnds.firstIndex(where: { $0 <= piece.top }) ?? laneEnds.count
                piece.lane = lane
                let end = piece.top + piece.height
                if lane == laneEnds.count { laneEnds.append(end) } else { laneEnds[lane] = end }
                cluster.append(piece)
            }
            flush()
        }
        return result
    }
}

private struct CalendarDragPreview {
    let start: Date
    let minutes: Int
    let task: String?
    let movingID: UUID?
    var end: Date { start.addingTimeInterval(TimeInterval(minutes) * 60) }
}

private struct WeekGridOrigin: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct WeekGrid: View {
    let weekStart: Date
    let plans: [PlannedBlock]
    let history: [FinishedBlock]
    let selection: Date?
    let onCreate: (Date, Int) -> Void
    let onOpen: (PlannedBlock) -> Void
    let onHistory: (FinishedBlock) -> Void
    let onMove: (PlannedBlock, Date, Int) -> Void

    @State private var preview: CalendarDragPreview?
    @State private var canvasTop: CGFloat = 0
    @State private var hoveredEdge: String?
    @State private var lastGridChoice: Date?
    @Namespace private var gridSpace
    private let hourHeight = WeekGridScale.hourHeight
    private let rail = WeekGridScale.rail
    private let blue = Color(red: 0.16, green: 0.36, blue: 0.57)
    private let planFill = Color(red: 0.86, green: 0.92, blue: 0.975)
    private let doneFill = Color(red: 0.86, green: 0.935, blue: 0.91)
    private let historyFill = Color(red: 0.92, green: 0.93, blue: 0.94)

    var body: some View {
        let scale = WeekGridScale(weekStart: weekStart)
        let events = plans.map(WeekGridEvent.plan) + history.map(WeekGridEvent.history)
        let pieces = scale.pieces(events)
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            GeometryReader { geometry in
                                grid(scale: scale, width: geometry.size.width, pieces: pieces)
                                    .preference(key: WeekGridOrigin.self, value: geometry.frame(in: .global).minY)
                            }
                            .frame(height: WeekGridScale.height)
                        } header: {
                            dayHeader(scale).id(-1)
                        }
                    }
                }
                .onPreferenceChange(WeekGridOrigin.self) { canvasTop = $0 }
                .onAppear {
                    let hour = selection.map { Int(scale.minute($0) / 60) } ?? 8
                    DispatchQueue.main.async { proxy.scrollTo(hour - 1, anchor: .top) }
                }
                .onChange(of: selection) { date in
                    guard let date, scale.days.contains(where: { scale.calendar.isDate($0, inSameDayAs: date) }) else { return }
                    let chosenInGrid = date == lastGridChoice
                    lastGridChoice = nil
                    guard !chosenInGrid else { return }
                    let y = canvasTop + CGFloat(scale.minute(date)) / 60 * hourHeight
                    let visible = viewport.frame(in: .global)
                    if y < visible.minY + 52 || y > visible.maxY - 30 {
                        proxy.scrollTo(Int(scale.minute(date) / 60) - 1, anchor: .top)
                    }
                }
            }
        }
        .onChange(of: weekStart) { _ in preview = nil }
        .background(Ink.card)
    }

    private func dayHeader(_ scale: WeekGridScale) -> some View {
        HStack(spacing: 0) {
            Text("时间").font(.system(size: 10, weight: .semibold)).foregroundStyle(Ink.muted)
                .frame(width: rail)
            ForEach(scale.days, id: \.self) { date in
                let today = scale.calendar.isDateInToday(date)
                let selected = selection.map { scale.calendar.isDate($0, inSameDayAs: date) } ?? false
                VStack(spacing: 1) {
                    Text(localDate(date, "EE")).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(today ? Ink.teal : Ink.muted)
                    Text(verbatim: localDate(date, "d"))
                        .font(.system(size: 17, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(today ? Color.white : Ink.ink)
                        .frame(minWidth: 31, minHeight: 25)
                        .background(today ? Ink.teal : selected ? planFill : Color.clear, in: Capsule())
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(localDate(date, "M月d日EEEE") + (today ? "，今天" : ""))
            }
        }
        .frame(height: 52)
        .background(Ink.card)
        .overlay(alignment: .bottom) { Rectangle().fill(Ink.line).frame(height: 1) }
        .zIndex(3)
    }

    private func grid(scale: WeekGridScale, width: CGFloat, pieces: [WeekGridPiece]) -> some View {
        let column = max(1, (width - rail) / 7)
        return ZStack(alignment: .topLeading) {
            Canvas { ctx, size in
                for day in 0..<7 {
                    let x = rail + CGFloat(day) * column
                    if day >= 5 {
                        ctx.fill(Path(CGRect(x: x, y: 0, width: column, height: size.height)), with: .color(Ink.paper.opacity(0.35)))
                    }
                    ctx.fill(Path(CGRect(x: x, y: 0, width: 0.75, height: size.height)), with: .color(Ink.line.opacity(0.85)))
                }
                for half in 0...48 {
                    let y = CGFloat(half) * hourHeight / 2
                    var line = Path()
                    line.move(to: CGPoint(x: rail, y: y))
                    line.addLine(to: CGPoint(x: width, y: y))
                    let full = half.isMultiple(of: 2)
                    ctx.stroke(line, with: .color(Ink.line.opacity(full ? 0.9 : 0.6)), style: StrokeStyle(lineWidth: full ? 0.8 : 0.55, dash: full ? [] : [3, 4]))
                }
            }
            .allowsHitTesting(false)
            VStack(alignment: .trailing, spacing: 0) {
                ForEach(0..<24, id: \.self) { hour in
                    Text(verbatim: String(format: "%02d:00", hour))
                        .font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(Ink.muted)
                        .padding(.trailing, 8).padding(.top, 1)
                        .frame(width: rail, height: hourHeight, alignment: .topTrailing)
                        .id(hour)
                }
            }
            .allowsHitTesting(false)
            Text(verbatim: "24:00")
                .font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(Ink.muted)
                .padding(.trailing, 8).frame(width: rail, height: 14, alignment: .trailing)
                .offset(y: WeekGridScale.height - 14).allowsHitTesting(false)
            Color.clear
                .frame(width: max(1, width - rail), height: WeekGridScale.height)
                .contentShape(Rectangle())
                .gesture(createGesture(scale: scale, width: width))
                .offset(x: rail)
                .accessibilityHidden(true)
            ForEach(pieces) { piece in
                eventCard(piece, scale: scale, column: column, width: width)
            }
            TimelineView(.periodic(from: .now, by: 60)) { context in
                if let index = scale.days.firstIndex(where: { scale.calendar.isDate($0, inSameDayAs: context.date) }) {
                    let y = scale.minute(context.date) * hourHeight / 60
                    HStack(spacing: 0) {
                        Circle().fill(Ink.teal).frame(width: 6, height: 6)
                        Rectangle().fill(Ink.teal).frame(height: 1.5)
                    }
                    .frame(width: column)
                    .offset(x: rail + CGFloat(index) * column, y: y - 3)
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            if let preview {
                ForEach(0..<7, id: \.self) { day in
                    if let rect = scale.frame(start: preview.start, end: preview.end, dayIndex: day) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: "\(localDate(preview.start, "HH:mm"))–\(localDate(preview.end, "HH:mm"))")
                                .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                            if let task = preview.task, rect.height >= 30 {
                                Text(verbatim: task).font(.system(size: 11)).lineLimit(1)
                            }
                        }
                            .foregroundStyle(Ink.ink)
                            .padding(.horizontal, 4).padding(.top, 1)
                            .frame(width: max(1, column - 3), height: rect.height, alignment: .topLeading)
                            .background(Color(red: 0.76, green: 0.90, blue: 0.94).opacity(0.94), in: RoundedRectangle(cornerRadius: 3))
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Ink.teal, style: StrokeStyle(lineWidth: 1.5, dash: [4, 2])))
                            .offset(x: rail + CGFloat(day) * column + 1.5, y: rect.top)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            }
        }
        .frame(width: width, height: WeekGridScale.height, alignment: .topLeading)
        .coordinateSpace(name: gridSpace)
        .clipped()
    }

    private func eventCard(_ piece: WeekGridPiece, scale: WeekGridScale, column: CGFloat, width: CGFloat) -> some View {
        let event = piece.event
        let laneWidth = column / CGFloat(piece.laneCount)
        let accent = event.done ? Ink.teal : event.isHistory ? Ink.muted : blue
        let fill = event.done ? doneFill : event.isHistory ? historyFill : planFill
        let day = scale.days[piece.day]
        let time = (event.start < day ? "00:00" : localDate(event.start, "HH:mm")) + "–"
            + (event.end >= scale.nextDay(day) ? "24:00" : localDate(event.end, "HH:mm"))
        let title = (event.done ? "✓ " : "") + event.task
        let card = VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: title).font(.system(size: 11, weight: .semibold)).lineLimit(piece.height >= 54 ? 2 : 1)
            if piece.height >= 29 {
                Text(verbatim: time).font(.system(size: 9.5, weight: .medium)).monospacedDigit().lineLimit(1)
            }
        }
        .padding(.leading, 5).padding(.trailing, 2).padding(.top, piece.height >= 25 ? 3 : 0)
        .frame(width: max(1, laneWidth - 3), height: max(1, piece.height - 1), alignment: .topLeading)
        .foregroundStyle(accent).background(fill)
        .overlay(alignment: .leading) { Rectangle().fill(accent).frame(width: 2.5) }
        .overlay(alignment: .bottom) {
            if hoveredEdge == piece.id {
                Capsule().fill(accent).frame(width: min(24, max(4, laneWidth / 3)), height: 2)
                    .padding(.bottom, 1).allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            if case .active(let location) = phase, scale.hitsResizeEdge(piece, localY: location.y) {
                if hoveredEdge != piece.id { hoveredEdge = piece.id }
            } else if hoveredEdge == piece.id { hoveredEdge = nil }
        }
        .help("\(event.task)\n\(localDate(event.start, "M月d日 HH:mm")) – \(localDate(event.end, "M月d日 HH:mm"))")
        .accessibilityLabel("\(event.task)，\(time)" + (event.done ? "，已完成" : ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open(event) }
        .gesture(eventGesture(piece, scale: scale, width: width))
        let moving = preview?.movingID.map { "p" + $0.uuidString == event.id } ?? false
        return card.opacity(moving ? 0.45 : 1)
            .offset(x: rail + CGFloat(piece.day) * column + CGFloat(piece.lane) * laneWidth + 1.5, y: piece.top)
    }

    private func open(_ event: WeekGridEvent) {
        lastGridChoice = event.start
        switch event {
        case .plan(let plan): onOpen(plan)
        case .history(let block): onHistory(block)
        }
    }

    private func createGesture(scale: WeekGridScale, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(gridSpace))
            .onChanged { value in
                let draft = scale.creation(from: value.startLocation, to: value.location, width: width)
                preview = CalendarDragPreview(start: draft.start, minutes: draft.minutes, task: nil, movingID: nil)
            }
            .onEnded { value in
                let draft = scale.creation(from: value.startLocation, to: value.location, width: width)
                preview = nil
                lastGridChoice = draft.start
                onCreate(draft.start, draft.minutes)
            }
    }

    private func eventGesture(_ piece: WeekGridPiece, scale: WeekGridScale, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(gridSpace))
            .onChanged { value in
                guard case .plan(let plan) = piece.event, hypot(value.translation.width, value.translation.height) >= 4,
                      let edit = scale.edit(piece, from: value.startLocation, to: value.location, width: width) else { return }
                preview = CalendarDragPreview(start: edit.start, minutes: edit.minutes, task: plan.task, movingID: plan.id)
            }
            .onEnded { value in
                preview = nil
                guard hypot(value.translation.width, value.translation.height) >= 4 else { open(piece.event); return }
                guard case .plan(let plan) = piece.event,
                      let edit = scale.edit(piece, from: value.startLocation, to: value.location, width: width) else { return }
                if edit.start != plan.startsAt || edit.minutes != plan.minutes {
                    lastGridChoice = edit.start
                    onMove(plan, edit.start, edit.minutes)
                }
            }
    }
}

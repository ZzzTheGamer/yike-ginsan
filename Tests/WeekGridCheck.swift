import Foundation

@main
struct WeekGridCheck {
    @MainActor
    static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
            calendar.date(from: DateComponents(year: y, month: m, day: d))!
        }
        // Use a past week intentionally, with the Sunday spring-forward transition.
        let scale = WeekGridScale(weekStart: day(2024, 3, 7), calendar: calendar)
        assert(scale.monday == day(2024, 3, 4) && scale.days.last == day(2024, 3, 10))
        let width: CGFloat = 755
        func point(_ column: Int, _ hour: Int, _ minute: Int = 0) -> CGPoint {
            CGPoint(x: WeekGridScale.rail + CGFloat(column) * 100 + 20,
                    y: (CGFloat(hour) + CGFloat(minute) / 60) * WeekGridScale.hourHeight)
        }
        func verify(_ a: CGPoint, _ b: CGPoint, _ day: Int, _ minute: Int, _ duration: Int) {
            let drag = scale.creation(from: a, to: b, width: width)
            assert(drag.start == scale.date(day: scale.days[day], minute: minute) && drag.minutes == duration)
        }
        verify(point(0, 9, 5), point(0, 9, 5), 0, 540, 30)
        let nearTen = CGPoint(x: point(0, 10).x, y: point(0, 10).y - 1.9)
        verify(nearTen, nearTen, 0, 600, 30)
        verify(point(1, 8), point(1, 9, 14), 1, 480, 75)
        verify(point(2, 14), point(2, 12, 45), 2, 765, 75)
        verify(point(0, 23, 45), point(1, 0, 15), 0, 1425, 30)
        verify(point(0, 10), point(3, 10), 0, 600, 3 * 1440)
        verify(point(5, 23), point(6, 4), 5, 1380, 240)
        verify(point(6, 23, 59), point(6, 23, 59), 6, 1425, 30)
        verify(point(0, 0), point(6, 24), 0, 0, 7 * 1440 - 60)
        let first = scale.date(day: scale.monday, minute: 585)
        let moved = scale.movedStart(first, from: point(0, 10), to: point(2, 11, 15), width: width)
        assert(moved == scale.date(day: scale.days[2], minute: 660))
        let pastMidnight = scale.movedStart(first, from: point(0, 10), to: point(1, 0), width: width)
        assert(pastMidnight == scale.date(day: scale.days[0], minute: 1425))

        func plan(_ title: String, day: Int, minute: Int, length: Int) -> PlannedBlock {
            PlannedBlock(id: UUID(), task: title, minutes: length, startsAt: scale.date(day: scale.days[day], minute: minute))
        }
        let a = plan("a", day: 0, minute: 480, length: 90)
        let b = plan("b", day: 0, minute: 510, length: 30)
        let c = plan("c", day: 0, minute: 540, length: 30)
        let d = plan("d", day: 0, minute: 570, length: 75)
        let night = plan("night", day: 1, minute: 1425, length: 45)
        let events = [a,b,c,d,night].map(WeekGridEvent.plan)
        let pieces = scale.pieces(events)
        let reordered = scale.pieces(Array(events.reversed()))
        assert(pieces.count == 6 && pieces.map(\.id) == reordered.map(\.id))
        assert(pieces.map(\.lane) == [0,1,1,0,0,0] && pieces.map(\.laneCount) == [2,2,2,1,1,1])
        assert(pieces[0].top == 8 * WeekGridScale.hourHeight && pieces[0].height == 1.5 * WeekGridScale.hourHeight)
        assert(pieces[4].day == 1 && pieces[4].top + pieces[4].height == WeekGridScale.height)
        assert(pieces[5].day == 2 && pieces[5].top == 0 && pieces[5].height == WeekGridScale.hourHeight / 2)

        assert(!scale.canResize(pieces[4]) && scale.canResize(pieces[5]))
        let edge = CGPoint(x: point(2, 0).x, y: pieces[5].top + pieces[5].height - 3)
        let longer = scale.edit(pieces[5], from: edge, to: CGPoint(x: edge.x + 100, y: edge.y + 32), width: width)
        assert(longer?.start == night.startsAt && longer?.minutes == 75)
        let shorter = scale.edit(pieces[5], from: edge, to: CGPoint(x: edge.x, y: edge.y - 16), width: width)
        assert(shorter?.start == night.startsAt && shorter?.minutes == 30)
        let unchanged = scale.edit(pieces[5], from: edge, to: CGPoint(x: edge.x + 100, y: edge.y), width: width)
        assert(unchanged == nil)
        let body = CGPoint(x: edge.x, y: pieces[5].top + 4)
        let shifted = scale.edit(pieces[5], from: body, to: CGPoint(x: body.x + 100, y: body.y), width: width)
        assert(shifted?.start == scale.date(day: scale.days[2], minute: 1425) && shifted?.minutes == night.minutes)

        print("Passed week normalization, 15-minute snap and edge tolerance, forward/backward/overnight/multi-day drags, DST, move and final-edge resize, past dates, midnight clipping, and order-independent overlap lanes.")
    }
}

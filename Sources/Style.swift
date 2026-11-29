import SwiftUI
import AppKit

enum Ink {
    static let ink = Color(red: 0.075, green: 0.115, blue: 0.16)
    static let night = Color(red: 0.044, green: 0.075, blue: 0.11)
    static let paper = Color(red: 0.935, green: 0.948, blue: 0.945)
    static let card = Color(red: 0.991, green: 0.995, blue: 0.99)
    static let muted = Color(red: 0.33, green: 0.39, blue: 0.41)
    static let line = Color(red: 0.79, green: 0.82, blue: 0.82)
    static let teal = Color(red: 0.036, green: 0.39, blue: 0.43)
    static let ice = Color(red: 0.62, green: 0.91, blue: 0.94)
    static let red = teal
    static let gold = ice
}

let chineseLocale = Locale(identifier: "zh_CN")
private let dateFormatters = NSCache<NSString, DateFormatter>()
func localDate(_ date: Date, _ format: String) -> String {
    if let formatter = dateFormatters.object(forKey: format as NSString) {
        return formatter.string(from: date)
    }
    let formatter = DateFormatter()
    formatter.locale = chineseLocale
    formatter.timeZone = .autoupdatingCurrent
    formatter.dateFormat = format
    dateFormatters.setObject(formatter, forKey: format as NSString)
    return formatter.string(from: date)
}

struct ActionStyle: ButtonStyle {
    var prominent = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 42)
            .foregroundStyle(prominent ? .white : Ink.ink)
            .background(prominent ? Ink.ink : Ink.paper, in: RoundedRectangle(cornerRadius: 6))
            .opacity(configuration.isPressed ? 0.73 : 1)
            .contentShape(Rectangle())
    }
}

struct PaperCard: ViewModifier {
    func body(content: Content) -> some View {
        content.background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Ink.line, lineWidth: 1))
    }
}

struct FieldLabel: View {
    let title: String
    let symbol: String
    var body: some View {
        HStack(spacing: 6) { Image(systemName: symbol).font(.system(size: 11, weight: .medium)); Text(title) }
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Ink.muted)
    }
}

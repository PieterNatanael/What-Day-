//
//  ContentView.swift
//  What Day?
//
//  Created by Pieter Yoshua Natanael on 14/05/24.
//

import AVFoundation
import SwiftUI

// MARK: - Look settings

// Color themes the user can pick in Settings
enum AppTheme: String, CaseIterable, Identifiable {
    case blue, sunset, forest, lavender, graphite

    // The theme people see until they pick one in Settings
    static let standard: AppTheme = .graphite

    var id: String { rawValue }

    var name: String {
        switch self {
        case .blue: return "Blue"
        case .sunset: return "Sunset"
        case .forest: return "Forest"
        case .lavender: return "Lavender"
        case .graphite: return "Graphite"
        }
    }

    var color: Color {
        switch self {
        case .blue: return .blue
        case .sunset: return .orange
        case .forest: return .green
        case .lavender: return .purple
        case .graphite: return .gray
        }
    }

    // Color for result text: graphite is too dark on the dark background, so it uses white
    var textColor: Color { self == .graphite ? .white : color }
}

// Keys for values saved on the device
enum SettingsKey {
    static let theme = "theme"
    static let monthFirst = "monthFirst"
    static let savedDates = "savedDates"
    static let clockStyle = "clockStyle"
    static let clockShowTime = "clockShowTime"
    static let clockSpeakOnTap = "clockSpeakOnTap"
    static let clockDimAtNight = "clockDimAtNight"
}

// MARK: - Dates

// A calendar day chosen on the wheels, always in the Gregorian calendar
struct DayMonthYear: Codable, Equatable {
    var year: Int
    var month: Int
    var day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date) {
        let parts = DateHelper.calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    static var today: DayMonthYear { DayMonthYear(Date()) }

    var date: Date? {
        DateHelper.calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    // Keeps the day valid after the month or year changes (e.g. 31 → 28 in February),
    // so an impossible date like 31 Feb never rolls over into March.
    mutating func clampDay() {
        day = min(day, DateHelper.daysInMonth(year: year, month: month))
    }
}

enum DateHelper {
    // Always use the Gregorian calendar: the wheels show Gregorian years (1800–2300),
    // so a device set to e.g. the Buddhist or Japanese calendar must not change the answer.
    static let calendar = Calendar(identifier: .gregorian)

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.dateFormat = format
        return formatter
    }
    private static let dayFirstLong = makeFormatter("dd-MM-yyyy EEEE")
    private static let monthFirstLong = makeFormatter("MM-dd-yyyy EEEE")
    private static let dayFirstShort = makeFormatter("EEE dd-MM-yyyy")
    private static let monthFirstShort = makeFormatter("EEE MM-dd-yyyy")

    private static func makeSpanFormatter(_ units: NSCalendar.Unit) -> DateComponentsFormatter {
        let formatter = DateComponentsFormatter()
        var calendar = DateHelper.calendar
        calendar.locale = Locale.current
        formatter.calendar = calendar
        formatter.allowedUnits = units
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 2
        return formatter
    }
    // e.g. "26 days" or "2 years, 3 months"
    private static let distanceFormatter = makeSpanFormatter([.year, .month, .day])
    // e.g. "2 weeks, 3 days" or "1 month, 1 week"
    private static let spanFormatter = makeSpanFormatter([.year, .month, .weekOfMonth, .day])

    static func daysInMonth(year: Int, month: Int) -> Int {
        if let date = calendar.date(from: DateComponents(year: year, month: month)),
           let range = calendar.range(of: .day, in: .month, for: date) {
            return range.count
        }
        return 30
    }

    // "04-12-2026 Friday" (or month first)
    static func long(_ date: Date?, monthFirst: Bool) -> String {
        guard let date = date else { return "Invalid date" }
        return (monthFirst ? monthFirstLong : dayFirstLong).string(from: date)
    }

    // "Fri 04-12-2026" (or month first)
    static func short(_ date: Date?, monthFirst: Bool) -> String {
        guard let date = date else { return "Invalid date" }
        return (monthFirst ? monthFirstShort : dayFirstShort).string(from: date)
    }

    // Whole days from one date to another (negative if the second is earlier)
    static func days(from start: Date, to end: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }

    static func dayCount(_ days: Int) -> String {
        let count = abs(days)
        return count == 1 ? "1 day" : "\(count.formatted) days"
    }

    // "Today", "Tomorrow", "in 26 days", "3 years, 2 months ago"
    static func distanceFromToday(_ date: Date?) -> String {
        guard let date = date else { return "" }
        let today = calendar.startOfDay(for: Date())
        let days = self.days(from: today, to: date)
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        default:
            let (start, end) = days > 0 ? (today, date) : (date, today)
            let distance = distanceFormatter.string(from: start, to: end) ?? dayCount(days)
            return days > 0 ? "in \(distance)" : "\(distance) ago"
        }
    }

    // A rounder way to say a span of 7 days or more, e.g. "1 month, 2 weeks"
    static func span(from start: Date, to end: Date) -> String? {
        let (from, to) = start <= end ? (start, end) : (end, start)
        guard days(from: from, to: to) >= 7 else { return nil }
        return spanFormatter.string(from: from, to: to)
    }
}

private extension Int {
    // 1234 → "1,234" in the user's number style
    var formatted: String {
        NumberFormatter.localizedString(from: NSNumber(value: self), number: .decimal)
    }
}

// Units for date maths
enum DateUnit: String, CaseIterable, Identifiable {
    case days, weeks, months, years

    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    func add(_ amount: Int, to date: Date) -> Date? {
        switch self {
        case .days: return DateHelper.calendar.date(byAdding: .day, value: amount, to: date)
        case .weeks: return DateHelper.calendar.date(byAdding: .day, value: amount * 7, to: date)
        case .months: return DateHelper.calendar.date(byAdding: .month, value: amount, to: date)
        case .years: return DateHelper.calendar.date(byAdding: .year, value: amount, to: date)
        }
    }
}

// MARK: - Saved dates

struct SavedDate: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var date: DayMonthYear
}

enum SavedDatesStore {
    static func decode(_ json: String) -> [SavedDate] {
        guard let data = json.data(using: .utf8),
              let items = try? JSONDecoder().decode([SavedDate].self, from: data) else { return [] }
        return items
    }

    static func encode(_ items: [SavedDate]) -> String {
        guard let data = try? JSONEncoder().encode(items) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    // Upcoming dates first (soonest at the top), then past dates (most recent first)
    static func sorted(_ items: [SavedDate]) -> [SavedDate] {
        let today = DateHelper.calendar.startOfDay(for: Date())
        let withDates = items.map { ($0, $0.date.date ?? today) }
        let upcoming = withDates.filter { $0.1 >= today }.sorted { $0.1 < $1.1 }
        let past = withDates.filter { $0.1 < today }.sorted { $0.1 > $1.1 }
        return (upcoming + past).map { $0.0 }
    }
}

// MARK: - Date wheels

// Day, month and year wheels, in the order chosen in Settings
struct DateWheels: View {
    @Binding var value: DayMonthYear
    var monthFirst: Bool

    private var dayBinding: Binding<Int> {
        Binding(get: { value.day }, set: { value.day = $0 })
    }

    private var monthBinding: Binding<Int> {
        Binding(get: { value.month }, set: { value.month = $0; value.clampDay() })
    }

    private var yearBinding: Binding<Int> {
        Binding(get: { value.year }, set: { value.year = $0; value.clampDay() })
    }

    var body: some View {
        HStack {
            if monthFirst {
                monthPicker
                dayPicker
            } else {
                dayPicker
                monthPicker
            }
            yearPicker
        }
    }

    private var dayPicker: some View {
        Picker("Day", selection: dayBinding) {
            ForEach(1...DateHelper.daysInMonth(year: value.year, month: value.month), id: \.self) { day in
                Text(String(format: "%02d", day))
                    .foregroundColor(.white)
                    .tag(day)
            }
        }
        .wheelStyle(width: 60)
    }

    private var monthPicker: some View {
        Picker("Month", selection: monthBinding) {
            ForEach(1...12, id: \.self) { month in
                Text(String(format: "%02d", month))
                    .foregroundColor(.white)
                    .tag(month)
            }
        }
        .wheelStyle(width: 80)
    }

    private var yearPicker: some View {
        Picker("Year", selection: yearBinding) {
            ForEach(1800...2300, id: \.self) { year in
                Text(String(year))
                    .foregroundColor(.white)
                    .tag(year)
            }
        }
        .wheelStyle(width: 100)
    }
}

extension View {
    // The app's black, rounded wheel look
    func wheelStyle(width: CGFloat) -> some View {
        self
            .pickerStyle(WheelPickerStyle())
            .frame(width: width)
            .clipped()
            .background(Color.black)
            .cornerRadius(10)
    }
}

// MARK: - Main view

enum AppColors {
    static let background = Color(UIColor(red: 54/255, green: 57/255, blue: 63/255, alpha: 1))
}

// Four tabs: the day finder, date maths, saved dates and the Day Clock
struct ContentView: View {
    private enum Tab { case day, maths, saved, clock }

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.standard.rawValue

    @State private var tab = Tab.day
    @State private var selected = DayMonthYear.today

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .standard }

    var body: some View {
        TabView(selection: $tab) {
            DayFinderTab(selected: $selected)
                .tabItem { Label("What Day?", systemImage: "calendar") }
                .tag(Tab.day)
            DateMathsTab(start: $selected)
                .tabItem { Label("Date maths", systemImage: "plusminus") }
                .tag(Tab.maths)
            SavedDatesTab(dateForNewItem: selected, onOpen: { date in
                selected = date
                tab = .day
            })
            .tabItem { Label("Saved", systemImage: "bookmark") }
            .tag(Tab.saved)
            DayClockTab()
                .tabItem { Label("Day Clock", systemImage: "sun.max") }
                .tag(Tab.clock)
        }
        .accentColor(theme.textColor) // graphite uses white so the selected tab stands out
        .preferredColorScheme(.dark) // the app is designed dark, so tab bar and lists match
    }
}

// Preview for ContentView
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}

// MARK: - Day finder tab

struct DayFinderTab: View {
    @Binding var selected: DayMonthYear

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.standard.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false
    @State private var showSettings = false

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .standard }
    private var isShowingToday: Bool { selected == .today }

    var body: some View {
        ZStack {
            AppColors.background
                .ignoresSafeArea()

            VStack {
                topBar

                Spacer()

                // Title
                Text("What Day?")
                    .font(.system(size: 33))
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .padding()

                DateWheels(value: $selected, monthFirst: monthFirst)
                    .padding()

                // Selected date and its day of the week
                Text(DateHelper.long(selected.date, monthFirst: monthFirst))
                    .font(.title.bold())
                    .foregroundColor(theme.textColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal)

                // How far the date is from today
                Text(DateHelper.distanceFromToday(selected.date))
                    .font(.title3)
                    .foregroundColor(Color.white.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal)

                Spacer()
            }
            .padding()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(onClose: { showSettings = false })
        }
    }

    // Today button on the left, Settings button on the right
    private var topBar: some View {
        HStack {
            Button(action: { selected = .today }) {
                Text("Today")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(theme.color))
            }
            .opacity(isShowingToday ? 0.35 : 1)
            .disabled(isShowingToday)
            .accessibilityLabel("Go to today")

            Spacer()

            Button(action: { showSettings = true }) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
                    .shadow(color: Color.black.opacity(0.6), radius: 5, x: 0, y: 2)
            }
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal)
    }
}

// MARK: - Date maths tab

// Add or subtract days from a date, or count the days between two dates.
// The start date is shared with the day finder.
struct DateMathsTab: View {
    @Binding var start: DayMonthYear

    private enum Mode: String, CaseIterable, Identifiable {
        case add = "Add days"
        case between = "Days between"
        var id: String { rawValue }
    }

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.standard.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false

    @State private var mode = Mode.add
    @State private var amount = 30
    @State private var unit = DateUnit.days
    @State private var subtract = false
    @State private var end = DayMonthYear(Date().addingTimeInterval(7 * 24 * 60 * 60))

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .standard }

    var body: some View {
        ZStack {
            AppColors.background
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())

                    sectionLabel("Start date")
                    DateWheels(value: $start, monthFirst: monthFirst)

                    if mode == .add {
                        sectionLabel(subtract ? "Subtract" : "Add")
                        addControls
                    } else {
                        sectionLabel("End date")
                        DateWheels(value: $end, monthFirst: monthFirst)
                    }

                    VStack(spacing: 4) {
                        Text(resultText)
                            .font(.title.bold())
                            .foregroundColor(theme.textColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(detailText)
                            .font(.title3)
                            .foregroundColor(Color.white.opacity(0.7))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .padding(.top, 4)
                }
                .padding()
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundColor(Color.white.opacity(0.8))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var addControls: some View {
        HStack {
            Button(action: { subtract.toggle() }) {
                Image(systemName: subtract ? "minus" : "plus")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(theme.color))
            }
            .accessibilityLabel(subtract ? "Subtracting, tap to add" : "Adding, tap to subtract")

            Picker("Amount", selection: $amount) {
                ForEach(0...999, id: \.self) { number in
                    Text("\(number)")
                        .foregroundColor(.white)
                        .tag(number)
                }
            }
            .wheelStyle(width: 90)

            Picker("Unit", selection: $unit) {
                ForEach(DateUnit.allCases) { unit in
                    Text(unit.label)
                        .foregroundColor(.white)
                        .tag(unit)
                }
            }
            .wheelStyle(width: 120)
        }
    }

    private var addResult: Date? {
        guard let startDate = start.date else { return nil }
        return unit.add(subtract ? -amount : amount, to: startDate)
    }

    private var resultText: String {
        switch mode {
        case .add:
            return DateHelper.long(addResult, monthFirst: monthFirst)
        case .between:
            guard let startDate = start.date, let endDate = end.date else { return "Invalid date" }
            return DateHelper.dayCount(DateHelper.days(from: startDate, to: endDate))
        }
    }

    private var detailText: String {
        switch mode {
        case .add:
            return DateHelper.distanceFromToday(addResult)
        case .between:
            guard let startDate = start.date, let endDate = end.date else { return "" }
            return DateHelper.span(from: startDate, to: endDate) ?? ""
        }
    }
}

// MARK: - Saved dates tab

// Dates the user saved, like a flight or a birthday, with a countdown to each
struct SavedDatesTab: View {
    var dateForNewItem: DayMonthYear
    var onOpen: (DayMonthYear) -> Void

    @AppStorage(SettingsKey.savedDates) private var savedJSON = ""
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.standard.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false
    @State private var showAdd = false

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .standard }
    private var items: [SavedDate] { SavedDatesStore.decode(savedJSON) }
    private var sortedItems: [SavedDate] { SavedDatesStore.sorted(items) }

    var body: some View {
        NavigationView {
            List {
                if items.isEmpty {
                    Text("Save a flight, a birthday or a trip to see how many days are left. Tap + to add one.")
                        .foregroundColor(.secondary)
                }

                ForEach(sortedItems) { item in
                    Button(action: { onOpen(item.date) }) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(DateHelper.long(item.date.date, monthFirst: monthFirst))
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Text(DateHelper.distanceFromToday(item.date.date))
                                .font(.subheadline.bold())
                                .foregroundColor(theme.textColor)
                                .multilineTextAlignment(.trailing)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .onDelete(perform: delete)
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Saved dates")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: { showAdd = true }) {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Save a date")
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showAdd) {
            AddSavedDateView(initialDate: dateForNewItem, onSave: { item in
                savedJSON = SavedDatesStore.encode(items + [item])
                showAdd = false
            }, onCancel: { showAdd = false })
        }
    }

    private func delete(at offsets: IndexSet) {
        let sorted = sortedItems
        let removedIDs = Set(offsets.map { sorted[$0].id })
        savedJSON = SavedDatesStore.encode(items.filter { !removedIDs.contains($0.id) })
    }
}

// Name a date and pick it on the wheels
struct AddSavedDateView: View {
    var onSave: (SavedDate) -> Void
    var onCancel: () -> Void

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.standard.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false
    @State private var name = ""
    @State private var date: DayMonthYear

    init(initialDate: DayMonthYear, onSave: @escaping (SavedDate) -> Void, onCancel: @escaping () -> Void) {
        self.onSave = onSave
        self.onCancel = onCancel
        _date = State(initialValue: initialDate)
    }

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .standard }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Name")) {
                    TextField("e.g. Flight to Bali", text: $name)
                }
                Section(header: Text("Date"), footer: Text(DateHelper.long(date.date, monthFirst: monthFirst))) {
                    HStack {
                        Spacer()
                        DateWheels(value: $date, monthFirst: monthFirst)
                        Spacer()
                    }
                }
            }
            .navigationTitle("Save a date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .accentColor(theme.textColor)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        onSave(SavedDate(name: trimmed.isEmpty ? "Saved date" : trimmed, date: date))
    }
}

// MARK: - Day Clock

// The part of the day, so it's clear whether it's morning or night
enum PartOfDay {
    case morning, afternoon, evening, night

    init(_ date: Date) {
        switch DateHelper.calendar.component(.hour, from: date) {
        case 5..<12: self = .morning
        case 12..<17: self = .afternoon
        case 17..<21: self = .evening
        default: self = .night
        }
    }

    var name: String {
        switch self {
        case .morning: return "Morning"
        case .afternoon: return "Afternoon"
        case .evening: return "Evening"
        case .night: return "Night"
        }
    }

    var symbol: String {
        switch self {
        case .morning: return "sunrise.fill"
        case .afternoon: return "sun.max.fill"
        case .evening: return "sunset.fill"
        case .night: return "moon.stars.fill"
        }
    }
}

// High-contrast colour pairs for the Day Clock
enum DayClockStyle: String, CaseIterable, Identifiable {
    case whiteOnBlack, yellowOnBlack, blackOnWhite

    var id: String { rawValue }

    var name: String {
        switch self {
        case .whiteOnBlack: return "White on black"
        case .yellowOnBlack: return "Yellow on black"
        case .blackOnWhite: return "Black on white"
        }
    }

    var foreground: Color {
        switch self {
        case .whiteOnBlack: return .white
        case .yellowOnBlack: return Color(red: 1, green: 0.85, blue: 0.1)
        case .blackOnWhite: return .black
        }
    }

    var background: Color { self == .blackOnWhite ? .white : .black }
}

// The words on the Day Clock, and what it says when tapped
enum DayClockText {
    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = DateHelper.calendar
        formatter.dateFormat = format
        return formatter
    }
    private static let weekdayFormatter = makeFormatter("EEEE")
    private static let dayFirstDate = makeFormatter("d MMMM yyyy")
    private static let monthFirstDate = makeFormatter("MMMM d, yyyy")
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short // follows the device's 12 or 24 hour setting
        return formatter
    }()

    // "Friday"
    static func weekday(_ date: Date) -> String { weekdayFormatter.string(from: date) }

    // "4 December 2026" or "December 4, 2026"
    static func date(_ date: Date, monthFirst: Bool) -> String {
        (monthFirst ? monthFirstDate : dayFirstDate).string(from: date)
    }

    // "10:42"
    static func time(_ date: Date) -> String { timeFormatter.string(from: date) }

    // The clock only shows minutes, so it redraws only when the minute changes
    static func isNewMinute(_ date: Date, after shown: Date) -> Bool {
        !DateHelper.calendar.isDate(date, equalTo: shown, toGranularity: .minute)
    }

    // "It's Friday morning. The date is 4 December 2026. The time is 10:42."
    static func spoken(_ now: Date, monthFirst: Bool, includeTime: Bool) -> String {
        let part = PartOfDay(now).name.lowercased()
        var text = "It's \(weekday(now)) \(part). The date is \(date(now, monthFirst: monthFirst))."
        if includeTime {
            text += " The time is \(time(now))."
        }
        return text
    }
}

// Reads the Day Clock aloud when tapped
final class DayClockSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = DayClockSpeaker()

    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func say(_ text: String) {
        guard !synthesizer.isSpeaking else { return } // repeated taps don't stack up
        // Playback so it speaks even with the silent switch on: the person tapped to hear it
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9 // a little slower, to be easy to follow
        synthesizer.speak(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

// The day, part of the day and date in letters as large as the space allows
struct DayClockFace: View {
    var now: Date
    var style: DayClockStyle
    var showTime: Bool
    var dimAtNight: Bool
    var monthFirst: Bool
    var topSpace: CGFloat = 0 // kept clear at the top for the close button

    private var isDimmed: Bool { dimAtNight && PartOfDay(now) == .night }

    var body: some View {
        GeometryReader { geometry in
            content(size: geometry.size)
        }
        .background(style.background.ignoresSafeArea())
        // At night everything fades, so a bright screen doesn't keep anyone awake
        .overlay(Color.black.opacity(isDimmed ? 0.45 : 0).ignoresSafeArea().allowsHitTesting(false))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DayClockText.spoken(now, monthFirst: monthFirst, includeTime: showTime))
    }

    private func content(size: CGSize) -> some View {
        let part = PartOfDay(now)
        let height = max(0, size.height - topSpace)
        // The weekday is the largest line; the rest are sized from it
        let big = max(16, min(size.width / 4.6, height / (showTime ? 4.6 : 3.8)))
        return VStack(spacing: big * 0.1) {
            Text("It's")
                .font(.system(size: big * 0.32, weight: .medium, design: .rounded))
            Text(DayClockText.weekday(now))
                .font(.system(size: big, weight: .heavy, design: .rounded))
            Label(part.name, systemImage: part.symbol)
                .font(.system(size: big * 0.5, weight: .semibold, design: .rounded))
            Text(DayClockText.date(now, monthFirst: monthFirst))
                .font(.system(size: big * 0.34, weight: .medium, design: .rounded))
            if showTime {
                Text(DayClockText.time(now))
                    .font(.system(size: big * 0.42, weight: .semibold, design: .rounded).monospacedDigit())
                    .padding(.top, big * 0.08)
            }
        }
        .foregroundColor(style.foreground)
        .lineLimit(1)
        .minimumScaleFactor(0.3)
        .padding(.horizontal, big * 0.2)
        .frame(width: size.width, height: height)
        .padding(.top, topSpace)
    }
}

// The Day Clock filling the screen, with the screen kept on
struct DayClockView: View {
    var onClose: () -> Void

    @AppStorage(SettingsKey.clockStyle) private var styleRaw = DayClockStyle.whiteOnBlack.rawValue
    @AppStorage(SettingsKey.clockShowTime) private var showTime = true
    @AppStorage(SettingsKey.clockSpeakOnTap) private var speakOnTap = true
    @AppStorage(SettingsKey.clockDimAtNight) private var dimAtNight = true
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var now = Date()
    @State private var isHolding = false
    @State private var showsClose = false
    @State private var closeHideToken = UUID()
    @State private var brightnessBeforeNight: CGFloat?
    @State private var isBatteryLow = false

    private let timer = Timer.publish(every: 1, tolerance: 0.5, on: .main, in: .common).autoconnect()
    private let holdTime = 1.5
    private let closeShowTime = 5.0

    private var style: DayClockStyle { DayClockStyle(rawValue: styleRaw) ?? .whiteOnBlack }
    private var isNightDimmed: Bool { dimAtNight && PartOfDay(now) == .night }
    // A phone held sideways: little height, so the close button lies flat
    private var isShort: Bool { verticalSizeClass == .compact }

    var body: some View {
        DayClockFace(now: now, style: style, showTime: showTime, dimAtNight: dimAtNight, monthFirst: monthFirst,
                     topSpace: isShort ? 60 : 124)
            .contentShape(Rectangle())
            .onTapGesture {
                revealClose()
                guard speakOnTap else { return }
                DayClockSpeaker.shared.say(DayClockText.spoken(Date(), monthFirst: monthFirst, includeTime: showTime))
            }
            .accessibilityAddTraits(speakOnTap ? .isButton : [])
            .accessibilityHint(speakOnTap ? "Reads the day and date aloud" : "")
            .accessibilityAction(named: Text("Close Day Clock")) { onClose() }
            .overlay(closeButton, alignment: .top)
            .overlay(batteryNote, alignment: .bottom)
            .statusBar(hidden: true)
            .onReceive(timer) { date in
                if DayClockText.isNewMinute(date, after: now) { now = date }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
                updateBattery()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in
                updateBattery()
            }
            .onChange(of: isNightDimmed) { _ in updateBrightness() }
            .onChange(of: scenePhase) { _ in updateBrightness() }
            .onAppear {
                now = Date()
                revealClose() // shown for a moment at the start, so whoever opens it sees how to close it
                UIApplication.shared.isIdleTimerDisabled = true // keep the screen on
                UIDevice.current.isBatteryMonitoringEnabled = true
                updateBattery()
                updateBrightness()
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                UIDevice.current.isBatteryMonitoringEnabled = false
                restoreBrightness()
            }
    }

    // At night the screen itself is turned down, which saves battery on every device,
    // and put back as it was in the morning, when the clock closes or the app leaves the screen
    private func updateBrightness() {
        if isNightDimmed && scenePhase == .active {
            if brightnessBeforeNight == nil {
                brightnessBeforeNight = UIScreen.main.brightness
            }
            UIScreen.main.brightness = min(brightnessBeforeNight ?? 1, 0.2)
        } else {
            restoreBrightness()
        }
    }

    private func restoreBrightness() {
        guard let brightness = brightnessBeforeNight else { return }
        UIScreen.main.brightness = brightness
        brightnessBeforeNight = nil
    }

    // Low means unplugged and under 20%, so a carer can plug it in before the screen goes dark
    private func updateBattery() {
        let device = UIDevice.current
        isBatteryLow = device.batteryState == .unplugged && device.batteryLevel >= 0 && device.batteryLevel < 0.2
    }

    @ViewBuilder private var batteryNote: some View {
        if isBatteryLow {
            Label("Battery low. Please plug in.", systemImage: "battery.25")
                .font(Font.system(.title3, design: .rounded).weight(.semibold))
                .foregroundColor(style.background)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Capsule().fill(style.foreground))
                .padding(.bottom, 24)
        }
    }

    // The close button stays hidden for a clean screen. A tap shows it for a few seconds.
    private func revealClose() {
        withAnimation(.easeOut(duration: 0.2)) { showsClose = true }
        scheduleHideClose()
    }

    private func scheduleHideClose() {
        let token = UUID()
        closeHideToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + closeShowTime) {
            // A newer tap or a hold in progress keeps it showing
            guard closeHideToken == token, !isHolding else { return }
            withAnimation(.easeOut(duration: 0.5)) { showsClose = false }
        }
    }

    // Closes only after a touch and hold, so a tap by accident doesn't leave the clock
    private var closeButton: some View {
        Group {
            if isShort {
                HStack(spacing: 10) {
                    closeRing.frame(width: 44, height: 44)
                    closeLabel
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            } else {
                VStack(spacing: 6) {
                    closeRing.frame(width: 60, height: 60)
                    closeLabel
                }
                .padding(.horizontal)
                .padding(.top, 28) // clear of the iPad's multitasking dots at the top centre
                .padding(.bottom, 16)
            }
        }
        .foregroundColor(style.foreground.opacity(0.8))
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: holdTime, pressing: { pressing in
            isHolding = pressing
            if !pressing { scheduleHideClose() }
        }, perform: onClose)
        .opacity(showsClose ? 1 : 0)
        .allowsHitTesting(showsClose) // while hidden, a tap there reaches the clock and shows it
        .accessibilityHidden(!showsClose) // VoiceOver users close it with the clock's Close action
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Close Day Clock")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onClose() }
    }

    // The X, with a ring that fills while it is held
    private var closeRing: some View {
        ZStack {
            Circle()
                .fill(style.foreground.opacity(0.12))
            Circle()
                .trim(from: 0, to: isHolding ? 1 : 0)
                .stroke(style.foreground, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(isHolding ? .linear(duration: holdTime) : .easeOut(duration: 0.2), value: isHolding)
            Image(systemName: "xmark")
                .font(.system(size: 20, weight: .bold))
        }
    }

    private var closeLabel: some View {
        Text("Touch and hold to close")
            .font(Font.subheadline.weight(.medium))
    }
}

// Options and a preview, with a button to start the Day Clock
struct DayClockTab: View {
    @AppStorage(SettingsKey.clockStyle) private var styleRaw = DayClockStyle.whiteOnBlack.rawValue
    @AppStorage(SettingsKey.clockShowTime) private var showTime = true
    @AppStorage(SettingsKey.clockSpeakOnTap) private var speakOnTap = true
    @AppStorage(SettingsKey.clockDimAtNight) private var dimAtNight = true
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.standard.rawValue
    @State private var now = Date()
    @State private var showClock = false

    private let timer = Timer.publish(every: 1, tolerance: 0.5, on: .main, in: .common).autoconnect()

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .standard }
    private var style: DayClockStyle { DayClockStyle(rawValue: styleRaw) ?? .whiteOnBlack }

    var body: some View {
        NavigationView {
            List {
                Section(footer: Text("Shows the day, the part of the day and the date in large, clear letters. Helpful for anyone who loses track of the days, such as people living with dementia or memory loss, or recovering from an illness. To close it, tap the screen, then touch and hold the X.")) {
                    DayClockFace(now: now, style: style, showTime: showTime, dimAtNight: dimAtNight, monthFirst: monthFirst)
                        .frame(height: 230)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .padding(.vertical, 8)

                    Button(action: { showClock = true }) {
                        HStack {
                            Spacer()
                            Label("Start Day Clock", systemImage: "play.fill")
                                .font(.headline)
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                    .listRowBackground(theme.color)
                }

                Section(header: Text("Options"), footer: Text("Dim at night turns the screen down from 9 pm to 5 am, which also saves battery. The brightness goes back to how it was when the Day Clock closes.")) {
                    Toggle("Show the time", isOn: $showTime)
                    Toggle("Speak when tapped", isOn: $speakOnTap)
                    Toggle("Dim at night", isOn: $dimAtNight)
                }

                Section(header: Text("Colours")) {
                    ForEach(DayClockStyle.allCases) { option in
                        Button(action: { styleRaw = option.rawValue }) {
                            HStack {
                                Text("Aa")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .foregroundColor(option.foreground)
                                    .frame(width: 40, height: 28)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(option.background))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.5)))
                                Text(option.name)
                                    .foregroundColor(.primary)
                                Spacer()
                                if option == style {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(theme.textColor)
                                }
                            }
                        }
                    }
                }

                Section(header: Text("Tips")) {
                    Text("Put an iPad or a spare iPhone on a stand and plug it in. The screen stays on while the Day Clock is showing, and a note appears if the battery runs low.")
                    Text("Tap the clock to hear the day and date read aloud.")
                    Text("To close the Day Clock, tap the screen to show the X, then touch and hold it. To stop anyone leaving the app, turn on Guided Access in Settings › Accessibility › Guided Access, then triple-click the side or Home button.")
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Day Clock")
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onReceive(timer) { date in
            if DayClockText.isNewMinute(date, after: now) { now = date }
        }
        .fullScreenCover(isPresented: $showClock) {
            DayClockView(onClose: { showClock = false })
        }
    }
}

// MARK: - Settings

// Lets the user change the look and read about the app
struct SettingsView: View {
    var onClose: () -> Void

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.standard.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .standard }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return version == build ? version : "\(version) (\(build))"
    }

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Theme")) {
                    ForEach(AppTheme.allCases) { option in
                        Button(action: { themeRaw = option.rawValue }) {
                            HStack {
                                Circle()
                                    .fill(option.color)
                                    .frame(width: 22, height: 22)
                                Text(option.name)
                                    .foregroundColor(.primary)
                                Spacer()
                                if option == theme {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(option.color)
                                }
                            }
                        }
                    }
                }

                Section(header: Text("Date order")) {
                    dateOrderRow(title: "Day first", example: "31-12-2026", isMonthFirst: false)
                    dateOrderRow(title: "Month first", example: "12-31-2026", isMonthFirst: true)
                }

                Section(header: Text("How to use")) {
                    Text("Scroll the day, month and year wheels to choose a date. The app shows its day of the week, and how far it is from today.")
                    Text("Tap Today to jump back to today's date.")
                    Text("Date maths adds days to a date, or counts the days between two dates.")
                    Text("Saved keeps dates like a flight or a birthday and shows how many days are left. Tap a saved date to open it.")
                    Text("Day Clock shows the day, the part of the day and the date in large letters, and keeps the screen on. To close it, tap the screen, then touch and hold the X.")
                }

                Section(header: Text("About")) {
                    infoRow("Dates", "1800 – 2300")
                    infoRow("Version", appVersion)
                    infoRow("Privacy", "No data collected")
                    webLinkRow("Privacy Policy", "https://gogoodmood.com/apps/en/what-day/privacy/")
                    webLinkRow("Terms of Use", "https://gogoodmood.com/apps/en/what-day/terms/")
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .accentColor(theme.textColor)
    }

    // Opens a page on the website in Safari
    @ViewBuilder
    private func webLinkRow(_ title: String, _ address: String) -> some View {
        if let url = URL(string: address) {
            Link(destination: url) {
                HStack {
                    Text(title)
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(.secondary)
                }
            }
            .accessibilityHint("Opens in Safari")
        }
    }

    private func dateOrderRow(title: String, example: String, isMonthFirst: Bool) -> some View {
        Button(action: { monthFirst = isMonthFirst }) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundColor(.primary)
                    Text(example)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                Spacer()
                if monthFirst == isMonthFirst {
                    Image(systemName: "checkmark")
                        .foregroundColor(theme.color)
                }
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
        }
    }
}

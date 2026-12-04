//
//  ContentView.swift
//  What Day?
//
//  Created by Pieter Yoshua Natanael on 14/05/24.
//

import SwiftUI

// MARK: - Look settings

// Color themes the user can pick in Settings
enum AppTheme: String, CaseIterable, Identifiable {
    case blue, sunset, forest, lavender, graphite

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

// Three tabs: the day finder, date maths and saved dates
struct ContentView: View {
    private enum Tab { case day, maths, saved }

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.blue.rawValue

    @State private var tab = Tab.day
    @State private var selected = DayMonthYear.today

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .blue }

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

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.blue.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false
    @State private var showSettings = false

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .blue }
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

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.blue.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false

    @State private var mode = Mode.add
    @State private var amount = 30
    @State private var unit = DateUnit.days
    @State private var subtract = false
    @State private var end = DayMonthYear(Date().addingTimeInterval(7 * 24 * 60 * 60))

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .blue }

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
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.blue.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false
    @State private var showAdd = false

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .blue }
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

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.blue.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false
    @State private var name = ""
    @State private var date: DayMonthYear

    init(initialDate: DayMonthYear, onSave: @escaping (SavedDate) -> Void, onCancel: @escaping () -> Void) {
        self.onSave = onSave
        self.onCancel = onCancel
        _date = State(initialValue: initialDate)
    }

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .blue }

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

// MARK: - Settings

// Lets the user change the look and read about the app
struct SettingsView: View {
    var onClose: () -> Void

    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.blue.rawValue
    @AppStorage(SettingsKey.monthFirst) private var monthFirst = false

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .blue }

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
                }

                Section(header: Text("About")) {
                    infoRow("Dates", "1800 – 2300")
                    infoRow("Version", appVersion)
                    infoRow("Privacy", "No data collected")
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

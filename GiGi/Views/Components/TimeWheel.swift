#if os(iOS)
import SwiftUI

/// Apple's 12-hour wheel in quarter hours. AM and PM switch by themselves as the hours roll past 12.
/// SwiftUI's DatePicker can't set the minute step or force a 12-hour clock.
struct TimeWheel: UIViewRepresentable {
    @Binding var form: BookForm

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        picker.datePickerMode = .time
        picker.preferredDatePickerStyle = .wheels
        picker.minuteInterval = 15
        var parts = Locale.Components(locale: .current)
        parts.hourCycle = .oneToTwelve
        picker.locale = Locale(components: parts)
        // The date only carries a time of day. GMT keeps daylight-saving changes out of it.
        picker.timeZone = TimeZone(secondsFromGMT: 0)
        picker.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .valueChanged)
        return picker
    }

    func updateUIView(_ picker: UIDatePicker, context: Context) {
        context.coordinator.form = $form
        let minutes = form.hour24 * 60 + form.minute
        if Self.minutes(of: picker.date) != minutes {
            picker.date = Date(timeIntervalSinceReferenceDate: Double(minutes) * 60)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(form: $form) }

    private static func minutes(of date: Date) -> Int {
        let m = Int((date.timeIntervalSinceReferenceDate / 60).rounded(.down)) % 1440
        return m < 0 ? m + 1440 : m
    }

    final class Coordinator: NSObject {
        var form: Binding<BookForm>
        init(form: Binding<BookForm>) { self.form = form }

        @MainActor @objc func changed(_ picker: UIDatePicker) {
            let m = TimeWheel.minutes(of: picker.date)
            form.wrappedValue.hour24 = m / 60
            form.wrappedValue.minute = m % 60
        }
    }
}
#endif

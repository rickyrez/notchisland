import Foundation

struct PrayerCity: Identifiable, Hashable {
    let id: String
    let name: String
    let lat: Double
    let lon: Double
    let tz: String
}

enum PrayerMethod: String, CaseIterable, Identifiable {
    case kemenag, muhammadiyah, mwl, isna
    var id: String { rawValue }
    var title: String {
        switch self {
        case .kemenag: return "Kemenag RI (Subuh 20\u{00B0}, Isya 18\u{00B0})"
        case .muhammadiyah: return "Muhammadiyah (Subuh 18\u{00B0}, Isya 18\u{00B0})"
        case .mwl: return "Muslim World League (18\u{00B0} / 17\u{00B0})"
        case .isna: return "ISNA (15\u{00B0} / 15\u{00B0})"
        }
    }
    var fajr: Double {
        switch self {
        case .kemenag: return 20
        case .muhammadiyah: return 18
        case .mwl: return 18
        case .isna: return 15
        }
    }
    var isha: Double {
        switch self {
        case .kemenag, .muhammadiyah: return 18
        case .mwl: return 17
        case .isna: return 15
        }
    }
}

struct PrayerTime: Identifiable {
    let id: String
    let name: String
    let date: Date
}

enum PrayerSettings {
    static let cities: [PrayerCity] = [
        PrayerCity(id: "jambi", name: "Jambi", lat: -1.6101, lon: 103.6131, tz: "Asia/Jakarta"),
        PrayerCity(id: "jakarta", name: "Jakarta", lat: -6.2088, lon: 106.8456, tz: "Asia/Jakarta"),
        PrayerCity(id: "bandung", name: "Bandung", lat: -6.9175, lon: 107.6191, tz: "Asia/Jakarta"),
        PrayerCity(id: "semarang", name: "Semarang", lat: -6.9667, lon: 110.4167, tz: "Asia/Jakarta"),
        PrayerCity(id: "yogyakarta", name: "Yogyakarta", lat: -7.7956, lon: 110.3695, tz: "Asia/Jakarta"),
        PrayerCity(id: "surabaya", name: "Surabaya", lat: -7.2575, lon: 112.7521, tz: "Asia/Jakarta"),
        PrayerCity(id: "medan", name: "Medan", lat: 3.5952, lon: 98.6722, tz: "Asia/Jakarta"),
        PrayerCity(id: "bandaaceh", name: "Banda Aceh", lat: 5.5483, lon: 95.3238, tz: "Asia/Jakarta"),
        PrayerCity(id: "pekanbaru", name: "Pekanbaru", lat: 0.5071, lon: 101.4478, tz: "Asia/Jakarta"),
        PrayerCity(id: "batam", name: "Batam", lat: 1.0456, lon: 104.0305, tz: "Asia/Jakarta"),
        PrayerCity(id: "padang", name: "Padang", lat: -0.9471, lon: 100.4172, tz: "Asia/Jakarta"),
        PrayerCity(id: "palembang", name: "Palembang", lat: -2.9761, lon: 104.7754, tz: "Asia/Jakarta"),
        PrayerCity(id: "bengkulu", name: "Bengkulu", lat: -3.8004, lon: 102.2655, tz: "Asia/Jakarta"),
        PrayerCity(id: "lampung", name: "Bandar Lampung", lat: -5.45, lon: 105.2667, tz: "Asia/Jakarta"),
        PrayerCity(id: "pontianak", name: "Pontianak", lat: -0.0263, lon: 109.3425, tz: "Asia/Jakarta"),
        PrayerCity(id: "banjarmasin", name: "Banjarmasin", lat: -3.3194, lon: 114.5908, tz: "Asia/Makassar"),
        PrayerCity(id: "balikpapan", name: "Balikpapan", lat: -1.2379, lon: 116.8529, tz: "Asia/Makassar"),
        PrayerCity(id: "makassar", name: "Makassar", lat: -5.1477, lon: 119.4327, tz: "Asia/Makassar"),
        PrayerCity(id: "manado", name: "Manado", lat: 1.4748, lon: 124.8421, tz: "Asia/Makassar"),
        PrayerCity(id: "denpasar", name: "Denpasar", lat: -8.6705, lon: 115.2126, tz: "Asia/Makassar"),
        PrayerCity(id: "mataram", name: "Mataram", lat: -8.5833, lon: 116.1167, tz: "Asia/Makassar"),
        PrayerCity(id: "kupang", name: "Kupang", lat: -10.1772, lon: 123.607, tz: "Asia/Makassar"),
        PrayerCity(id: "ambon", name: "Ambon", lat: -3.6954, lon: 128.1814, tz: "Asia/Jayapura"),
        PrayerCity(id: "jayapura", name: "Jayapura", lat: -2.5337, lon: 140.7181, tz: "Asia/Jayapura")
    ]

    struct Location { var name: String; var lat: Double; var lon: Double; var tz: TimeZone }

    static func currentLocation() -> Location {
        let id = Pref.string("prayerCity", "jambi")
        if id == "custom" {
            return Location(name: "Lokasi kustom", lat: Pref.double("prayerLat", -1.6101), lon: Pref.double("prayerLon", 103.6131),
                            tz: TimeZone(identifier: Pref.string("prayerTz", "Asia/Jakarta")) ?? .current)
        }
        let c = cities.first(where: { $0.id == id }) ?? cities[0]
        return Location(name: c.name, lat: c.lat, lon: c.lon, tz: TimeZone(identifier: c.tz) ?? .current)
    }
}

/// Perhitungan waktu sholat offline (algoritma astronomi standar, mengikuti PrayTimes).
enum PrayerCalc {
    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static func deg(_ r: Double) -> Double { r * 180 / .pi }
    private static func sind(_ d: Double) -> Double { sin(rad(d)) }
    private static func cosd(_ d: Double) -> Double { cos(rad(d)) }
    private static func tand(_ d: Double) -> Double { tan(rad(d)) }
    private static func fixAngle(_ a: Double) -> Double { let r = a - 360 * floor(a / 360); return r }
    private static func fixHour(_ h: Double) -> Double { h - 24 * floor(h / 24) }

    private static func julian(_ y: Int, _ m: Int, _ d: Int) -> Double {
        var year = y, month = m
        if month <= 2 { year -= 1; month += 12 }
        let a = floor(Double(year) / 100)
        let b = 2 - a + floor(a / 4)
        return floor(365.25 * Double(year + 4716)) + floor(30.6001 * Double(month + 1)) + Double(d) + b - 1524.5
    }

    private static func sunPosition(_ jd: Double) -> (decl: Double, eqt: Double) {
        let D = jd - 2451545.0
        let g = fixAngle(357.529 + 0.98560028 * D)
        let q = fixAngle(280.459 + 0.98564736 * D)
        let L = fixAngle(q + 1.915 * sind(g) + 0.020 * sind(2 * g))
        let e = 23.439 - 0.00000036 * D
        let RA = deg(atan2(cosd(e) * sind(L), cosd(L))) / 15
        let eqt = q / 15 - fixHour(RA)
        let decl = deg(asin(sind(e) * sind(L)))
        return (decl, eqt)
    }

    /// Mengembalikan 6 waktu: Subuh, Terbit, Dzuhur, Ashar, Maghrib, Isya
    static func compute(for date: Date, lat: Double, lon: Double, tz: TimeZone,
                        fajrAngle: Double, ishaAngle: Double, asrFactor: Double, ihtiyatMinutes: Double) -> [PrayerTime] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let c = cal.dateComponents([.year, .month, .day], from: date)
        guard let y = c.year, let m = c.month, let d = c.day else { return [] }
        let tzHours = Double(tz.secondsFromGMT(for: date)) / 3600
        let jd = julian(y, m, d) - lon / (15 * 24)

        func midDay(_ t: Double) -> Double { fixHour(12 - sunPosition(jd + t).eqt) }
        func angleTime(_ angle: Double, _ t: Double, ccw: Bool) -> Double {
            let decl = sunPosition(jd + t).decl
            let cosv = (-sind(angle) - sind(decl) * sind(lat)) / (cosd(decl) * cosd(lat))
            let tt = deg(acos(max(-1, min(1, cosv)))) / 15
            return midDay(t) + (ccw ? -tt : tt)
        }
        func asrTime(_ factor: Double, _ t: Double) -> Double {
            let decl = sunPosition(jd + t).decl
            let angle = -deg(atan(1 / (factor + tand(abs(lat - decl)))))
            return angleTime(angle, t, ccw: false)
        }

        let riseSet = 0.833
        var h: [Double] = [
            angleTime(fajrAngle, 5 / 24, ccw: true),
            angleTime(riseSet, 5 / 24, ccw: true),
            midDay(12 / 24),
            asrTime(asrFactor, 13 / 24),
            angleTime(riseSet, 18 / 24, ccw: false),
            angleTime(ishaAngle, 18 / 24, ccw: false)
        ]
        for i in 0..<h.count { h[i] += tzHours - lon / 15 }
        h[2] += 1.0 / 60                                  // Dzuhur +1 menit (setelah tergelincir)
        let ih = ihtiyatMinutes / 60
        for i in [0, 2, 3, 4, 5] { h[i] += ih }           // kehati-hatian
        h[1] -= ih                                        // Terbit dimajukan

        let start = cal.startOfDay(for: date)
        let names = ["Subuh", "Terbit", "Dzuhur", "Ashar", "Maghrib", "Isya"]
        let ids = ["subuh", "terbit", "dzuhur", "ashar", "maghrib", "isya"]
        return (0..<6).map { i in
            PrayerTime(id: ids[i], name: names[i], date: start.addingTimeInterval(fixHour(h[i]) * 3600))
        }
    }

    /// Daftar hari ini + waktu berikutnya (Subuh besok kalau hari ini sudah lewat semua).
    static func today(now: Date = Date()) -> (list: [PrayerTime], next: PrayerTime?, city: String) {
        let loc = PrayerSettings.currentLocation()
        let method = PrayerMethod(rawValue: Pref.string("prayerMethod", "kemenag")) ?? .kemenag
        let asr = Pref.int("prayerAsr", 1) == 2 ? 2.0 : 1.0
        let ih = Double(Pref.int("prayerIhtiyat", 2))
        func calc(_ d: Date) -> [PrayerTime] {
            compute(for: d, lat: loc.lat, lon: loc.lon, tz: loc.tz, fajrAngle: method.fajr, ishaAngle: method.isha,
                    asrFactor: asr, ihtiyatMinutes: ih)
        }
        let list = calc(now)
        if let n = list.first(where: { $0.date > now }) { return (list, n, loc.name) }
        let tomorrow = calc(now.addingTimeInterval(86400))
        return (list, tomorrow.first, loc.name)
    }
}

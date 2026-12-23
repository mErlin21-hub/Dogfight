import SwiftUI

enum SkyTheme: String, CaseIterable, Sendable {
    case classicCobalt
    case sunsetAce
    case stormFront
    case nightPatrol

    var label: String {
        switch self {
        case .classicCobalt: return "CLASSIC COBALT"
        case .sunsetAce: return "SUNSET ACE"
        case .stormFront: return "STORM FRONT"
        case .nightPatrol: return "NIGHT PATROL"
        }
    }

    var skyBands: [Color] {
        switch self {
        case .classicCobalt:
            return Self.hexBands([
                0x000000, 0x000010, 0x000020, 0x000030, 0x000041, 0x000051,
                0x000062, 0x000072, 0x000082, 0x000093, 0x0000A3, 0x0000B3,
                0x0000C4, 0x0000D4, 0x0000E4, 0x0000F5, 0x0311F5, 0x0921F5,
                0x1232F5, 0x1A43F5, 0x2254F6, 0x2A64F6, 0x3375F6, 0x3B86F7,
                0x4397F7, 0x4CA7F8
            ])
        case .sunsetAce:
            return Self.hexBands([
                0x12061E, 0x1C0828, 0x280B30, 0x360F36, 0x46133A, 0x58173D,
                0x6C1B3D, 0x801F3B, 0x942437, 0xA82B31, 0xBA342B, 0xCA3F25,
                0xD84B20, 0xE2591D, 0xEA681B, 0xF0781B, 0xF4881E, 0xF79725,
                0xF9A62F, 0xFAB53C, 0xFBC34C, 0xFCD05D, 0xFDDC70, 0xFEE684,
                0xFEEF9A, 0xFFF5B2
            ])
        case .stormFront:
            return Self.hexBands([
                0x0B0E14, 0x0E121A, 0x121720, 0x161C27, 0x1A212E, 0x1E2635,
                0x222C3C, 0x273243, 0x2B384A, 0x303E51, 0x354458, 0x3A4A5F,
                0x3F5166, 0x45586D, 0x4A5E74, 0x50657B, 0x566C82, 0x5C7389,
                0x637A90, 0x6A8197, 0x71899E, 0x7890A4, 0x8098AB, 0x88A0B2,
                0x90A8B9, 0x98B0C0
            ])
        case .nightPatrol:
            return Self.hexBands([
                0x020308, 0x03050C, 0x040710, 0x050915, 0x060B1A, 0x070E20,
                0x081026, 0x0A132C, 0x0B1633, 0x0D193A, 0x0F1C41, 0x112048,
                0x132450, 0x152857, 0x172C5E, 0x1A3065, 0x1C356C, 0x1F3A73,
                0x223F7A, 0x254480, 0x284987, 0x2B4E8D, 0x2F5494, 0x335A9A,
                0x3760A0, 0x3B66A6
            ])
        }
    }

    var starCount: Int {
        switch self {
        case .classicCobalt: return 64
        case .sunsetAce: return 48
        case .stormFront: return 24
        case .nightPatrol: return 96
        }
    }

    var starOpacity: Double {
        switch self {
        case .classicCobalt: return 0.90
        case .sunsetAce: return 0.65
        case .stormFront: return 0.35
        case .nightPatrol: return 0.98
        }
    }

    var hillColor: Color {
        switch self {
        case .classicCobalt: return Color(red: 0.14, green: 0.44, blue: 0.16)
        case .sunsetAce: return Color(red: 0.18, green: 0.10, blue: 0.12)
        case .stormFront: return Color(red: 0.12, green: 0.20, blue: 0.17)
        case .nightPatrol: return Color(red: 0.05, green: 0.14, blue: 0.10)
        }
    }

    var groundColor: Color {
        switch self {
        case .classicCobalt: return Color(red: 0.46, green: 0.98, blue: 0.30)
        case .sunsetAce: return Color(red: 0.38, green: 0.48, blue: 0.18)
        case .stormFront: return Color(red: 0.24, green: 0.46, blue: 0.24)
        case .nightPatrol: return Color(red: 0.10, green: 0.26, blue: 0.14)
        }
    }

    var groundEdgeColor: Color {
        switch self {
        case .classicCobalt: return Color(red: 0.28, green: 0.82, blue: 0.16)
        case .sunsetAce: return Color(red: 0.72, green: 0.56, blue: 0.22)
        case .stormFront: return Color(red: 0.38, green: 0.60, blue: 0.38)
        case .nightPatrol: return Color(red: 0.22, green: 0.52, blue: 0.28)
        }
    }

    var cloudColor: Color {
        switch self {
        case .classicCobalt: return Color(red: 0.92, green: 0.94, blue: 0.96)
        case .sunsetAce: return Color(red: 1.00, green: 0.86, blue: 0.72)
        case .stormFront: return Color(red: 0.50, green: 0.56, blue: 0.64)
        case .nightPatrol: return Color(red: 0.56, green: 0.64, blue: 0.78)
        }
    }

    var cloudSpeedMultiplier: Double {
        self == .stormFront ? 1.7 : 1.0
    }

    var supportsLightning: Bool {
        self == .stormFront
    }

    var litHangars: Bool {
        self == .nightPatrol
    }

    var brightTracers: Bool {
        self == .nightPatrol
    }

    private static func hexBands(_ values: [UInt32]) -> [Color] {
        values.map { hex in
            Color(
                red: Double((hex >> 16) & 0xFF) / 255.0,
                green: Double((hex >> 8) & 0xFF) / 255.0,
                blue: Double(hex & 0xFF) / 255.0
            )
        }
    }
}

import SwiftUI
import UIKit

// Design tokens from the Figma variables (Semantic, Light mode).

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Palette {
    // bg/*
    static let bgApp = Color(hex: 0xF0F3FB)
    static let bgDecor = Color(hex: 0xE6ECFC)
    static let bgGlass = Color(hex: 0xFFFFFF, opacity: 0.8)
    // surface/*
    static let surfaceDefault = Color(hex: 0xFFFFFF)
    static let surfaceSelected = Color(hex: 0xDEE7FF)
    // text/*
    static let textPrimary = Color(hex: 0x141A33)
    static let textSecondary = Color(hex: 0x5E6889)
    static let textTertiary = Color(hex: 0x8A93B2)
    static let textIconMuted = Color(hex: 0x535462)
    static let textLink = Color(hex: 0x19339E)
    static let textOnCta = Color(hex: 0xFFFFFF)
    static let labelPrimary = Color(hex: 0x000000)
    // accent, border, status, known
    static let accentDefault = Color(hex: 0x2F5BEA)
    static let borderDefault = Color(hex: 0xE3E9F7)
    static let borderStrong = Color(hex: 0xD4DAEA)
    static let borderFocus = Color(hex: 0x19339E)
    static let statusBadge = Color(hex: 0xE5484D)
    static let knownHighBg = Color(hex: 0xE5FDE8)     // status/success-bg
    static let knownHighText = Color(hex: 0x17663B)
    static let knownMidBg = Color(hex: 0xFBEFC6)
    static let knownMidText = Color(hex: 0x7A5300)
    static let knownLowBg = Color(hex: 0xF3E1EE)
    static let knownLowText = Color(hex: 0x7A2E66)
    // known tags are neutral grey since the 17 Dec update
    static let knownBg = Color(hex: 0xEEF0F6)
    static let knownText = Color(hex: 0x5E6889)
    static let chipOnBg = Color(hex: 0xFFFFFF)          // surface/chip-on-bg
    static let bgOverlay = Color(hex: 0x000000, opacity: 0.3)
    static let borderGrabber = Color(hex: 0xBEC9E9)
    static let ctaPrimaryBg = Color(hex: 0x19339E)
    static let ctaDisabledBg = Color(hex: 0xBEC9E9)     // border/grabber, used for disabled CTAs
    static let surfaceSubtle = Color(hex: 0xEEF3FF)
    static let surfaceChip = Color(hex: 0xEEF0F6)
    static let accentHighlight = Color(hex: 0xC4D4FF)
    static let accentPink = Color(hex: 0xC34390)
    static let accentPinkBg = Color(hex: 0xFCEBF5)
    static let accentPurple = Color(hex: 0x6B4FD8)
    static let accentPurpleBg = Color(hex: 0xEFEAFF)
    static let accentTeal = Color(hex: 0x188AA6)
    static let accentTealBg = Color(hex: 0xE3F4F8)
    static let statusError = Color(hex: 0xAC2A4A)
    static let statusErrorBg = Color(hex: 0xFFE2E2)
    static let ctaDestructiveBg = Color(hex: 0xAC2A4A)   // cta/destructive
    static let statusSuccess = Color(hex: 0x148633)
    static let statusSuccessBg = Color(hex: 0xE5FDE8)
    static let statusWarning = Color(hex: 0xAC5C22)
    static let statusWarningBg = Color(hex: 0xFFF8E2)
    static let statusWarningLine = Color(hex: 0xECCDAF)   // warning toast border (no variable in Figma)
    static let brandCard = Color(hex: 0x3C57C6)          // brand/card
    static let brandCardLine = Color(hex: 0x6C8BDB)      // brand/card-line
    static let brandGradientStart = Color(hex: 0x304ECA) // profile card gradient
    static let plusGoldEdge = Color(hex: 0xD1AF3E)       // Gaston Plus tag
    static let plusGoldMid = Color(hex: 0xEBCD69)
    static let appleBlack = Color(hex: 0x050708)
    static let googleText = Color(hex: 0x1F1F1F)
}

enum Radius {
    static let xs: CGFloat = 4
    static let tag: CGFloat = 6
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let sheet: CGFloat = 32
    static let full: CGFloat = 999
}

// MARK: - Typography (Onest)

enum OnestWeight: String {
    case medium = "Onest-Medium"
    case semibold = "Onest-SemiBold"
    case bold = "Onest-Bold"
    case extraBold = "Onest-ExtraBold"
}

/// A text role: font, size and CSS-style line height (Figma values).
struct TextRole {
    let weight: OnestWeight
    let size: CGFloat
    let lineHeight: CGFloat?      // nil = font's natural line height
    var tracking: CGFloat = 0
    var relativeTo: Font.TextStyle = .body

    var font: Font { .custom(weight.rawValue, size: size, relativeTo: relativeTo) }

    /// Extra spacing so that a line occupies `lineHeight` points, like CSS line-height.
    var extraLineSpacing: CGFloat {
        guard let lineHeight, let ui = UIFont(name: weight.rawValue, size: size) else { return 0 }
        return max(0, lineHeight - ui.lineHeight)
    }

    // Roles used in the Read screens.
    static let pageTitle = TextRole(weight: .bold, size: 24, lineHeight: 31, tracking: -0.5, relativeTo: .title2)
    static let pageSubtitle = TextRole(weight: .semibold, size: 16, lineHeight: 24)
    static let segment = TextRole(weight: .semibold, size: 16, lineHeight: 24)
    static let bodyMedium = TextRole(weight: .medium, size: 16, lineHeight: 24)
    static let actionExtraBold = TextRole(weight: .extraBold, size: 16, lineHeight: 24)
    static let linkSemibold = TextRole(weight: .semibold, size: 16, lineHeight: 24)
    static let buttonBold = TextRole(weight: .bold, size: 16, lineHeight: nil)
    static let cardSource = TextRole(weight: .semibold, size: 18, lineHeight: nil, relativeTo: .headline)
    static let cardMeta = TextRole(weight: .medium, size: 16, lineHeight: nil)
    static let cardTitle = TextRole(weight: .semibold, size: 18, lineHeight: 21.6, relativeTo: .headline)
    static let cardExcerpt = TextRole(weight: .medium, size: 16, lineHeight: 24)
    static let tagList = TextRole(weight: .bold, size: 14, lineHeight: 21, relativeTo: .footnote)
    static let tagFocused = TextRole(weight: .bold, size: 16, lineHeight: 24)
    static let navTitle = TextRole(weight: .bold, size: 18, lineHeight: nil, tracking: -0.5, relativeTo: .headline)
    static let articleTitle = TextRole(weight: .semibold, size: 24, lineHeight: 28.8, relativeTo: .title2)
    static let articleBody = TextRole(weight: .medium, size: 18, lineHeight: 27)
    static let articleLead = TextRole(weight: .semibold, size: 18, lineHeight: 27)
    static let topicLabel = TextRole(weight: .bold, size: 18, lineHeight: nil, relativeTo: .headline)
    static let sheetTitle = TextRole(weight: .bold, size: 24, lineHeight: nil, tracking: -0.5, relativeTo: .title2)
    static let sectionTitle = TextRole(weight: .bold, size: 18, lineHeight: nil, tracking: -0.5, relativeTo: .headline)
    static let rowLabel = TextRole(weight: .semibold, size: 16, lineHeight: nil, tracking: -0.5)
    // Words
    static let wordTerm = TextRole(weight: .bold, size: 16, lineHeight: nil)
    static let wordMeta = TextRole(weight: .medium, size: 16, lineHeight: nil)
    static let label = TextRole(weight: .semibold, size: 16, lineHeight: nil)
    static let sectionLabel = TextRole(weight: .bold, size: 16, lineHeight: 24)
    static let emptyTitle = TextRole(weight: .bold, size: 20, lineHeight: nil, tracking: -0.5)
    static let sheetWord = TextRole(weight: .semibold, size: 25, lineHeight: 28.75, tracking: -0.5, relativeTo: .title2)
    static let translationLarge = TextRole(weight: .semibold, size: 18, lineHeight: 24)
    static let tagSmall = TextRole(weight: .medium, size: 14, lineHeight: 20, relativeTo: .footnote)
    static let caption = TextRole(weight: .medium, size: 14, lineHeight: nil, relativeTo: .footnote)
    static let captionSemibold = TextRole(weight: .semibold, size: 14, lineHeight: nil, relativeTo: .footnote)
    static let navTitleSmall = TextRole(weight: .bold, size: 20, lineHeight: nil, relativeTo: .headline)
    static let tabLabel = TextRole(weight: .semibold, size: 10.5, lineHeight: 15.75, relativeTo: .caption2)
    static let tabLabelSelected = TextRole(weight: .bold, size: 10.5, lineHeight: 15.75, relativeTo: .caption2)
}

extension View {
    func textRole(_ role: TextRole) -> some View {
        font(role.font)
            .tracking(role.tracking)
            .lineSpacing(role.extraLineSpacing)
            .padding(.vertical, role.extraLineSpacing / 2)
    }
}

enum Layout {
    /// Space between the status bar (top safe area) and the page content.
    /// Figma has 8 (status bar 62, content at 70); raised to 16 after testing on a phone.
    static let pageTop: CGFloat = 16
}

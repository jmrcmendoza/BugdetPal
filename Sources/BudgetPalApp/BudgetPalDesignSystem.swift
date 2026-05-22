import BudgetPalCore
import SwiftUI

enum BudgetPalSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
}

enum BudgetPalBrand {
    static let blue = Color(red: 0.06, green: 0.42, blue: 0.78)
    static let teal = Color(red: 0.00, green: 0.66, blue: 0.53)
    static let mint = Color(red: 0.72, green: 0.94, blue: 0.86)
    static let ink = Color(red: 0.02, green: 0.10, blue: 0.14)
    static let authGradient = LinearGradient(
        colors: [blue, teal],
        startPoint: .leading,
        endPoint: .trailing
    )
}

enum BudgetPalTone: Equatable {
    case healthy
    case warning
    case risk
    case neutral
    case info

    var color: Color {
        switch self {
        case .healthy:
            return .green
        case .warning:
            return .orange
        case .risk:
            return .red
        case .neutral:
            return .secondary
        case .info:
            return .blue
        }
    }

    var iconName: String {
        switch self {
        case .healthy:
            return "checkmark.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .risk:
            return "xmark.octagon.fill"
        case .neutral:
            return "circle.fill"
        case .info:
            return "info.circle.fill"
        }
    }
}

struct BudgetPalLogoMark: View {
    var size: CGFloat = 44

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(BudgetPalBrand.mint.opacity(0.82))
                .frame(width: size * 0.54, height: size * 0.72)
                .offset(x: 0, y: size * 0.18)
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(BudgetPalBrand.authGradient)
                .frame(width: size * 0.66, height: size * 0.82)
                .offset(x: size * 0.18, y: size * 0.04)
                .overlay(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                        .fill(.white)
                        .frame(width: size * 0.25, height: size * 0.27)
                        .padding(.top, size * 0.18)
                        .padding(.trailing, size * 0.15)
                }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct BudgetPalAuthTextField: View {
    var title: String
    var systemImage: String
    @Binding var text: String
    var isSecure: Bool = false

    var body: some View {
        HStack(spacing: BudgetPalSpacing.md) {
            Image(systemName: systemImage)
                .font(.body.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 24)
            if isSecure {
                SecureField(title, text: $text)
                    .textContentType(.password)
            } else {
                TextField(title, text: $text)
                    .textContentType(.emailAddress)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    #endif
            }
        }
        .font(.body)
        .padding(.horizontal, BudgetPalSpacing.md)
        .frame(minHeight: 58)
        .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.secondary.opacity(0.18), lineWidth: 1)
        }
    }
}

struct BudgetPalAuthFeatureRow: View {
    var title: String
    var subtitle: String
    var systemImage: String
    var compact: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: BudgetPalSpacing.md) {
            ZStack {
                Circle()
                    .fill(BudgetPalBrand.mint.opacity(0.45))
                Image(systemName: systemImage)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(BudgetPalBrand.teal)
            }
            .frame(width: compact ? 38 : 50, height: compact ? 38 : 50)

            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(compact ? .budgetPalMetadata : .budgetPalBody)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct BudgetPalAuthPrimaryButton: View {
    var title: String
    var isEnabled: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(isEnabled ? BudgetPalBrand.authGradient : LinearGradient(colors: [.secondary.opacity(0.25)], startPoint: .leading, endPoint: .trailing))
                }
                .shadow(color: isEnabled ? BudgetPalBrand.teal.opacity(0.25) : .clear, radius: 14, y: 8)
        }
        .buttonStyle(BudgetPalPressButtonStyle())
        .disabled(!isEnabled)
    }
}

enum BudgetPalSurfaceStyle {
    case primary
    case secondary
    case inline
}

extension Font {
    static let budgetPalHeroMoney = Font.system(size: 52, weight: .bold, design: .rounded)
    static let budgetPalSectionTitle = Font.system(.headline, design: .rounded).weight(.semibold)
    static let budgetPalRowValue = Font.system(.body, design: .rounded).weight(.semibold)
    static let budgetPalBody = Font.system(.body, design: .default)
    static let budgetPalMetadata = Font.system(.caption, design: .default)
}

struct BudgetPalCard<Content: View>: View {
    var style: BudgetPalSurfaceStyle = .secondary
    var tone: BudgetPalTone = .neutral
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(color: shadowColor, radius: shadowRadius, x: 0, y: shadowY)
    }

    private var padding: CGFloat {
        switch style {
        case .primary:
            return BudgetPalSpacing.lg
        case .secondary:
            return BudgetPalSpacing.md
        case .inline:
            return BudgetPalSpacing.sm
        }
    }

    private var cornerRadius: CGFloat {
        switch style {
        case .primary:
            return 22
        case .secondary:
            return 16
        case .inline:
            return 12
        }
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .primary:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(tone.color.opacity(0.12))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.regularMaterial)
                }
        case .secondary:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Self.secondaryGroupedBackground)
        case .inline:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(tone.color.opacity(0.08))
        }
    }

    private var shadowColor: Color {
        switch style {
        case .primary:
            return .black.opacity(0.08)
        case .secondary:
            return .black.opacity(0.04)
        case .inline:
            return .clear
        }
    }

    private var shadowRadius: CGFloat {
        switch style {
        case .primary:
            return 16
        case .secondary:
            return 8
        case .inline:
            return 0
        }
    }

    private var shadowY: CGFloat {
        switch style {
        case .primary:
            return 8
        case .secondary:
            return 3
        case .inline:
            return 0
        }
    }

    private static var secondaryGroupedBackground: Color {
        #if os(iOS)
        return Color(.secondarySystemGroupedBackground)
        #else
        return Color.secondary.opacity(0.08)
        #endif
    }
}

struct BudgetPalSectionHeader: View {
    var title: String
    var subtitle: String?

    init(_ title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
            Text(title)
                .font(.budgetPalSectionTitle)
                .foregroundStyle(.primary)
                .textCase(nil)
            if let subtitle {
                Text(subtitle)
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
                    .textCase(nil)
            }
        }
        .padding(.top, BudgetPalSpacing.sm)
    }
}

struct BudgetPalStatusPill: View {
    var text: String
    var tone: BudgetPalTone
    var systemImage: String?

    init(_ text: String, tone: BudgetPalTone = .neutral, systemImage: String? = nil) {
        self.text = text
        self.tone = tone
        self.systemImage = systemImage
    }

    var body: some View {
        Label {
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        } icon: {
            Image(systemName: systemImage ?? tone.iconName)
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(tone.color)
        .padding(.horizontal, BudgetPalSpacing.sm)
        .padding(.vertical, BudgetPalSpacing.xs)
        .background(tone.color.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

struct BudgetPalEmptyState: View {
    var title: String
    var message: String?
    var tone: BudgetPalTone
    var systemImage: String?

    init(
        title: String,
        message: String? = nil,
        tone: BudgetPalTone = .neutral,
        systemImage: String? = nil
    ) {
        self.title = title
        self.message = message
        self.tone = tone
        self.systemImage = systemImage
    }

    var body: some View {
        BudgetPalCard(style: .inline, tone: tone) {
            HStack(alignment: .top, spacing: BudgetPalSpacing.sm) {
                Image(systemName: systemImage ?? tone.iconName)
                    .foregroundStyle(tone.color)
                    .font(.body.weight(.semibold))
                VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    if let message {
                        Text(message)
                            .font(.budgetPalMetadata)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct BudgetPalMetricRow: View {
    var title: String
    var value: String
    var tone: BudgetPalTone
    var systemImage: String?

    init(
        title: String,
        value: String,
        tone: BudgetPalTone = .neutral,
        systemImage: String? = nil
    ) {
        self.title = title
        self.value = value
        self.tone = tone
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: BudgetPalSpacing.sm) {
            Image(systemName: systemImage ?? tone.iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tone.color)
                .frame(width: 22)
            Text(title)
                .font(.budgetPalBody)
            Spacer(minLength: BudgetPalSpacing.md)
            Text(value)
                .font(.budgetPalRowValue)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, BudgetPalSpacing.xs)
    }
}

struct BudgetPalHeroMetric: View {
    var title: String
    var value: String
    var message: String
    var metadata: String
    var tone: BudgetPalTone
    var status: String

    var body: some View {
        VStack(alignment: .leading, spacing: BudgetPalSpacing.md) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                    Text(title)
                        .font(.budgetPalSectionTitle)
                    Text(metadata)
                        .font(.budgetPalMetadata)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                BudgetPalStatusPill(status, tone: tone)
            }

            Text(value)
                .font(.budgetPalHeroMoney)
                .foregroundStyle(tone == .risk ? BudgetPalTone.risk.color : .primary)
                .minimumScaleFactor(0.58)
                .lineLimit(1)

            HStack(alignment: .top, spacing: BudgetPalSpacing.sm) {
                Image(systemName: tone.iconName)
                    .foregroundStyle(tone.color)
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 2)
                Text(message)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
            }
        }
    }
}

struct BudgetPalProgressBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var title: String
    var value: String
    var progress: Double
    var tone: BudgetPalTone
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
            HStack {
                Text(title)
                    .font(.budgetPalMetadata.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value)
                    .font(.budgetPalMetadata.weight(.semibold))
                    .foregroundStyle(.primary)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(tone.color.opacity(0.14))
                    Capsule()
                        .fill(tone.color)
                        .frame(width: max(8, proxy.size.width * min(max(progress, 0), 1)))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: progress)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)

            if let caption {
                Text(caption)
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct BudgetPalPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

extension CategoryColorToken {
    var budgetPalColor: Color {
        switch self {
        case .green:
            return Color(red: 0.24, green: 0.74, blue: 0.44)
        case .blue:
            return Color(red: 0.18, green: 0.56, blue: 0.92)
        case .purple:
            return Color(red: 0.62, green: 0.43, blue: 0.92)
        case .orange:
            return Color(red: 0.92, green: 0.55, blue: 0.22)
        case .yellow:
            return Color(red: 0.88, green: 0.70, blue: 0.20)
        case .teal:
            return BudgetPalBrand.teal
        case .pink:
            return Color(red: 0.90, green: 0.38, blue: 0.62)
        case .gray:
            return .secondary
        }
    }

    var label: String {
        rawValue.capitalized
    }
}

struct BudgetPalCategoryIcon: View {
    var category: BudgetCategory?
    var fallbackKind: CategoryKind
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.14))
            Image(systemName: iconName)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var iconName: String {
        category?.iconSystemName ?? fallbackIcon
    }

    private var color: Color {
        (category?.colorToken ?? fallbackColor).budgetPalColor
    }

    private var fallbackColor: CategoryColorToken {
        switch fallbackKind {
        case .income:
            return .green
        case .bill:
            return .orange
        case .expense:
            return .blue
        }
    }

    private var fallbackIcon: String {
        switch fallbackKind {
        case .income:
            return "arrow.down.circle.fill"
        case .bill:
            return "calendar.badge.clock"
        case .expense:
            return "cart.fill"
        }
    }
}

struct BudgetPalBottomCTA: View {
    var title: String
    var systemImage: String
    var isEnabled: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(isEnabled ? BudgetPalBrand.authGradient : LinearGradient(colors: [.secondary.opacity(0.28)], startPoint: .leading, endPoint: .trailing))
                )
                .shadow(color: isEnabled ? BudgetPalBrand.teal.opacity(0.24) : .clear, radius: 14, y: 8)
        }
        .buttonStyle(BudgetPalPressButtonStyle())
        .disabled(!isEnabled)
    }
}

struct BudgetPalInsightCard: View {
    var title: String
    var summary: String
    var label: String
    var tone: BudgetPalTone
    var systemImage: String?

    var body: some View {
        BudgetPalCard(style: .secondary, tone: tone) {
            VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
                HStack(alignment: .top, spacing: BudgetPalSpacing.sm) {
                    Image(systemName: systemImage ?? tone.iconName)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(tone.color)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(title)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            BudgetPalStatusPill(label, tone: tone)
                        }
                        Text(summary)
                            .font(.budgetPalMetadata)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct BudgetPalSummaryHeader: View {
    var title: String
    var value: String
    var subtitle: String
    var tone: BudgetPalTone
    var systemImage: String
    var metrics: [(String, String)]

    var body: some View {
        BudgetPalCard(style: .primary, tone: tone) {
            VStack(alignment: .leading, spacing: BudgetPalSpacing.md) {
                HStack(alignment: .top, spacing: BudgetPalSpacing.md) {
                    Image(systemName: systemImage)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(tone.color)
                        .frame(width: 30)
                    VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                        Text(title)
                            .font(.budgetPalSectionTitle)
                        Text(value)
                            .font(.title.weight(.bold))
                            .foregroundStyle(.primary)
                            .minimumScaleFactor(0.72)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.budgetPalMetadata)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: BudgetPalSpacing.sm) {
                    ForEach(Array(metrics.enumerated()), id: \.offset) { _, metric in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(metric.0)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(metric.1)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}

struct BudgetPalCategoryBadge: View {
    var title: String
    var tone: BudgetPalTone
    var systemImage: String

    var body: some View {
        Label {
            Text(title)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        } icon: {
            Image(systemName: systemImage)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(tone.color)
        .padding(.horizontal, BudgetPalSpacing.sm)
        .padding(.vertical, 3)
        .background(tone.color.opacity(0.1), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

struct BudgetPalRecordRow: View {
    var title: String
    var subtitle: String
    var amount: String
    var category: String
    var tone: BudgetPalTone
    var systemImage: String
    var status: String?

    var body: some View {
        HStack(alignment: .center, spacing: BudgetPalSpacing.md) {
            ZStack {
                Circle()
                    .fill(tone.color.opacity(0.12))
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tone.color)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
                BudgetPalCategoryBadge(title: category, tone: tone, systemImage: "tag.fill")
            }

            Spacer(minLength: BudgetPalSpacing.sm)

            VStack(alignment: .trailing, spacing: BudgetPalSpacing.xs) {
                Text(amount)
                    .font(.budgetPalRowValue)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.trailing)
                if let status {
                    BudgetPalStatusPill(status, tone: tone)
                }
            }
        }
        .padding(.vertical, BudgetPalSpacing.xs)
    }
}

struct BudgetPalSettingsRow: View {
    var title: String
    var subtitle: String?
    var value: String?
    var tone: BudgetPalTone
    var systemImage: String

    init(
        title: String,
        subtitle: String? = nil,
        value: String? = nil,
        tone: BudgetPalTone = .neutral,
        systemImage: String
    ) {
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.tone = tone
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(alignment: .center, spacing: BudgetPalSpacing.md) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tone.color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                Text(title)
                    .font(.body.weight(.medium))
                if let subtitle {
                    Text(subtitle)
                        .font(.budgetPalMetadata)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: BudgetPalSpacing.md)
            if let value {
                Text(value)
                    .font(.budgetPalRowValue)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.vertical, BudgetPalSpacing.xs)
    }
}

struct BudgetPalOnboardingStepCard<Content: View>: View {
    var title: String
    var subtitle: String
    var tone: BudgetPalTone
    var systemImage: String
    @ViewBuilder var content: Content

    var body: some View {
        BudgetPalCard(style: .primary, tone: tone) {
            VStack(alignment: .leading, spacing: BudgetPalSpacing.lg) {
                VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
                    Image(systemName: systemImage)
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(tone.color)
                    Text(title)
                        .font(.title2.weight(.bold))
                    Text(subtitle)
                        .font(.budgetPalBody)
                        .foregroundStyle(.secondary)
                }

                content
            }
        }
    }
}

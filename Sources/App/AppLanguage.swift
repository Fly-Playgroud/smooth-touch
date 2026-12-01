import Foundation

/// App 界面语言偏好。
///
/// 通过本 App 偏好域中的 `AppleLanguages` 实现：系统在 App 启动时据此选择 `.lproj`，
/// 所以改动只在重启后生效。系统设置 → 通用 → 语言与地区 → 应用程序 里为本 App 指定语言时，
/// 写入的也是这个键。
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, english, simplifiedChinese

    private static let preferenceKey = "AppleLanguages"

    var id: String { rawValue }

    /// 写入 `AppleLanguages` 的语言代码；跟随系统时为 nil，表示删除该键。
    var languageCode: String? {
        switch self {
        case .system: return nil
        case .english: return "en"
        case .simplifiedChinese: return "zh-Hans"
        }
    }

    /// Picker 中显示的名称。具体语言始终用该语言自身书写，不随界面语言变化。
    var displayName: String {
        switch self {
        case .system: return String(localized: "Follow System")
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }

    /// 从偏好域读取当前生效的语言偏好（每次调用都会读取偏好，调用方应自行缓存）。
    ///
    /// 只读取本 App 偏好域：`UserDefaults.standard.array(forKey:)` 会回落到全局域，
    /// 拿到的是系统语言列表，无法区分"跟随系统"和"手动指定"。
    /// 存储值按系统的本地化匹配规则映射到支持的语言（如 `zh-Hans-CN` → 简体中文，
    /// 不支持的 `ja` → 开发语言英文），使显示结果与界面实际使用的语言一致。
    ///
    /// - Returns: 偏好域中没有该键时返回 `.system`，否则返回实际生效的语言。
    static func loadSaved() -> AppLanguage {
        guard let bundleID = Bundle.main.bundleIdentifier,
              let domain = UserDefaults.standard.persistentDomain(forName: bundleID),
              let first = (domain[preferenceKey] as? [String])?.first else { return .system }
        let supported = allCases.compactMap(\.languageCode)
        let matched = Bundle.preferredLocalizations(from: supported, forPreferences: [first]).first
        return allCases.first { $0.languageCode == matched } ?? .english
    }

    /// 保存偏好到本 App 偏好域，下次启动生效。
    ///
    /// - Side effects: 修改本 App 偏好域中的 `AppleLanguages`；选 `.system` 时删除该键。
    func save() {
        let defaults = UserDefaults.standard
        if let code = languageCode {
            defaults.set([code], forKey: Self.preferenceKey)
        } else {
            defaults.removeObject(forKey: Self.preferenceKey)
        }
    }
}

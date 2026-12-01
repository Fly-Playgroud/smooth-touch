# Spec: 界面双语支持（English / 简体中文）

## Objective

Smooth Touch 目前所有界面文案都是硬编码的英文。首要目标是让 App 支持**英文和简体中文**两种界面语言。

**用户故事**
- 系统语言是简体中文时，打开 App，菜单栏面板、设置窗口里各个面板、提示文字全部显示中文。
- 系统语言是其他语言（包括繁体中文、日语）时，显示英文。
- 不想跟随系统时，可以在 App 内手动选择"跟随系统 / English / 简体中文"，重启 App 后生效。

## 范围

**要做**
- 所有用户能看到的界面文案：菜单栏面板、设置窗口里的 7 个面板（指针、拖移、边缘续航、手势、亮度、键盘、关于）、示意图标注、Picker 选项、按钮、状态值、亮度 HUD。
- 枚举模型里返回给界面的标题和说明：`Pane.title`、`CurvePreset.title`、`GestureAction.title/detail`、`KeyActionKind.title`，以及 `KeyNames` 中带文字的键名（例如 "Record…"、"Space"、"Return"）。
- 带插值或格式化的文案，例如 `"Version \(version)"`、`"\(Int(maxV)) mm/s"`，要整句本地化，不能拼接字符串。
- App 内语言选择："关于"面板的"状态"区域新增一个 Picker，放在"开机自启"旁边，有三个选项：跟随系统 / English / 简体中文。
- 本次改动到的源文件，如果顶部还没有修改声明，要补上（许可证要求，见 `NOTICE`）。

**不做**
- `NSLog` 日志文本，保持英文。
- 菜单栏图标、SF Symbols 名称、UserDefaults 键名、bundle id。
- README 双语化（见 Open Questions）。
- 繁体中文和其他语言。

## 行为定义

### 语言解析
- 默认（跟随系统）：由 macOS 根据系统首选语言列表，在 App 声明支持的语言 `en`、`zh-Hans` 中选择；匹配不上就回退到开发语言 `en`。
- 手动选择 English 或简体中文：写入本 App 域下的 `AppleLanguages`，值为 `["en"]` 或 `["zh-Hans"]`；选回"跟随系统"就删除这个键。
- 切换后弹出提示"重启 Smooth Touch 后生效"，并提供"立即重启"按钮（重新打开自身后退出）。不要求热切换。
- 用户在 系统设置 → 通用 → 语言与地区 → 应用程序 里为本 App 单独指定的语言，同样写在本 App 域的 `AppleLanguages`，所以 App 内的 Picker 要能正确显示这个值：按系统的本地化匹配规则，把存储值映射到界面实际使用的语言（例如 `zh-Hans-CN` 显示为简体中文；`ja` 这类不支持的语言会回退到开发语言，显示为 English），这样用户随时能选回"跟随系统"来删除这个键。

### 文案规范
- 中文用语遵循 macOS 简体中文界面的习惯：Trackpad → 触控板，Pointer → 指针，Accessibility → 辅助功能，Mission Control → 调度中心，Spotlight 保留原词，Quick Look → 快速查看，Look Up → 查询。
- 单位和数值格式（`mm/s`、`×`、`%`、`ms`）中英文保持一致，只翻译单位以外的文字。
- 中文标点用全角，中英文和数字之间加空格。

## Tech Stack

- 沿用现有构建方式：Swift + C，通过 `build.sh` 直接调用 `swiftc` / `clang` 构建，只依赖 Command Line Tools，不引入 Xcode 工程和 SwiftPM。
- 本地化格式：`Resources/<lang>.lproj/Localizable.strings`（UTF-8）。不用 String Catalog（`.xcstrings`），因为它需要 Xcode 编译，Command Line Tools 里没有。
- SwiftUI 字面量（`Text("…")`、`Toggle("…")`、`Section("…")` 等）会自动作为 `LocalizedStringKey` 在 `Bundle.main` 中查找。非字面量的 `String` 用 `String(localized:)` 本地化，或者把参数类型改成 `LocalizedStringKey`。
- 最低系统版本仍然是 macOS 13（`String(localized:)` 需要 macOS 12 及以上，满足）。

## Commands

```bash
# 构建（会把 Resources/*.lproj 拷贝进 .app）
./build.sh

# 校验 .strings 语法
plutil -lint Resources/en.lproj/Localizable.strings Resources/zh-Hans.lproj/Localizable.strings

# 校验键完整性：两种语言的键集合一致，且源码中的本地化键都能在 .strings 中找到
swift scripts/check-localization.swift

# 源码中新增或修改英文文案后，重新生成英文 strings（键即英文原文）
swift scripts/check-localization.swift --emit-en

# 用指定语言启动做手动验证（不改动持久设置）
build/SmoothTouch.app/Contents/MacOS/SmoothTouch -AppleLanguages '(zh-Hans)'
build/SmoothTouch.app/Contents/MacOS/SmoothTouch -AppleLanguages '(en)'
```

## Project Structure

```
Resources/
  Info.plist                      → 新增 CFBundleDevelopmentRegion=en、CFBundleLocalizations=[en, zh-Hans]
  en.lproj/Localizable.strings    → 英文（开发语言，键即英文原文）
  zh-Hans.lproj/Localizable.strings → 简体中文
Sources/App/                      → 模型里的标题改为本地化返回；新增语言偏好的读写
Sources/Views/                    → 文案改为可本地化写法；"关于"面板新增语言 Picker
scripts/check-localization.swift  → 键提取与完整性校验
build.sh                          → 拷贝 .lproj 到 Contents/Resources
docs/specs/                       → 规格说明
```

## Code Style

- 键直接用英文原文（与现有文案一致），方便对照，也避免改动大量调用点。
- 新增和修改的注释用中文。已有的英文注释不做翻译，只在修改到的地方按需调整。
- 有限选项用 `enum`。

下面的示例只演示写法，不是完整接口。

```swift
/// App 界面语言偏好。
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, english, simplifiedChinese
    var id: String { rawValue }

    /// 写入 `AppleLanguages` 的语言代码；跟随系统时为 nil，表示删除该键。
    var languageCode: String? {
        switch self {
        case .system: return nil
        case .english: return "en"
        case .simplifiedChinese: return "zh-Hans"
        }
    }

    /// Picker 中显示的名称。各语言名称始终用它自己的语言显示，不随界面语言变化。
    var displayName: String {
        switch self {
        case .system: return String(localized: "Follow System")
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }
}
```

## Testing Strategy

- 项目没有测试框架，也没有 SwiftPM 测试目标。本次不引入测试框架，靠脚本校验加手动验证。
- **自动校验**（`swift scripts/check-localization.swift`，作为提交前检查）：
  - `plutil -lint` 两个 `.strings` 文件
  - `en` 和 `zh-Hans` 的键集合完全一致
  - 从源码中提取 SwiftUI 控件的字符串字面量、`LocalizedStringKey` 具名参数和 `String(localized:)` 的键，确认全部存在于 `.strings` 中，并且 `.strings` 里没有源码已经不用的键。Command Line Tools 里的 `genstrings` 必须装 Xcode 才能用，所以由脚本用正则自己提取
  - 本地化文案里不能用插值（插值生成的占位符类型没法可靠推断），要改成 `String(format: String(localized: "…%@…"), x)`
  - 同一个键在两种语言中的格式占位符（`%@`、`%lld`、`%.0f` 等）数量和类型一致
- **手动验证**：分别用 `-AppleLanguages '(zh-Hans)'` 和 `'(en)'` 启动，逐个面板检查（见 Success Criteria）。命令行参数只对这一次启动生效，不会写入偏好域，所以这时"关于"面板里的语言 Picker 仍然显示已保存的偏好，这是正常现象，不是 bug。

## Boundaries

- **Always**
  - 每次改动后运行 `./build.sh` 和 `swift scripts/check-localization.swift`，都通过了才能汇报完成
  - 新增界面文案必须同时补上 `en` 和 `zh-Hans` 两份翻译
  - 改动到的源文件顶部保留或补上修改声明
- **Ask first**
  - 改动触控引擎 `engine.c` 的行为
  - 修改 bundle id、App 名称、默认配置
  - 引入第三方依赖或 Xcode 工程
- **Never**
  - 删除或改写 `LICENSE`、`NOTICE` 和其中的版权信息
  - 用字符串拼接的方式组合需要翻译的句子
  - 在仓库里放实施计划或任务拆分文件

## Success Criteria

1. `./build.sh` 构建成功，`.app` 的 `Contents/Resources` 下有 `en.lproj` 和 `zh-Hans.lproj`。
2. `swift scripts/check-localization.swift` 通过：键集合一致、没有缺失的键、占位符一致。
3. 用 `zh-Hans` 启动：菜单栏面板和设置窗口的 7 个面板里，**没有残留英文界面文案**。允许保留英文的：Smooth Touch、Spotlight、Siri、macOS、libinput、Linux 这类专有名词，键名 F1–F20 和单位。
4. 用 `en` 启动：界面与改动前的英文界面一致，没有出现键名或缺失翻译。
5. App 内语言 Picker：
   - 切到"简体中文"并重启后界面变成中文；切回"跟随系统"并重启后，恢复按系统语言显示
   - 在系统设置里为本 App 单独指定语言后，Picker 显示的值正确
6. 动态文案正确：版本号、触控板尺寸、曲线图的 mm/s 标注、键位录制状态在两种语言下都能正确显示。
7. 改动到的源文件都带有修改声明。

## Open Questions

1. **README 是否要双语**：本次不做。之后如果要发布，可以加一份 `README.zh-CN.md`。

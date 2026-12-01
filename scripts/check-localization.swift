// 界面本地化校验脚本。
//
// 用法（在任意目录下）：
//   swift scripts/check-localization.swift            校验，失败时以非 0 退出
//   swift scripts/check-localization.swift --emit-en  用源码中提取到的键重新生成 en.lproj/Localizable.strings，随后执行校验
//
// 校验内容：
//   1. 语言列表：Resources/*.lproj 与 Info.plist 的 CFBundleLocalizations 一致，且包含 en
//   2. 每种语言的 Localizable.strings 都能解析
//   3. 源码中提取到的每个键都存在于 en 中，en 中也没有源码已不再使用的键
//   4. 每种非 en 语言与 en 的键集合一致、译文非空、格式占位符序列一致
//   5. 完整性：界面层（auditedDirs）中含字母的字符串字面量，要么被提取为键，
//      要么处于明确的非翻译上下文（verbatim:、systemImage: 等），要么只含格式符和单位，要么在白名单中
//   6. 源码中不允许多行字面量和原始字符串，避免正则漏检
//
// 键的提取规则：Command Line Tools 中没有可用的 genstrings，这里用正则识别
//   - SwiftUI 控件与修饰符的首个字符串字面量参数（Pattern.control）
//   - 自定义视图中类型为 LocalizedStringKey 的具名参数（Pattern.namedArgument）
//   - String(localized: "…")
// 新增其他接收 LocalizedStringKey 的控件或参数时，需要同步扩充 Pattern 中的列表；
// 遗漏时第 5 项会把对应文案报为"未本地化"。

import Foundation

let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let sourceDirs = ["Sources/App", "Sources/Views"]
/// 完整性检查只覆盖界面层；App 层中大量字面量是偏好键、路径等非界面文本。
let auditedDirs: Set = ["Sources/Views"]
let developmentLanguage = "en"
/// 无法按格式自动识别的非界面字面量（单个单词的 SF Symbol 名）。
let allowedLiterals: Set = ["keyboard"]

/// 预编译的正则。
enum Pattern {
    /// Swift 单行字符串字面量，捕获组 1 为内容。
    static let literalBody = #""((?:[^"\\\n]|\\.)*)""#
    static let literal = compile(literalBody)
    static let control = compile(#"\b(?:Text|Toggle|Button|Section|Picker|LabeledContent|Label|Link|TextField|Window|alert)\(\s*"# + literalBody)
    static let namedArgument = compile(#"\b(?:title|help|label):\s*"# + literalBody)
    static let localizedString = compile(#"\bString\(localized:\s*"# + literalBody)
    static let placeholder = compile(#"(%(?:\d+\$)?[-+ #0']*\d*(?:\.\d+)?(?:hh|h|ll|l|q|L|z|t|j)?[@dDiuUxXoOfFeEgGaAcCsSp])"#)
    /// 字面量之前（同一行内）出现这些上下文时，视为非界面文本。
    static let nonTranslatableContext = compile(#"\b(?:verbatim|systemName|systemImage|id|forInfoDictionaryKey|string|fileURLWithPath):\s*$"#)
    /// 只含 SF Symbol 名（小写、点分隔）的字面量。
    static let symbolName = compile(#"^[a-z0-9]+(?:\.[a-z0-9]+)+$"#)
    /// 格式串中允许出现的单位。
    static let unit = compile(#"\b(?:mm/s|mm|ms)\b"#)

    static func compile(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
}

struct SourceFile {
    let path: String
    /// 去掉注释后的代码，字符位置与原文一一对应（注释替换为空格，保留换行）。
    let code: String
}

/// 一个字符串字面量在代码中的位置和内容。
struct Literal {
    let location: Int
    let raw: String
}

// MARK: - 通用工具

func matches(_ re: NSRegularExpression, in text: String) -> [NSTextCheckingResult] {
    re.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
}

/// 返回所有匹配的第 1 个捕获组及其位置。
func captureLiterals(_ re: NSRegularExpression, in text: String) -> [Literal] {
    let ns = text as NSString
    return matches(re, in: text).map { Literal(location: $0.range(at: 1).location, raw: ns.substring(with: $0.range(at: 1))) }
}

/// 把 Swift 字面量中的转义序列还原为实际字符。
func unescapeSwift(_ s: String) -> String {
    var out = ""
    var it = s.makeIterator()
    while let c = it.next() {
        guard c == "\\", let n = it.next() else { out.append(c); continue }
        switch n {
        case "n": out.append("\n")
        case "t": out.append("\t")
        default: out.append(n)
        }
    }
    return out
}

/// 把字符串转义为 .strings 文件中的引号内文本。
func escapeStrings(_ s: String) -> String {
    s.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "\n", with: "\\n")
}

/// 去掉 `//` 与 `/* */` 注释，字符串内的同名符号不受影响。
///
/// 注释字符替换为空格、换行保留，使正则匹配到的位置与原文对应。
func stripComments(_ text: String) -> String {
    enum State { case code, string, lineComment, blockComment }
    var state = State.code
    var out = [Character]()
    let chars = Array(text)
    var i = 0
    while i < chars.count {
        let c = chars[i], next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
        switch state {
        case .code:
            if c == "/" && next == "/" { state = .lineComment; out.append(" ") }
            else if c == "/" && next == "*" { state = .blockComment; out.append(" ") }
            else { if c == "\"" { state = .string }; out.append(c) }
        case .string:
            out.append(c)
            if c == "\\", let n = next { out.append(n); i += 1 }
            else if c == "\"" || c == "\n" { state = .code }
        case .lineComment:
            if c == "\n" { state = .code; out.append(c) } else { out.append(" ") }
        case .blockComment:
            if c == "*" && next == "/" { state = .code; out.append(contentsOf: "  "); i += 1 }
            else { out.append(c == "\n" ? "\n" : " ") }
        }
        i += 1
    }
    return String(out)
}

/// 去掉字面量中的 `\( … )` 插值片段（支持嵌套括号）。
func removeInterpolations(_ s: String) -> String {
    var out = "", depth = 0
    var chars = Array(s)[...]
    while let c = chars.popFirst() {
        if depth == 0 && c == "\\" && chars.first == "(" { chars.removeFirst(); depth = 1; continue }
        if depth > 0 {
            if c == "(" { depth += 1 } else if c == ")" { depth -= 1 }
            continue
        }
        out.append(c)
    }
    return out
}

/// 提取格式占位符序列，忽略 %%。
func placeholders(_ s: String) -> [String] {
    captureLiterals(Pattern.placeholder, in: s.replacingOccurrences(of: "%%", with: "")).map(\.raw)
}

// MARK: - 源码

func loadSources() -> (files: [SourceFile], failures: [String]) {
    var files: [SourceFile] = [], failures: [String] = []
    let fm = FileManager.default
    for dir in sourceDirs {
        let url = repoRoot.appendingPathComponent(dir)
        let names = (try? fm.contentsOfDirectory(atPath: url.path))?.filter { $0.hasSuffix(".swift") }.sorted() ?? []
        for name in names {
            let path = "\(dir)/\(name)"
            guard let text = try? String(contentsOf: url.appendingPathComponent(name), encoding: .utf8) else {
                failures.append("无法读取源码：\(path)")
                continue
            }
            let code = stripComments(text)
            if code.contains("\"\"\"") || code.contains("#\"") {
                failures.append("\(path)：不要使用多行字面量或原始字符串，校验脚本无法可靠识别")
            }
            files.append(SourceFile(path: path, code: code))
        }
    }
    return (files, failures)
}

/// 提取单个文件中作为本地化键的字面量。
func keyLiterals(in file: SourceFile) -> [Literal] {
    [Pattern.control, Pattern.namedArgument, Pattern.localizedString]
        .flatMap { captureLiterals($0, in: file.code) }
        .filter { !$0.raw.isEmpty }
}

/// 提取全部本地化键，键 → 首次出现的文件。
func extractKeys(_ files: [SourceFile]) -> (keys: [String: String], failures: [String]) {
    var keys: [String: String] = [:], failures: [String] = []
    for file in files {
        for lit in keyLiterals(in: file) {
            // 插值生成的键依赖参数类型（%@ / %lld …），正则无法可靠推断，统一要求改成显式格式串
            if lit.raw.contains("\\(") {
                failures.append("\(file.path)：本地化文案中不要使用插值，请改用 String(format: String(localized: \"…%@…\"), x)：\(lit.raw)")
                continue
            }
            let key = unescapeSwift(lit.raw)
            if keys[key] == nil { keys[key] = file.path }
        }
    }
    return (keys, failures)
}

/// 判断一个未被提取的字面量是否属于允许的非界面文本。
func isNonTranslatable(_ lit: Literal, in code: NSString) -> Bool {
    let text = unescapeSwift(removeInterpolations(lit.raw))
    let withoutPlaceholders = placeholders(text).reduce(text) { $0.replacingOccurrences(of: $1, with: "") }
    let stripped = Pattern.unit.stringByReplacingMatches(
        in: withoutPlaceholders, range: NSRange(location: 0, length: (withoutPlaceholders as NSString).length), withTemplate: "")
    if stripped.rangeOfCharacter(from: .letters) == nil { return true }
    if allowedLiterals.contains(text) || !matches(Pattern.symbolName, in: text).isEmpty { return true }
    // 取字面量起始引号之前、同一行内的文本判断上下文
    let quote = lit.location - 1
    let newline = code.range(of: "\n", options: .backwards, range: NSRange(location: 0, length: quote))
    let lineStart = newline.location == NSNotFound ? 0 : newline.location + 1
    let prefix = code.substring(with: NSRange(location: lineStart, length: quote - lineStart))
    return !matches(Pattern.nonTranslatableContext, in: prefix).isEmpty
}

/// 完整性检查：界面层中未本地化的含字母字面量。
func auditUnlocalizedLiterals(_ files: [SourceFile]) -> [String] {
    files.filter { auditedDirs.contains(($0.path as NSString).deletingLastPathComponent) }.flatMap { file -> [String] in
        let keyLocations = Set(keyLiterals(in: file).map(\.location))
        let code = file.code as NSString
        return captureLiterals(Pattern.literal, in: file.code)
            .filter { !keyLocations.contains($0.location) && !isNonTranslatable($0, in: code) }
            .map { "\(file.path)：未本地化的界面文案（改用可本地化写法，或用 Text(verbatim:) 标明无需翻译）：\"\($0.raw)\"" }
    }
}

// MARK: - strings 文件

func stringsURL(_ lang: String) -> URL {
    repoRoot.appendingPathComponent("Resources/\(lang).lproj/Localizable.strings")
}

/// 从 Resources/*.lproj 推导语言列表，并与 Info.plist 交叉校验。
func discoverLanguages() -> (languages: [String], failures: [String]) {
    var failures: [String] = []
    let resources = repoRoot.appendingPathComponent("Resources")
    let dirs = (try? FileManager.default.contentsOfDirectory(atPath: resources.path)) ?? []
    let languages = dirs.filter { $0.hasSuffix(".lproj") }.map { String($0.dropLast(".lproj".count)) }.sorted()
    let plist = NSDictionary(contentsOf: resources.appendingPathComponent("Info.plist"))
    let declared = (plist?["CFBundleLocalizations"] as? [String]) ?? []
    if Set(declared) != Set(languages) {
        failures.append("Info.plist 的 CFBundleLocalizations \(declared) 与 Resources 中的 lproj \(languages) 不一致")
    }
    if !languages.contains(developmentLanguage) { failures.append("缺少开发语言 \(developmentLanguage).lproj") }
    return (languages, failures)
}

func loadStrings(_ lang: String) -> Result<[String: String], Error> {
    Result {
        let data = try Data(contentsOf: stringsURL(lang))
        guard let dict = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String] else {
            throw CocoaError(.propertyListReadCorrupt)
        }
        return dict
    }
}

/// 把一种非 en 语言与 en 比较。
func compareTranslation(_ lang: String, _ table: [String: String], with en: [String: String]) -> [String] {
    var failures = Set(en.keys).symmetricDifference(table.keys).sorted().map { "\(lang) 与 en 键不一致：\($0)" }
    for (key, value) in table.sorted(by: { $0.key < $1.key }) {
        if value.trimmingCharacters(in: .whitespaces).isEmpty { failures.append("\(lang) 译文为空：\(key)") }
        guard let enValue = en[key] else { continue }
        let expected = placeholders(enValue), actual = placeholders(value)
        if expected != actual { failures.append("\(lang) 占位符不一致：\(key)  en=\(expected) \(lang)=\(actual)") }
    }
    return failures
}

/// 执行全部校验，返回失败信息。
func validate(sourceKeys: [String: String]) -> [String] {
    let (languages, langFailures) = discoverLanguages()
    var failures = langFailures
    var tables: [String: [String: String]] = [:]
    for lang in languages {
        switch loadStrings(lang) {
        case .success(let t): tables[lang] = t
        case .failure(let e): failures.append("\(lang)：无法解析 Localizable.strings（\(e.localizedDescription)）")
        }
    }
    guard let en = tables[developmentLanguage] else { return failures }
    failures += Set(sourceKeys.keys).subtracting(en.keys).sorted().map { "en 缺少源码中的键（\(sourceKeys[$0]!)）：\($0)" }
    failures += Set(en.keys).subtracting(sourceKeys.keys).sorted().map { "en 中有源码未使用的键：\($0)" }
    for (lang, table) in tables.sorted(by: { $0.key < $1.key }) where lang != developmentLanguage {
        failures += compareTranslation(lang, table, with: en)
    }
    return failures
}

/// 生成英文 strings：键即英文原文；已有且与键不同的英文措辞保留不覆盖。
func emitEnglish(_ keys: [String: String]) throws {
    let existing = (try? loadStrings(developmentLanguage).get()) ?? [:]
    var body = "/* 由 scripts/check-localization.swift --emit-en 生成，键即英文原文。 */\n\n"
    for key in keys.keys.sorted() {
        body += "\"\(escapeStrings(key))\" = \"\(escapeStrings(existing[key] ?? key))\";\n"
    }
    try body.write(to: stringsURL(developmentLanguage), atomically: true, encoding: .utf8)
    print("已写入 \(keys.count) 个键到 \(stringsURL(developmentLanguage).path)")
}

// MARK: - 入口

let (sources, loadFailures) = loadSources()
let (sourceKeys, keyFailures) = extractKeys(sources)
var failures = loadFailures + keyFailures + auditUnlocalizedLiterals(sources)

if CommandLine.arguments.contains("--emit-en") {
    do { try emitEnglish(sourceKeys) } catch { failures.append("写入 en 失败：\(error)") }
}
failures += validate(sourceKeys: sourceKeys)

if failures.isEmpty {
    print("本地化校验通过：\(sourceKeys.count) 个键")
} else {
    failures.forEach { FileHandle.standardError.write(Data("✗ \($0)\n".utf8)) }
    exit(1)
}

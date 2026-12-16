import Foundation
import QtBridge

// On Windows, directly iterating Runs references private BigString metadata
// missing from FoundationEssentials.dll (swiftlang/swift#88132).
extension AttributedString.Runs {
    var sequence: AnySequence<Element> { AnySequence(self) }
}

extension AttributedString {
    func runAttributes(at index: Index) -> AttributeContainer {
        let next = self.index(afterUnicodeScalar: index)
        return self[index..<next].runs.sequence.makeIterator().next()?.attributes ?? AttributeContainer()
    }
}

extension AttributeScopes {
    public var swiftUI: SwiftUIAttributes.Type { SwiftUIAttributes.self }
    public struct SwiftUIAttributes: AttributeScope {
        public let font: FontAttribute
        public let kern: KerningAttribute
        public let tracking: TrackingAttribute
        public let foregroundColor: ForegroundColorAttribute
        public let strikethroughStyle: StrikethroughStyleAttribute
        public let underlineStyle: UnderlineStyleAttribute
        public let backgroundColor: BackgroundColorAttribute
        public let foundation: FoundationAttributes

        @frozen public enum StrikethroughStyleAttribute: AttributedStringKey {
            public typealias Value = Text.LineStyle
            public static let name = "SwiftUI.StrikethroughStyle"
        }
        public enum UnderlineStyleAttribute: AttributedStringKey {
            public typealias Value = Text.LineStyle
            public static let name = "SwiftUI.UnderlineStyle"
        }
        @frozen public enum KerningAttribute: CodableAttributedStringKey {
            public typealias Value = CGFloat
            public static let name = "SwiftUI.Kern"
        }
        @frozen public enum TrackingAttribute: CodableAttributedStringKey {
            public typealias Value = CGFloat
            public static let name = "SwiftUI.Tracking"
        }
        public enum FontAttribute: AttributedStringKey {
            public typealias Value = Font
            public static let name = "SwiftUI.Font"
        }
        public enum ForegroundColorAttribute: AttributedStringKey {
            public typealias Value = Color
            public static let name = "SwiftUI.ForegroundColor"
        }
        public enum BackgroundColorAttribute: AttributedStringKey {
            public typealias Value = Color
            public static let name = "SwiftUI.BackgroundColor"
        }
    }
}

extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.SwiftUIAttributes, T>) -> T { self[T.self] }
}

extension Text {
    func configure(_ text: AttributedString, on widget: UnsafeMutableRawPointer, in environment: EnvironmentValues) {
        qs_attributed_begin(widget)
        appendRuns(text, to: widget, in: environment, using: qs_attributed_append)
        qs_attributed_finish(widget, environment.selectableText ? 1 : 0, environment.lineSpacing)
    }

    func appendRuns(_ text: AttributedString, to target: UnsafeMutableRawPointer, in environment: EnvironmentValues,
                    using append: QSAppendTextRun) {
        for run in text.runs.sequence {
            let value = String(text[run.range].characters)
            let font = run.font
            func resolved(_ decoration: TextLineDecoration?, _ runStyle: Text.LineStyle?) -> Text.LineStyle? {
                if let decoration { return decoration.resolve(runStyle) }
                return runStyle
            }
            let underline = resolved(underlineOverride ?? environment.textUnderline, run.underlineStyle)
            let strike = resolved(strikethroughOverride ?? environment.textStrikethrough, run.strikethroughStyle)
            value.withCString { bytes in
                append(target, bytes, value.utf8.count, run.link?.absoluteString ?? "",
                                     run.foregroundColor?.hex(environment.colorScheme) ?? "",
                                     run.backgroundColor?.hex(environment.colorScheme) ?? "",
                                     font?.qtFamily ?? "", Double(font?.size ?? 0), font?.qtWeight ?? 400, font?.slanted == true ? 1 : 0,
                                     underline?.pattern.qt ?? 0, underline?.color?.hex(environment.colorScheme) ?? "",
                                     strike?.pattern.qt ?? 0, strike?.color?.hex(environment.colorScheme) ?? "", Double(run.tracking ?? run.kern ?? .nan))
            }
        }
    }
}

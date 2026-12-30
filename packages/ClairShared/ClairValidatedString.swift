/// An identifier or fingerprint that is a checked string: `init(_:)` does the checking and throws the type's own error.
/// On the wire it is that bare string, and decoding checks it again and throws the same error.
public protocol ClairValidatedString: RawRepresentable, Codable, Hashable, Sendable, CustomStringConvertible
where RawValue == String {
  init(_ rawValue: String) throws
}

extension ClairValidatedString {
  public init?(rawValue: String) {
    guard let value = try? Self(rawValue) else { return nil }
    self = value
  }

  public var description: String { rawValue }

  public init(from decoder: Decoder) throws {
    try self.init(decoder.singleValueContainer().decode(String.self))
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

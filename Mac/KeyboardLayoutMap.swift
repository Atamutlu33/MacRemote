import Carbon
import CoreGraphics

/// Maps characters to (key code, modifier flags) for the current keyboard layout,
/// so text can be typed as real key presses (needed for secure fields like the lock screen).
enum KeyboardLayoutMap {
    struct Key {
        let code: CGKeyCode
        let flags: CGEventFlags
    }

    static func current() -> [Character: Key] {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return [:]
        }
        let layoutData = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        let shift = UInt32((shiftKey >> 8) & 0xFF)
        let option = UInt32((optionKey >> 8) & 0xFF)
        let modifierSets: [(state: UInt32, flags: CGEventFlags)] = [
            (0, []),
            (shift, .maskShift),
            (option, .maskAlternate),
            (shift | option, [.maskShift, .maskAlternate]),
        ]

        var map: [Character: Key] = [:]
        layoutData.withUnsafeBytes { raw in
            guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return }
            for set in modifierSets {
                for code in 0..<128 {
                    var deadKeyState: UInt32 = 0
                    var characters = [UniChar](repeating: 0, count: 4)
                    var length = 0
                    let status = UCKeyTranslate(
                        layout,
                        UInt16(code),
                        UInt16(kUCKeyActionDown),
                        set.state,
                        UInt32(LMGetKbdType()),
                        OptionBits(kUCKeyTranslateNoDeadKeysMask),
                        &deadKeyState,
                        characters.count,
                        &length,
                        &characters
                    )
                    guard status == noErr, length == 1,
                          let character = String(utf16CodeUnits: characters, count: length).first,
                          map[character] == nil else { continue }
                    map[character] = Key(code: CGKeyCode(code), flags: set.flags)
                }
            }
        }
        return map
    }
}

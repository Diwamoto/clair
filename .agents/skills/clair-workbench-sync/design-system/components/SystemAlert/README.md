# SystemAlert

A stand-in for the macOS system alert Clair shows after a crash. It is not Clair glass; it exists so screens can be laid out.

- From `ClairCrashReport.swift`: an `NSAlert` with 「issue を作成」 and 「閉じる」. issue を作成 opens a prefilled GitHub issue with the exception and the crashed thread's top frames.
- The system draws it. Its colours here are written in by hand, not tokens; don't reuse them.
- Props: `title`, `message`, `buttons` (the first is the default).

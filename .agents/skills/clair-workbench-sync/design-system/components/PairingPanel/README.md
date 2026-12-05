# PairingPanel

The Mac side of pairing an iPhone: issue a code and show it as a QR code, with the fingerprint to compare.

- From `ClairPairingBootstrapView.swift`: `title`, a button, then a 180 pt QR code, the code and fingerprint in mono `chrome`, the expiry and a trust note in `chrome`.
- Its strings are English in the code today (not yet localized), so the stand-in keeps them as they are. The QR here is a pattern, not a real code.
- Props: `issued` (false shows only the button), `code`, `fingerprint`, `expires`.

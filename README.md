# debited. for iPhone

SwiftUI version of the Android app. Needs iOS 15 or newer; logging from Shortcuts needs iOS 16.

Every push builds and tests the app on GitHub (Actions tab). The finished run's `debited` download
holds `debited.ipa` (unsigned, so it must be signed with an Apple ID to install) and screenshots.

On a Mac: `brew install xcodegen && xcodegen generate`, then open `Debited.xcodeproj`.

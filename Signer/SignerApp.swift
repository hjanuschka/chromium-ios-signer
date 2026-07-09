import SwiftUI

@main
struct SignerApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 16) {
                Image(systemName: "signature")
                    .font(.system(size: 48))
                Text("Chromium Nightly Signer")
                    .font(.title2)
                    .bold()
                Text("""
                This placeholder app exists only so Xcode creates your \
                Apple Development certificate and provisioning profile.

                While building it, a run-script phase re-signed the \
                prebuilt Chromium.app on your Mac.

                Back in the Terminal, run Scripts/install.sh to install \
                Chromium on this device. You can delete this app.
                """)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            }
        }
    }
}

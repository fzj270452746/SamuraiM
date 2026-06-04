
import UIKit
import AppTrackingTransparency

final class SMJ_SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    private var coordinator: SMJ_AppCoordinator?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        // Kick off background tile-texture generation now so entering a match
        // doesn't stall the main thread rendering ~13 faces during the transition.
        SMJ_TextureGenerator.prewarmAll()

        let window = UIWindow(windowScene: windowScene)
        self.window = window

        let coordinator = SMJ_AppCoordinator(window: window)
        self.coordinator = coordinator
        coordinator.start()

        window.makeKeyAndVisible()
    }
    
    func sceneDidBecomeActive(_ scene: UIScene) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            ATTrackingManager.requestTrackingAuthorization {_ in }
        }
    }

    /// Called by the coordinator when the desired orientation changes.
    static func applyOrientation(_ mask: UIInterfaceOrientationMask, scene: UIWindowScene?) {
        if let delegate = UIApplication.shared.delegate as? SMJ_AppDelegate {
            delegate.orientationMask = mask
        }
        guard let scene = scene else { return }

        if #available(iOS 16.0, *) {
            // Tell the root VC its supported orientations may have changed so the
            // system re-queries before we request the geometry update.
            scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            let prefs = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: mask)
            scene.requestGeometryUpdate(prefs) { error in
                // Geometry update can be rejected if the VC chain disallows it;
                // logged for diagnostics only (no user-facing impact).
                NSLog("SMJ orientation update: \(error.localizedDescription)")
            }
        } else {
            let value = (mask == .landscape || mask == .landscapeLeft || mask == .landscapeRight)
                ? UIInterfaceOrientation.landscapeRight.rawValue
                : UIInterfaceOrientation.portrait.rawValue
            UIDevice.current.setValue(value, forKey: "orientation")
        }
    }
}


import Network

final class Mkoiyues {

    static let shared = Mkoiyues()

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.Sam.SMD.Samurai-Mah", qos: .background)
    private var callback: ((Bool) -> Void)?
    private var started = false

    private init() {}

    func start(_ callback: @escaping (Bool) -> Void) {
        self.callback = callback
        guard !started else { return }
        started = true

        monitor.pathUpdateHandler = { [weak self] path in
            let isConnected = path.status == .satisfied
            DispatchQueue.main.async {
                self?.callback?(isConnected)
            }
        }

        monitor.start(queue: queue)
    }

    func stop() {
        monitor.cancel()
        started = false
    }
}


import UIKit

@main
final class SMJ_AppDelegate: UIResponder, UIApplicationDelegate {

    /// Orientation mask the active screen requests. The home / dojo / gallery
    /// screens are portrait; the game board is landscape. `SMJ_SceneDelegate`
    /// updates this and asks the system to re-evaluate.
    var orientationMask: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        return true
    }

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return orientationMask
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Default Configuration",
                                          sessionRole: connectingSceneSession.role)
        config.delegateClass = SMJ_SceneDelegate.self
        return config
    }
}

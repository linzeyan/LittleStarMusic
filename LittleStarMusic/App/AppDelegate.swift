import SwiftUI
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var model: AppModel?

    func scene(
        _ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let scene = scene as? UIWindowScene else { return }
        let model = AppModel()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = RootHostingController(rootView: RootView(app: model, library: model.library))
        window.makeKeyAndVisible()
        self.model = model
        self.window = window
        #if PROBE
            Probe.run(model)
        #endif
    }

    func sceneDidBecomeActive(_ scene: UIScene) { model?.sound.start() }

    func sceneWillResignActive(_ scene: UIScene) { model?.pause() }
}

final class RootHostingController: UIHostingController<RootView> {
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    override var prefersStatusBarHidden: Bool { true }
}

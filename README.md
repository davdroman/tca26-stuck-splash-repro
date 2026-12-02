# TCA26 Stuck Splash Repro

This iOS app reproduces TCA26 dropping the action a view sends from `onChange(of: scenePhase)` at launch, which leaves the app's splash on screen for good.

`RootView` sends the scene phase to `Root` the usual way:

```swift
.onChange(of: scenePhase, initial: true) { _, phase in
  store.send(.scenePhaseChanged(phase))
}
```

`Root` starts its launch animation once the scene is active, and removes the splash once the animation has played and the restored session has mounted `Home`. Meanwhile, a background sync animates its progress into `Root`'s state from launch.

## Reproduce

1. Open `TCA26StuckSplashRepro.xcodeproj` in Xcode 27 or later and run the `TCA26StuckSplashRepro` scheme on an iOS simulator.
2. Relaunch the app without the debugger:

   ```sh
   xcrun simctl terminate booted mn.dro.TCA26StuckSplashRepro; xcrun simctl launch booted mn.dro.TCA26StuckSplashRepro
   ```

The splash stays on its still logo after the sync has finished: the store never received `.scenePhaseChanged(.active)`, so the launch animation never started. For that `store.send`, the store reports the runtime issue "Can't send another action before handling this one". On an iPhone 17 simulator running iOS 27.2, the splash stayed up in 16 of 20 launches.

## Why

When a store's state changes, SwiftUI's observation of it asks SwiftUI for an update. If an earlier update is still pending and can't be merged with this one, SwiftUI first applies the pending update synchronously. That update evaluates the views, finds changed values, and calls their `onChange` there and then, inside the store's own state change. The `store.send` in that `onChange` is reentrant, so the store drops it.

At launch, the pending update is the new scene phase, which iOS hands to SwiftUI shortly before it redraws. A store change made in between, here the sync's progress inside `withAnimation`, applies it early.

The project tracks the `main` branch of `pointfreeco/TCA26`.

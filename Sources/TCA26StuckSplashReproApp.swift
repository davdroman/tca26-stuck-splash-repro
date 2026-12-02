import ComposableArchitecture
import SwiftUI

@main
struct TCA26StuckSplashReproApp: App {
  @State private var store = Store(initialState: Root.State()) {
    Root()
  }

  var body: some Scene {
    WindowGroup {
      RootView(store: store)
    }
  }
}

/// Covers the app with a splash until its launch animation has played and Home is ready, and syncs in the background
/// from launch. The launch animation starts once the scene has become active.
@Feature
struct Root {
  struct State {
    var splash: Splash? = .holding
    var home: Home.State?
    var syncedCount = 0
  }

  enum Splash {
    /// Shows the launch screen's logo, still.
    case holding
    case animating
    case finished
  }

  enum Action {
    case scenePhaseChanged(ScenePhase)
    case launchAnimationFinished
  }

  var body: some Feature {
    Update { state, action in
      switch action {
      case let .scenePhaseChanged(phase):
        guard phase == .active, state.splash == .holding else { return }
        // Waits out the system's fade from the launch screen.
        store.addTask {
          try await Task.sleep(for: .milliseconds(350))
          try store.modify { $0.splash = .animating }
        }

      case .launchAnimationFinished:
        state.splash = .finished
        dismissSplashIfDone(&state)
      }
    }
    .onMount { _ in
      store.addTask {
        for await _ in restoredSessions() {
          try store.modify { state in
            state.home = Home.State()
            dismissSplashIfDone(&state)
          }
        }
      }
      store.addTask {
        for await count in syncedItemCounts() {
          try withAnimation {
            _ = try store.modify { $0.syncedCount = count }
          }
        }
      }
    }
    .ifLet(\.home) {
      Home()
    }
  }

  private func dismissSplashIfDone(_ state: inout State) {
    guard state.splash == .finished, state.home != nil else { return }
    state.splash = nil
  }
}

/// Stands in for an authentication SDK that restores the saved session, which takes it a moment.
private func restoredSessions() -> AsyncStream<Void> {
  AsyncStream { continuation in
    Task {
      try? await Task.sleep(for: .milliseconds(150))
      continuation.yield()
    }
  }
}

/// Stands in for a sync that reports how many items it has brought so far, item by item.
private func syncedItemCounts() -> AsyncStream<Int> {
  AsyncStream { continuation in
    Task {
      for count in 1...300 {
        try? await Task.sleep(for: .milliseconds(10))
        continuation.yield(count)
      }
      continuation.finish()
    }
  }
}

@Feature
struct Home {
  struct State {
    var items = (1...300).map { "Item \($0)" }
  }

  enum Action {}
}

struct RootView: View {
  let store: StoreOf<Root>
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    ZStack {
      if let homeStore = store.scope(\.home) {
        HomeView(store: homeStore)
      }

      if let splash = store.splash {
        SplashView(splash: splash) {
          store.send(.launchAnimationFinished)
        }
        .transition(.opacity)
      }
    }
    .overlay(alignment: .bottom) {
      Text("Synced \(store.syncedCount) items")
        .contentTransition(.numericText())
        .font(.footnote.monospacedDigit())
        .padding(8)
        .background(.thinMaterial, in: .capsule)
    }
    .animation(.default, value: store.splash == nil)
    .onChange(of: scenePhase, initial: true) { _, phase in
      store.send(.scenePhaseChanged(phase))
    }
  }
}

struct HomeView: View {
  let store: StoreOf<Home>

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        ForEach(store.items, id: \.self) { item in
          Label(item, systemImage: "star")
        }
      }
      .padding()
    }
  }
}

struct SplashView: View {
  let splash: Root.Splash
  let onFinish: () -> Void
  @State private var scale = 1.0

  var body: some View {
    Image(systemName: "sparkles")
      .font(.system(size: 80))
      .scaleEffect(scale)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(.background)
      .onChange(of: splash == .animating) { _, isAnimating in
        guard isAnimating else { return }
        withAnimation(.easeIn(duration: 0.5)) {
          scale = 0.01
        } completion: {
          onFinish()
        }
      }
  }
}

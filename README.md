# QtSwiftUI

QtSwiftUI implements a subset of SwiftUI on Linux and Windows using Qt 6 Widgets. You can share views with a macOS app with the same `import SwiftUI` statement.

The [Swift implementation](Sources/SwiftUI) evaluates view bodies, tracks state, and computes layout. The [Qt bridge](Sources/QtBridge) provides native windows and controls, handles input, and draws text and shapes.

## Run the examples

### Linux

Install [Swift 6.2 or later](https://www.swift.org/install/linux/). On Ubuntu 24.04, run

```sh
sudo apt update
sudo apt install git pkg-config qt6-base-dev libx11-dev qt6-wayland
git clone https://github.com/crowell/QtSwiftUI.git
cd QtSwiftUI
swift run Controls
```

### Windows x64

Install [Swift 6.2.4 for Windows](https://www.swift.org/install/windows/), Visual Studio 2022’s Desktop development with C++ workload and the Qt 6.8.3 MSVC 2022 x64 kit. In PowerShell, substitute your Qt installation path.

```powershell
git clone https://github.com/crowell/QtSwiftUI.git
cd QtSwiftUI
. .\Scripts\WindowsQt.ps1 'C:\Qt\6.8.3\msvc2022_64'
swift run Controls
```

### What to try

In [Controls](Examples/Controls/Controls.swift), the slider and percentage label share one `@State` value. Turn off notifications to hide both.

![The Controls example with notifications enabled and alert volume at 65%](Screenshots/controls.png)

The [Conversation example](Examples/Conversation/Conversation.swift) adds keyboard focus, scrolling, and custom button styles. Start it with `swift run Conversation`.

## Swift Package Manager

Add QtSwiftUI to your package dependencies in `Package.swift`.

```swift
.package(url: "https://github.com/crowell/QtSwiftUI.git", branch: "main")
```

In your app target’s dependencies, select the `SwiftUI` product for Linux and Windows. On macOS, the same target uses Apple’s SwiftUI.

```swift
.product(name: "SwiftUI", package: "QtSwiftUI", condition: .when(platforms: [.linux, .windows]))
```

On Windows, run `swift package resolve` in your app, then dot-source `. .\.build\checkouts\QtSwiftUI\Scripts\WindowsQt.ps1 'C:\Qt\6.8.3\msvc2022_64'` in the same shell before building.

For an executable target named `Counter`, save this as `Sources/Counter/Counter.swift`.

```swift
import SwiftUI

@main
struct CounterApp: App {
    @State private var count = 0

    var body: some Scene {
        Window("Counter", id: "counter") {
            VStack(spacing: 12) {
                Text("\(count)").font(.largeTitle)
                Button("Add one") { count += 1 }
            }
            .padding()
        }
        .defaultSize(width: 240, height: 140)
    }
}
```

Run it with `swift run Counter`.

If your code imports `Combine`, add the `Combine` product with the same platform condition. It re-exports [OpenCombine](https://github.com/OpenCombine/OpenCombine).

## Compatibility

QtSwiftUI supports observation, bindings, stacks, grids, custom layouts, gestures, animation, `Canvas`, and multiple windows. Some APIs, including `List` and `NavigationStack`, are missing. For a scrolling list of rows, use `ScrollView` with `LazyVStack` and `ForEach`.

Font metrics, layout, and control appearance can differ across platforms.

The [test suite](Tests/SwiftUITests) runs without a display when you set `QT_QPA_PLATFORM` to `offscreen` before running `swift test`.

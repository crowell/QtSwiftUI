# QtSwiftUI

QtSwiftUI implements a subset of SwiftUI on Linux and Windows using Qt 6 Widgets. Views shared with a macOS app use the same `import SwiftUI` statement.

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

Use Git, Visual Studio 2022 with **Desktop development with C++** and the Windows SDK, [Swift 6.2.4 for Windows](https://www.swift.org/install/windows/) and the **Qt 6.8.3 MSVC 2022 64-bit** kit. Only Qt Base is required.

In PowerShell, use the directory containing `lib\Qt6Widgets.lib` for your Qt kit.

```powershell
git clone https://github.com/crowell/QtSwiftUI.git
cd QtSwiftUI
. .\Scripts\WindowsQt.ps1 'C:\Qt\6.8.3\msvc2022_64'
swift run Controls
```

The leading dot runs [WindowsQt.ps1](Scripts/WindowsQt.ps1) in the current shell. It loads the x64 developer environment, adds the Qt headers and libraries to the build paths and makes the Qt DLLs and plugins available at runtime. Repeat this step in each new shell. If you already set `QT_ROOT_DIR`, omit the path.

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

Font metrics, layout and control appearance can differ across platforms. On Windows, `.monospaced` tries Consolas, Cascadia Mono and Courier New first. Minimal environments can use DejaVu Sans Mono or Liberation Mono.

## Test without a display

On Linux, run `QT_QPA_PLATFORM=offscreen swift test`. On Windows, run the following from the repository in the PowerShell session you configured above. Restoring the platform setting lets the next example open a visible window.

```powershell
$platform = $env:QT_QPA_PLATFORM
try {
    $env:QT_QPA_PLATFORM = 'offscreen'
    swift test -j 4
} finally {
    $env:QT_QPA_PLATFORM = $platform
}
```

The offscreen plugin reads font files from `QT_QPA_FONTDIR`. The setup script defaults to the Windows Fonts directory. The [Windows workflow](.github/workflows/windows.yml) also renders both examples with the native Windows plugin.

## Continuous integration

On Linux, [the workflow](.github/workflows/linux.yml) runs the tests on x86-64 and ARM64 and saves screenshots of both examples. Run `sh Scripts/verify-linux.sh` locally with Docker. It writes the images to `Screenshots/`.

On macOS, [the compatibility check](.github/workflows/macos.yml) runs `sh Scripts/check-apple.sh` to type-check the same examples and event loop probe against Apple's SwiftUI. The Qt implementation runs on Linux and Windows.

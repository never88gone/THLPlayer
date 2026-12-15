# THLPlayer

**THLPlayer** 是面向全平台的高性能闭源多媒体播放引擎分发仓库（底层基于深度定制的 FFmpeg 与硬件加速管线）。  
本仓库仅提供各平台预编译闭源 SDK 产物、接口声明与 Flutter 跨端胶水插件，供外部应用直接集成。

- **最新版本**：`0.0.1`
- **Release 下载**：[Releases](https://github.com/never88gone/THLPlayer/releases)

---

## 📦 平台与产物矩阵

| 平台 | 集成方式 | 最低系统要求 | 架构支持 | 产物说明 |
| :--- | :--- | :--- | :--- | :--- |
| **iOS** | SwiftPM / CocoaPods / XCFramework | iOS 15.0+ | `arm64`（真机）、`arm64` / `x86_64`（模拟器） | `THLPlayer.xcframework` |
| **tvOS** | SwiftPM / CocoaPods / XCFramework | tvOS 15.0+ | `arm64`（真机）、`arm64` / `x86_64`（模拟器） | `THLPlayer.xcframework` |
| **macOS** | SwiftPM / CocoaPods / XCFramework | macOS 12.0+ | Universal (`arm64` + `x86_64`) | `THLPlayer.xcframework` |
| **Android** | Gradle Maven / AAR | Android 5.0+ (API 21+) | `arm64-v8a` | `thlplayer-core`、`thlplayer-java`、`thlplayer-widget` |
| **Flutter** | Git Plugin (`path: flutter`) | Flutter 3.3+ / Dart 3.12+ | Android (`arm64-v8a`)、iOS、macOS、Windows | `thlplayer_flutter` |

---

## 🍎 Apple 原生集成（iOS / tvOS / macOS）

### 方式一：Swift Package Manager（推荐）

在 Xcode 中选择 **File -> Add Package Dependencies...**，输入仓库地址：

```text
https://github.com/never88gone/THLPlayer.git
```

或者在您的 `Package.swift` 中添加依赖：

```swift
dependencies: [
    .package(url: "https://github.com/never88gone/THLPlayer.git", from: "0.0.1")
],
targets: [
    .target(
        name: "YourApp",
        dependencies: [
            .product(name: "THLPlayer", package: "THLPlayer")
        ]
    )
]
```

### 方式二：CocoaPods

在宿主工程 `Podfile` 中开启 `use_frameworks!`，并通过 `:podspec` 或 `:git` 引入：

```ruby
platform :ios, '15.0' # 或 :osx, '12.0' / :tvos, '15.0'
use_frameworks!

target 'YourApp' do
  # 方式 A：通过 Podspec URL 直接拉取 Release 二进制（推荐）
  pod 'THLPlayer', :podspec => 'https://raw.githubusercontent.com/never88gone/THLPlayer/0.0.1/THLPlayer.podspec'

  # 方式 B：通过 Git Tag 引入（首次安装会自动拉取对应 Release 的 XCFramework）
  # pod 'THLPlayer', :git => 'https://github.com/never88gone/THLPlayer.git', :tag => '0.0.1'
end
```

执行安装：

```bash
pod install
```

### 方式三：手动集成 XCFramework

1. 前往 [Releases](https://github.com/never88gone/THLPlayer/releases/tag/0.0.1) 下载 `THLPlayer.xcframework.zip` 并解压。
2. 将 `THLPlayer.xcframework` 拖入 Xcode 工程目标的 **Frameworks, Libraries, and Embedded Content** 中，并设置 **Embed & Sign**。
3. 确认工程链接了必要的系统框架（`Metal`、`VideoToolbox`、`AudioToolbox`、`CoreMedia`、`CoreVideo`、`AVFoundation` 等）及系统库（`z`、`bz2`、`iconv`、`lzma`、`c++`）。

### Swift / Objective-C 快速示例

```swift
import UIKit
import THLPlayer

class VideoViewController: UIViewController {
    private var player: THLPlayer?

    override func viewDidLoad() {
        super.viewDidLoad()

        let options = THLOptions.byDefault()
        options.setPlayerOptionIntValue(1, forKey: "videotoolbox_hwaccel")

        guard let player = THLPlayer(content: "https://example.com/sample.mp4", options: options) else {
            return
        }
        self.player = player

        player.view.frame = view.bounds
        player.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(player.view)

        player.shouldAutoplay = true
        player.prepareToPlay()
    }

    deinit {
        player?.shutdown()
    }
}
```

---

## 🤖 Android 原生集成

### 方式一：通过本仓库内置的远程 Maven 仓库接入（推荐）

在宿主 Android 项目的 `settings.gradle`（或 `settings.gradle.kts`）中添加 Maven 仓库地址：

```kotlin
// settings.gradle.kts
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        maven {
            url = uri("https://raw.githubusercontent.com/never88gone/THLPlayer/main/maven")
        }
    }
}
```

然后在模块 `build.gradle.kts` 中引入依赖（`thlplayer-java` 会自动传递依赖包含 `.so` 原生库的 `thlplayer-core`）：

```kotlin
dependencies {
    // 核心播放器 API + 原生内核
    implementation("com.never88gone.thlplayer:thlplayer-java:0.0.1")

    // 可选：如需内置 THLVideoView 视图控件
    implementation("com.never88gone.thlplayer:thlplayer-widget:0.0.1")
}
```

> 若宿主工程需要过滤 ABI，请配置：
> ```kotlin
> android {
>     defaultConfig {
>         ndk { abiFilters += listOf("arm64-v8a") }
>     }
> }
> ```

### 方式二：手动下载 AAR 集成

1. 前往 [Releases](https://github.com/never88gone/THLPlayer/releases/tag/0.0.1) 下载：
   - `thlplayer-core-0.0.1.aar`
   - `thlplayer-java-0.0.1.aar`
   - `thlplayer-widget-0.0.1.aar`（可选）
2. 将 `.aar` 文件放入宿主项目的 `app/libs/` 目录，并在 `app/build.gradle.kts` 中引入：

```kotlin
dependencies {
    implementation(fileTree(mapOf("dir" to "libs", "include" to listOf("*.aar"))))
    implementation("androidx.annotation:annotation:1.7.0")
    // 若使用了 thlplayer-widget，还需引入 AppCompat：
    implementation("androidx.appcompat:appcompat:1.6.1")
}
```

### Kotlin 快速示例

```kotlin
import android.net.Uri
import com.never88gone.thlplayer.THLOptions
import com.never88gone.thlplayer.widget.AndroidMediaController
import com.never88gone.thlplayer.widget.THLVideoView

val videoView = findViewById<THLVideoView>(R.id.video_view)

val options = THLOptions.createDefault()
    .setMediaCodecEnabled(true)
    .setAccurateSeekEnabled(true)
    .setDeinterlaceMode(THLOptions.DEINTERLACE_AUTO)

videoView.setOptions(options)
videoView.setMediaController(AndroidMediaController(this, false))
videoView.setVideoURI(Uri.parse("https://example.com/sample.mp4"))
videoView.start()
```

---

## 🐦 Flutter 插件集成（`thlplayer_flutter`）

### 1. 在 `pubspec.yaml` 中引用

```yaml
dependencies:
  thlplayer_flutter:
    git:
      url: https://github.com/never88gone/THLPlayer.git
      path: flutter
      ref: 0.0.1 # 或使用 main 获取最新稳定发布
```

### 2. 各端宿主工程配置

#### iOS / macOS 宿主配置
由于底层依赖闭源 `THLPlayer`，请在宿主 Flutter 工程的 `ios/Podfile`（iOS 15.0+）和 `macos/Podfile`（macOS 12.0+）中开启 `use_frameworks!` 并指定 `THLPlayer` 源：

```ruby
# ios/Podfile（macos/Podfile 同理，platform 改为 :osx, '12.0'）
platform :ios, '15.0'
use_frameworks!

target 'Runner' do
  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
  pod 'THLPlayer', :podspec => 'https://raw.githubusercontent.com/never88gone/THLPlayer/0.0.1/THLPlayer.podspec'
end
```

#### Android 宿主配置
`thlplayer_flutter` 插件内部已预置远程 GitHub Maven 源；若您的宿主工程 `android/settings.gradle.kts` 设置了 `RepositoriesMode.FAIL_ON_PROJECT_REPOS`，请补充一行 Maven 仓库：

```kotlin
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://raw.githubusercontent.com/never88gone/THLPlayer/main/maven") }
    }
}
```

同时确保宿主 `minSdk` 不低于 `24`（Flutter 插件默认要求）。

#### Windows 宿主配置
Windows 端由插件内置的 Media Foundation + Direct3D 11 管线实现，随 Flutter Windows 工程自动编译，无需额外下载二进制包（需安装 Visual Studio Desktop development with C++）。

### 3. Dart 快速示例

```dart
import 'package:flutter/material.dart';
import 'package:thlplayer_flutter/thlplayer.dart';

class SimplePlayerPage extends StatefulWidget {
  const SimplePlayerPage({super.key});

  @override
  State<SimplePlayerPage> createState() => _SimplePlayerPageState();
}

class _SimplePlayerPageState extends State<SimplePlayerPage> {
  late final THLPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = THLPlayerController.network(
      'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
      autoPlay: true,
      options: const THLPlayerOptions(
        hardwareDecode: true,
        accurateSeek: true,
        deinterlaceMode: THLDeinterlaceMode.auto,
      ),
    )..initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: THLVideoView(
            controller: _controller,
            title: 'Big Buck Bunny',
          ),
        ),
      ),
    );
  }
}
```

---

## 📄 许可证与合规说明

- 本项目内部包含基于 LGPLv3 及其他开源多媒体组件构建的二进制库，请遵守 [COPYING.LGPLv3](COPYING.LGPLv3) 与 [LICENSE](LICENSE) 中的相关声明与合规条款。

Pod::Spec.new do |s|
  s.name             = 'THLPlayer'
  s.version          = '0.0.1'
  s.summary          = 'THLPlayer-Pro: A powerful closed-source media player framework based on FFmpeg and Metal'
  s.description      = <<-DESC
    THLPlayer is a high-performance media player framework for iOS, macOS, and tvOS.
    Distributed as prebuilt closed-source XCFramework binaries.
  DESC
  s.homepage         = 'https://github.com/never88gone/THLPlayer'
  s.license          = { :type => 'LGPL-3.0', :text => 'LGPL-3.0. See COPYING.LGPLv3 and LICENSE in https://github.com/never88gone/THLPlayer.' }
  s.author           = { 'never88gone' => 'never88gone@gmail.com' }
  s.source           = {
    :http => 'https://github.com/never88gone/THLPlayer/releases/download/0.0.1/THLPlayer.xcframework.zip',
    :sha256 => 'e15684b5657470dcbe833093f5ac3e0f052a2b8af62da2f073d52f94693a540b',
    :flatten => false
  }

  # 兼容用户通过 :git => '.../THLPlayer.git' 引入时的自动下载解压
  s.prepare_command  = <<-CMD
    set -eu
    if [ ! -d "THLPlayer.xcframework" ]; then
      curl -fsSL "https://github.com/never88gone/THLPlayer/releases/download/0.0.1/THLPlayer.xcframework.zip" -o THLPlayer.xcframework.zip
      ditto -x -k THLPlayer.xcframework.zip .
      rm -f THLPlayer.xcframework.zip
    fi
  CMD

  s.ios.deployment_target  = '15.0'
  s.osx.deployment_target  = '12.0'
  s.tvos.deployment_target = '15.0'

  s.vendored_frameworks = 'THLPlayer.xcframework'

  s.ios.frameworks  = 'UIKit', 'AVKit', 'AVFoundation', 'CoreAudio', 'AudioToolbox', 'CFNetwork', 'Metal', 'MetalPerformanceShaders', 'CoreFoundation', 'CoreVideo', 'CoreImage', 'VideoToolbox', 'CoreMedia', 'Security', 'MediaAccessibility'
  s.osx.frameworks  = 'AppKit', 'AVFoundation', 'CoreAudio', 'AudioUnit', 'AudioToolbox', 'CFNetwork', 'Metal', 'MetalPerformanceShaders', 'CoreFoundation', 'CoreVideo', 'CoreImage', 'VideoToolbox', 'CoreMedia', 'Security', 'DiskArbitration', 'MediaAccessibility'
  s.tvos.frameworks = 'UIKit', 'AVKit', 'AVFoundation', 'CoreAudio', 'AudioToolbox', 'CFNetwork', 'Metal', 'MetalPerformanceShaders', 'CoreFoundation', 'CoreVideo', 'CoreImage', 'VideoToolbox', 'CoreMedia', 'Security', 'MediaAccessibility'

  s.libraries     = 'z', 'bz2', 'iconv', 'lzma', 'c++'
  s.swift_version = '5.0'
end

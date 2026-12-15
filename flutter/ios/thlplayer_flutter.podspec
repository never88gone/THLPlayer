Pod::Spec.new do |s|
  s.name             = 'thlplayer_flutter'
  s.version          = '0.0.1'
  s.summary          = 'Flutter plugin for THLPlayer media playback engine.'
  s.description      = <<-DESC
Flutter plugin wrapping THLPlayer (FFmpeg + Metal + VideoToolbox) with Texture rendering.
                       DESC
  s.homepage         = 'https://github.com/never88gone/THLPlayer'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'never88gone' => 'never88gone@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'thlplayer/Sources/thlplayer/**/*.swift'
  s.resource_bundles = {'thlplayer_flutter_privacy' => ['thlplayer/Sources/thlplayer/PrivacyInfo.xcprivacy']}
  s.dependency 'Flutter'
  s.dependency 'THLPlayer'
  s.platform = :ios, '15.0'

  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386'
  }
  s.swift_version = '5.0'
end

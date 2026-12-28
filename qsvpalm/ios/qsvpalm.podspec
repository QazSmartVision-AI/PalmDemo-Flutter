Pod::Spec.new do |s|
  s.name             = 'qsvpalm'
  s.version          = '1.0.0'
  s.summary          = 'On-device palm recognition for Flutter.'
  s.description      = 'On-device palm recognition for Flutter, on Android and iOS. Built on the Palm SDK.'
  s.homepage         = 'https://qazsmartvision.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'QazSmartVision.AI' => 'info@qazsmartvision.com' }
  s.source           = { :path => '.' }
  s.source_files = 'qsvpalm/Sources/qsvpalm/**/*.swift'
  s.vendored_frameworks = 'qsvpalm/Frameworks/QSVPalm.xcframework'
  s.dependency 'Flutter'
  s.platform = :ios, '16.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end

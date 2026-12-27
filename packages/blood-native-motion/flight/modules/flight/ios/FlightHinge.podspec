Pod::Spec.new do |s|
  s.name = 'FlightHinge'
  s.version = '0.1.0'
  s.summary = 'Read hinge input for Blood Native Motion'
  s.license = 'MIT'
  s.author = 'Blood Native'
  s.homepage = 'https://github.com/erkamyaman/blood-native'
  s.source = { git: s.homepage + '.git' }
  s.platform = :ios, '16.4'
  s.swift_version = '5.9'
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.source_files = '*.swift'
end

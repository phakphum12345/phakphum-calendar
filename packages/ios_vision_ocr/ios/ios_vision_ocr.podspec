Pod::Spec.new do |s|
  s.name             = 'ios_vision_ocr'
  s.version          = '0.1.0'
  s.summary          = 'Local iOS Vision OCR for cropped roster images.'
  s.description      = 'A minimal Flutter bridge to Apple Vision text recognition.'
  s.homepage         = 'https://github.com/phakphum12345/phakphum-calendar'
  s.license          = { :type => 'MIT' }
  s.author           = { 'phakphum12345' => 'maintainer' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform          = :ios, '13.0'
  s.swift_version     = '5.0'
  s.static_framework  = true
end

use_frameworks!

# libVLC 4: MKV/AVI/WebM/HEVC playback, tracks, chapters and Picture in Picture.
target 'TorrentStream' do
  platform :ios, '26.0'
  pod 'VLCKit', '4.0.0a26'
end

target 'TorrentStreamMac' do
  platform :osx, '26.0'
  pod 'VLCKit', '4.0.0a26'
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '26.0'
      config.build_settings['MACOSX_DEPLOYMENT_TARGET'] = '26.0'
    end
  end
end

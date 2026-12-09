#!/usr/bin/env ruby
# Generates MoonPhase.xcodeproj for the native 观月 app.
require 'xcodeproj'
require 'fileutils'

root = File.expand_path(__dir__)
project_path = File.join(root, 'MoonPhase.xcodeproj')
FileUtils.rm_rf(project_path) if Dir.exist?(project_path)

project = Xcodeproj::Project.new(project_path)

app_group = project.main_group.new_group('MoonPhase', 'MoonPhase')

astronomy = app_group.new_group('Astronomy', 'Astronomy')
renderer = app_group.new_group('Renderer', 'Renderer')
ui = app_group.new_group('UI', 'UI')
resources = app_group.new_group('Resources', 'Resources')

swift_files = [
  [app_group, 'MoonPhaseApp.swift'],
  [astronomy, 'Astronomy.swift'],
  [astronomy, 'Poems.swift'],
  [renderer, 'MoonRenderer.swift'],
  [renderer, 'MoonSphere.swift'],
  [renderer, 'StarField.swift'],
  [ui, 'AppShared.swift'],
  [ui, 'LiquidGlass.swift'],
  [ui, 'MoonStore.swift'],
  [ui, 'MoonSceneView.swift'],
  [ui, 'RootView.swift'],
  [ui, 'ObserveView.swift'],
  [ui, 'DatesView.swift'],
  [ui, 'ShareView.swift'],
  [ui, 'PosterComposer.swift'],
  [ui, 'Theme.swift'],
]

target = project.new_target(:application, 'MoonPhase', :ios, '18.0', nil, :swift)

# Swift auto-links Foundation and the UI frameworks; drop the SDK-pinned
# Foundation reference that the generator adds so the project opens on any SDK.
target.frameworks_build_phase.files.each(&:remove_from_project)

refs = []
swift_files.each do |group, name|
  refs << group.new_file(name)
end
metal = renderer.new_file('Shaders.metal')
refs << metal
target.add_file_references(refs)

assets = app_group.new_file('Assets.xcassets')
target.add_resources([assets])

%w[poems.json starmap_2020_4k.jpg bright_stars.json lroc_color.jpg ldem_bump.png ATTRIBUTION.txt].each do |name|
  target.add_resources([resources.new_file(name)])
end

project.build_configurations.each do |config|
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '18.0'
  config.build_settings['SDKROOT'] = 'iphoneos'
  config.build_settings['SWIFT_VERSION'] = '5.0'
  config.build_settings['CLANG_ENABLE_MODULES'] = 'YES'
  config.build_settings['ENABLE_USER_SCRIPT_SANDBOXING'] = 'YES'
end

target.build_configurations.each do |config|
  settings = config.build_settings
  settings['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.oooq18.MoonPhase'
  settings['PRODUCT_NAME'] = 'MoonPhase'
  settings['MARKETING_VERSION'] = '1.1.0'
  settings['CURRENT_PROJECT_VERSION'] = '2'
  settings['TARGETED_DEVICE_FAMILY'] = '1,2'
  settings['SUPPORTED_PLATFORMS'] = 'iphoneos iphonesimulator'
  settings['SWIFT_VERSION'] = '5.0'
  settings['SWIFT_EMIT_LOC_STRINGS'] = 'YES'
  settings['ENABLE_PREVIEWS'] = 'YES'
  settings['GENERATE_INFOPLIST_FILE'] = 'YES'
  settings['INFOPLIST_KEY_CFBundleDisplayName'] = '观月'
  settings['INFOPLIST_KEY_LSApplicationCategoryType'] = 'public.app-category.lifestyle'
  settings['INFOPLIST_KEY_UIApplicationSceneManifest_Generation'] = 'YES'
  settings['INFOPLIST_KEY_UILaunchScreen_Generation'] = 'YES'
  settings['INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents'] = 'YES'
  settings['INFOPLIST_KEY_UIUserInterfaceStyle'] = 'Dark'
  settings['INFOPLIST_KEY_UIStatusBarStyle'] = 'UIStatusBarStyleLightContent'
  settings['INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone'] = 'UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight'
  settings['INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad'] = 'UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight'
  settings['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
  settings['ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS'] = 'YES'
  settings['CODE_SIGN_STYLE'] = 'Automatic'
  settings['LD_RUNPATH_SEARCH_PATHS'] = '$(inherited) @executable_path/Frameworks'
  settings['IPHONEOS_DEPLOYMENT_TARGET'] = '18.0'
  settings['SDKROOT'] = 'iphoneos'
end

project.save

scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(target)
scheme.set_launch_target(target)
scheme.save_as(project_path, 'MoonPhase', true)

puts "Generated #{project_path}"

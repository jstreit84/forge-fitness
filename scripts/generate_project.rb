# Rebuilds Forge.xcodeproj from the folders. Only needed after adding files outside Xcode.
# Usage: gem install xcodeproj && ruby scripts/generate_project.rb
require 'xcodeproj'
Dir.chdir(File.expand_path('..', __dir__))
project = Xcodeproj::Project.new('Forge.xcodeproj')

config = project.main_group.new_group('Config', 'Config')
xcconfig = config.new_file('Forge.xcconfig')
config.new_file('Forge.entitlements')
config.new_file('Watch-Info.plist')
project.build_configurations.each do |c|
  c.base_configuration_reference = xcconfig
  c.build_settings.merge!('SWIFT_VERSION' => '5.0', 'CODE_SIGN_STYLE' => 'Automatic',
                          'MARKETING_VERSION' => '$(FORGE_VERSION)', 'CURRENT_PROJECT_VERSION' => '1',
                          'IPHONEOS_DEPLOYMENT_TARGET' => '17.0', 'WATCHOS_DEPLOYMENT_TARGET' => '10.0')
end

app = project.new_target(:application, 'Forge', :ios, '17.0', nil, :swift)
watch = project.new_target(:application, 'ForgeWatch', :watchos, '10.0', nil, :swift)
tests = project.new_target(:unit_test_bundle, 'ForgeTests', :ios, '17.0', nil, :swift)

add = lambda do |dir, group, targets|
  Dir.children(dir).sort.reject { |n| n.start_with?('.') }.each do |name|
    path = File.join(dir, name)
    if name.end_with?('.xcassets')
      ref = group.new_file(name)
      targets.each { |t| t.resources_build_phase.add_file_reference(ref) }
    elsif File.directory?(path)
      add.call(path, group.new_group(name, name), targets)
    elsif name.end_with?('.swift')
      ref = group.new_file(name)
      targets.each { |t| t.source_build_phase.add_file_reference(ref) }
    end
  end
end
{ 'Shared' => [app, watch], 'App' => [app], 'Watch' => [watch], 'Tests' => [tests] }.each do |dir, targets|
  add.call(dir, project.main_group.new_group(dir, dir), targets)
end

health_read = 'Forge reads activity, heart rate, sleep, weight and workouts to show your day and track your training.'
health_write = 'Forge saves your workouts, meals and body weight to Apple Health.'
common = {
  'GENERATE_INFOPLIST_FILE' => 'YES', 'CODE_SIGN_ENTITLEMENTS' => 'Config/Forge.entitlements',
  'ASSETCATALOG_COMPILER_APPICON_NAME' => 'AppIcon', 'INFOPLIST_KEY_CFBundleDisplayName' => 'Forge',
  'INFOPLIST_KEY_NSHealthShareUsageDescription' => health_read,
  'INFOPLIST_KEY_NSHealthUpdateUsageDescription' => health_write,
  'ENABLE_PREVIEWS' => 'YES'
}
settings = {
  app => common.merge(
    'PRODUCT_BUNDLE_IDENTIFIER' => '$(FORGE_BUNDLE_ID)', 'TARGETED_DEVICE_FAMILY' => '1',
    'ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME' => 'AccentColor',
    'INFOPLIST_KEY_NSCameraUsageDescription' => 'Forge uses the camera to photograph meals and estimate their macros.',
    'INFOPLIST_KEY_UILaunchScreen_Generation' => 'YES',
    'INFOPLIST_KEY_UIApplicationSceneManifest_Generation' => 'YES',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations' => 'UIInterfaceOrientationPortrait',
    'INFOPLIST_KEY_LSApplicationCategoryType' => 'public.app-category.healthcare-fitness',
    'LD_RUNPATH_SEARCH_PATHS' => ['$(inherited)', '@executable_path/Frameworks']
  ),
  watch => common.merge(
    'PRODUCT_BUNDLE_IDENTIFIER' => '$(FORGE_BUNDLE_ID).watchkitapp', 'TARGETED_DEVICE_FAMILY' => '4',
    'INFOPLIST_FILE' => 'Config/Watch-Info.plist',
    'INFOPLIST_KEY_WKCompanionAppBundleIdentifier' => '$(FORGE_BUNDLE_ID)',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations' => 'UIInterfaceOrientationPortrait',
    'SKIP_INSTALL' => 'YES', 'LD_RUNPATH_SEARCH_PATHS' => ['$(inherited)', '@executable_path/Frameworks']
  ),
  tests => {
    'GENERATE_INFOPLIST_FILE' => 'YES', 'PRODUCT_BUNDLE_IDENTIFIER' => '$(FORGE_BUNDLE_ID).tests',
    'TEST_HOST' => '$(BUILT_PRODUCTS_DIR)/Forge.app/Forge', 'BUNDLE_LOADER' => '$(TEST_HOST)'
  }
}
settings.each do |target, values|
  target.build_configurations.each do |c|
    c.build_settings.delete('INFOPLIST_FILE')
    c.build_settings.merge!(values)
    c.build_settings['ENABLE_TESTABILITY'] = 'YES' if c.name == 'Debug'
  end
end

app.add_dependency(watch)
tests.add_dependency(app)
embed = app.new_copy_files_build_phase('Embed Watch Content')
embed.dst_subfolder_spec = '16'
embed.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
embed.add_file_reference(watch.product_reference).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

# Swift links system frameworks by itself, and the default entries point at one specific SDK version.
[app, watch, tests].each { |t| t.frameworks_build_phase.clear }
project.files.select { |f| f.path.include?('SDKs/') }.each(&:remove_from_project)
project.frameworks_group.remove_from_project

project.save
{ 'Forge' => app, 'ForgeWatch' => watch }.each do |name, target|
  scheme = Xcodeproj::XCScheme.new
  scheme.add_build_target(target)
  scheme.add_test_target(tests) if target == app
  scheme.set_launch_target(target)
  scheme.save_as(project.path, name, true)
end

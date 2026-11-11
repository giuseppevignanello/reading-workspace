require 'xcodeproj'
project=Xcodeproj::Project.open(File.join(__dir__, 'ios/Runner.xcodeproj'))
runner=project.targets.find{|t| t.name=='Runner'}
extension=project.targets.find{|t| t.name=='ShareExtension'} || project.new_target(:app_extension,'ShareExtension',:ios,'15.0')
group=project.main_group.find_subpath('ShareExtension',true);group.set_source_tree('<group>');group.path='ShareExtension'
source=group.files.find{|f|f.path=='ShareViewController.swift'} || group.new_file('ShareViewController.swift')
extension.add_file_references([source]) unless extension.source_build_phase.files_references.include?(source)
['Info.plist','ShareExtension.entitlements'].each{|f| group.new_file(f) unless group.files.any?{|ref|ref.path==f}}
runner.build_configurations.each do |config|
 config.build_settings['CODE_SIGN_ENTITLEMENTS']='Runner/Runner.entitlements'
 config.build_settings['IPHONEOS_DEPLOYMENT_TARGET']='15.0'
end
extension.build_configurations.each do |config|
 config.build_settings.merge!({'PRODUCT_NAME'=>'$(TARGET_NAME)','PRODUCT_BUNDLE_IDENTIFIER'=>'com.readingworkspace.mobile.ShareExtension','INFOPLIST_FILE'=>'ShareExtension/Info.plist','CODE_SIGN_ENTITLEMENTS'=>'ShareExtension/ShareExtension.entitlements','SWIFT_VERSION'=>'5.0','SKIP_INSTALL'=>'YES','APPLICATION_EXTENSION_API_ONLY'=>'YES','CODE_SIGN_STYLE'=>'Automatic','IPHONEOS_DEPLOYMENT_TARGET'=>'15.0','MARKETING_VERSION'=>'1.0.0','CURRENT_PROJECT_VERSION'=>'1','CUSTOM_GROUP_ID'=>'group.com.readingworkspace.mobile'})
end
runner.add_dependency(extension) unless runner.dependencies.any?{|d|d.target==extension}
phase=runner.copy_files_build_phases.find{|p|p.name=='Embed App Extensions'} || runner.new_copy_files_build_phase('Embed App Extensions');phase.dst_subfolder_spec='13'
file=phase.files.find{|f|f.file_ref==extension.product_reference} || phase.add_file_reference(extension.product_reference,true)
file.settings={'ATTRIBUTES'=>['RemoveHeadersOnCopy']}
runner.build_phases.delete(phase);index=runner.build_phases.index{|p|p.respond_to?(:name)&&p.name=='Thin Binary'} || runner.build_phases.length;runner.build_phases.insert(index,phase)
# Flutter generates this local package at build time. The explicit extension dependency resolves to the same plugin package used by Runner.
ref=project.root_object.package_references.find{|p|p.isa=='XCLocalSwiftPackageReference'&&p.relative_path=='Flutter/ephemeral/Packages/.packages/receive_sharing_intent-1.9.0'} || project.new(Xcodeproj::Project::Object::XCLocalSwiftPackageReference)
ref.relative_path='Flutter/ephemeral/Packages/.packages/receive_sharing_intent-1.9.0'
project.root_object.package_references << ref unless project.root_object.package_references.include?(ref)
dep=extension.package_product_dependencies.find{|p|p.product_name=='receive-sharing-intent'} || project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
dep.product_name='receive-sharing-intent';dep.package=ref;extension.package_product_dependencies << dep unless extension.package_product_dependencies.include?(dep)
build=project.new(Xcodeproj::Project::Object::PBXBuildFile);build.product_ref=dep;extension.frameworks_build_phase.files << build unless extension.frameworks_build_phase.files.any?{|b|b.product_ref==dep}
project.save
puts 'iOS share target, entitlements, dependency, and embed phase configured.'

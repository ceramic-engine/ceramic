package tools;

import haxe.SysTools;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import tools.Files;
import tools.Helpers.*;
import tools.Project;
import tools.Templates;

using StringTools;

class IosProject {

    public static function createIosProjectIfNeeded(cwd:String, project:Project):Void {

        var iosProjectName = project.app.name;
        var iosProjectPath = Path.join([cwd, 'project', 'ios']);
        var iosProjectFile = Path.join([iosProjectPath, iosProjectName + '.xcodeproj']);
        var iosProjectAssetsPath = Path.join([iosProjectPath, 'project', 'assets', 'assets']);
        var tmpProjectAssetsPath = Path.join([cwd, 'project', 'ios-tmp-assets']);

        // Copy template project (only if not existing already)
        if (!FileSystem.exists(iosProjectFile)) {

            // We are expecting assets to be in destination directory already.
            // Move them to a temporary place, process template files,
            // then put them back where they were.
            if (FileSystem.exists(iosProjectAssetsPath)) {
                if (FileSystem.exists(tmpProjectAssetsPath)) {
                    Files.deleteRecursive(tmpProjectAssetsPath);
                }
                FileSystem.rename(iosProjectAssetsPath, tmpProjectAssetsPath);
            }

            // Plugin path
            var pluginPath = context.plugins.get('ios').path;

            // Create directory if needed
            if (!FileSystem.exists(iosProjectPath)) {
                FileSystem.createDirectory(iosProjectPath);
            }

            // Copy from template project
            var backendName:String = 'clay'; // Default to clay
            if (context.backend != null) {
                // In some cases (when called from bind hook),
                // backend info is not provided, but when it is, use that.
                // TODO: pass-on backend info for every case?
                backendName = context.backend.name;
            }
            else {
                // A bit hacky, but didn't have a better idea for now
                if (FileSystem.exists(Path.join([cwd, 'out/clay']))) {
                    backendName = 'clay';
                }
                else if (FileSystem.exists(Path.join([cwd, 'out/luxe']))) {
                    // Just to keep compatibility with legacy projects
                    backendName = 'luxe';
                }
            }
            var templateName = 'ios-' + backendName;
            print('Copy from Xcode project template');
            Files.copyDirectory(
                Path.join([pluginPath, 'tpl/project', templateName]),
                iosProjectPath
            );

            // Replace in names
            print('Perform replaces in names');
            var replacementsInNames = new Map<String,String>();
            replacementsInNames['mycompany.MyApp'] = Reflect.field(project.app, 'package');
            replacementsInNames['MyApp'] = project.app.name;
            Templates.replaceInNames(iosProjectPath, replacementsInNames);

            // Replace in contents
            print('Perform replaces in contents');
            var replacementsInContents = new Map<String,String>();
            if (project.app.company != null) {
                replacementsInContents['My Company'] = project.app.company;
            }
            else if (project.app.author != null) {
                replacementsInContents['My Company'] = project.app.author;
            }
            replacementsInContents['mycompany.MyApp'] = Reflect.field(project.app, 'package');
            replacementsInContents['MyApp'] = project.app.name;
            replacementsInContents['My App'] = project.app.displayName;
            Templates.replaceInContents(iosProjectPath, replacementsInContents);

            // Put assets back
            if (FileSystem.exists(tmpProjectAssetsPath)) {
                if (FileSystem.exists(iosProjectAssetsPath)) {
                    Files.deleteRecursive(iosProjectAssetsPath);
                }
                FileSystem.rename(tmpProjectAssetsPath, iosProjectAssetsPath);
            }

            // Remove directories that have become empty after replace
            Files.removeEmptyDirectories(iosProjectPath);

            // Make build-haxe.sh executable
            if (FileSystem.exists(Path.join([iosProjectPath, 'build-haxe.sh']))) {
                command('chmod', ['+x', Path.join([iosProjectPath, 'build-haxe.sh'])]);
            }
        }

    }

    public static function appXcframeworkPath(cwd:String, project:Project):String {

        return Path.join([cwd, 'project/ios/Frameworks', project.app.name + '.xcframework']);

    }

    /**
     * Returns the path of the app static library inside the given
     * xcframework for the requested platform, or null if the bundle
     * doesn't contain a slice for that platform.
     */
    public static function appXcframeworkSliceLib(cwd:String, project:Project, simulator:Bool):String {

        var xcframeworkPath = appXcframeworkPath(cwd, project);
        if (!FileSystem.exists(xcframeworkPath))
            return null;

        for (entry in FileSystem.readDirectory(xcframeworkPath)) {
            if (!entry.startsWith('ios-'))
                continue;
            if (entry.endsWith('-simulator') != simulator)
                continue;
            var libPath = Path.join([xcframeworkPath, entry, 'lib' + project.app.name + '.a']);
            if (FileSystem.exists(libPath))
                return libPath;
        }

        return null;

    }

    /**
     * Creates a minimal static library marking the given platform
     * (device or simulator), to be used as a placeholder xcframework
     * slice: xcodebuild validates that the xcframework covers the
     * platform being built at build planning time, before the build
     * phase that compiles the actual code has run, so the bundle must
     * always contain both a device and a simulator slice. Placeholder
     * slices are replaced with the real code by `ios compile`.
     */
    public static function createPlaceholderLib(cwd:String, project:Project, simulator:Bool, destDir:String):String {

        var minVersion = context.defines.exists('HXCPP_IOS_MIN_VERSION') ? context.defines.get('HXCPP_IOS_MIN_VERSION') : '16.0';
        var sdkName = simulator ? 'iphonesimulator' : 'iphoneos';
        var targets = simulator ? ['arm64-apple-ios$minVersion-simulator', 'x86_64-apple-ios$minVersion-simulator'] : ['arm64-apple-ios$minVersion'];

        if (!FileSystem.exists(destDir)) {
            FileSystem.createDirectory(destDir);
        }

        var sourcePath = Path.join([destDir, 'placeholder.c']);
        File.saveContent(sourcePath, '');

        var objectPaths = [];
        for (target in targets) {
            var objectPath = Path.join([destDir, 'placeholder-' + target.split('-')[0] + '.o']);
            if (command('xcrun', ['--sdk', sdkName, 'clang', '-target', target, '-c', sourcePath, '-o', objectPath]).status != 0) {
                fail('Failed to compile placeholder object for target $target');
            }
            objectPaths.push(objectPath);
        }

        var libPath = Path.join([destDir, 'lib' + project.app.name + '.a']);
        var libtoolArgs = ['--sdk', sdkName, 'libtool', '-static', '-no_warning_for_no_symbols', '-o', libPath];
        if (command('xcrun', libtoolArgs.concat(objectPaths)).status != 0) {
            fail('Failed to create placeholder library for $sdkName');
        }

        return libPath;

    }

    /**
     * Packages the app device + simulator static libraries as a single
     * xcframework, referenced by the Xcode project. Both platforms live
     * in the same bundle, Xcode picks the slice matching the build
     * destination, and the project links a single stable reference with
     * no per-target configuration.
     */
    public static function packageAppXcframework(cwd:String, project:Project, deviceLib:String, simulatorLib:String):Void {

        var xcframeworkPath = appXcframeworkPath(cwd, project);

        // Skip repackaging when both slices already match: it keeps the
        // bundle untouched so Xcode can skip re-copying and re-linking it
        var existingDeviceLib = appXcframeworkSliceLib(cwd, project, false);
        var existingSimulatorLib = appXcframeworkSliceLib(cwd, project, true);
        if (existingDeviceLib != null && existingSimulatorLib != null
            && command('cmp', ['-s', deviceLib, existingDeviceLib], { mute: true }).status == 0
            && command('cmp', ['-s', simulatorLib, existingSimulatorLib], { mute: true }).status == 0) {
            return;
        }

        var frameworksDir = Path.directory(xcframeworkPath);
        if (!FileSystem.exists(frameworksDir)) {
            FileSystem.createDirectory(frameworksDir);
        }

        // A source library can be a slice of the existing bundle (when
        // only refreshing the other platform): move it out before the
        // bundle gets deleted. The file name is kept because
        // -create-xcframework uses it as the library name in the slice.
        var tmpDirs = [];
        if (deviceLib.startsWith(xcframeworkPath)) {
            var tmpDir = Path.join([frameworksDir, '.repackage-iphoneos']);
            var tmpLib = Path.join([tmpDir, Path.withoutDirectory(deviceLib)]);
            if (!FileSystem.exists(tmpDir)) {
                FileSystem.createDirectory(tmpDir);
            }
            File.copy(deviceLib, tmpLib);
            deviceLib = tmpLib;
            tmpDirs.push(tmpDir);
        }
        if (simulatorLib.startsWith(xcframeworkPath)) {
            var tmpDir = Path.join([frameworksDir, '.repackage-iphonesimulator']);
            var tmpLib = Path.join([tmpDir, Path.withoutDirectory(simulatorLib)]);
            if (!FileSystem.exists(tmpDir)) {
                FileSystem.createDirectory(tmpDir);
            }
            File.copy(simulatorLib, tmpLib);
            simulatorLib = tmpLib;
            tmpDirs.push(tmpDir);
        }

        // xcodebuild -create-xcframework refuses to overwrite
        if (FileSystem.exists(xcframeworkPath)) {
            Files.deleteRecursive(xcframeworkPath);
        }

        print('Package ' + project.app.name + '.xcframework');
        var status = command('xcodebuild', [
            '-create-xcframework',
            '-library', deviceLib,
            '-library', simulatorLib,
            '-output', xcframeworkPath
        ]).status;

        for (tmpDir in tmpDirs) {
            Files.deleteRecursive(tmpDir);
        }

        if (status != 0) {
            fail('Failed to package xcframework');
        }

    }

    /**
     * Name of the SDL build to use. Camera and HIDAPI (Bluetooth) support are
     * only included when the project asks for it with `ceramic_sdl_camera` and
     * `ceramic_sdl_hidapi`, because Apple requires every app that includes this
     * code to declare why it uses the camera or Bluetooth.
     */
    public static function sdlBuildName():String {

        var name = 'sdl3-ios-universal';
        if (context.defines.exists('ceramic_sdl_camera')) name += '-camera';
        if (context.defines.exists('ceramic_sdl_hidapi')) name += '-hidapi';
        return name;

    }

    public static function haveSameContent(filePath1:String, filePath2:String):Bool {

        if (!FileSystem.exists(filePath1) || !FileSystem.exists(filePath2)) return false;
        if (FileSystem.stat(filePath1).size != FileSystem.stat(filePath2).size) return false;

        return File.getBytes(filePath1).compare(File.getBytes(filePath2)) == 0;

    }

    /**
     * Warns when the app Info.plist lacks a usage description required by the
     * optional SDL features enabled in the project.
     */
    public static function checkSdlUsageDescriptions(iosProjectPath:String):Void {

        var plistPath = Path.join([iosProjectPath, 'project', 'project-Info.plist']);
        if (!FileSystem.exists(plistPath)) return;

        var requiredKeys = [
            { define: 'ceramic_sdl_camera', key: 'NSCameraUsageDescription' },
            { define: 'ceramic_sdl_hidapi', key: 'NSBluetoothAlwaysUsageDescription' }
        ];

        for (item in requiredKeys) {
            if (!context.defines.exists(item.define)) continue;
            if (command('plutil', ['-extract', item.key, 'raw', '-o', '-', plistPath], { mute: true }).status != 0) {
                warning(item.define + ' is enabled but ' + item.key + ' is missing in ' + plistPath + ': the App Store will reject the app');
            }
        }

    }

    /**
     * Adds the Info.plist keys required by App Store validation to every
     * framework of the given xcframework, when they are missing.
     * Existing values are left untouched.
     */
    public static function completeFrameworkInfoPlists(xcframeworkPath:String):Void {

        if (!FileSystem.exists(xcframeworkPath)) return;

        // The minimum version must match the one the frameworks are built with
        var requiredKeys = [
            { key: 'CFBundleShortVersionString', value: '1.0' },
            { key: 'MinimumOSVersion', value: '16.0' }
        ];

        var frameworkName = Path.withoutExtension(Path.withoutDirectory(xcframeworkPath)) + '.framework';

        for (slice in FileSystem.readDirectory(xcframeworkPath)) {
            var plistPath = Path.join([xcframeworkPath, slice, frameworkName, 'Info.plist']);
            if (!FileSystem.exists(plistPath)) continue;

            for (item in requiredKeys) {
                if (command('plutil', ['-extract', item.key, 'raw', '-o', '-', plistPath], { mute: true }).status == 0) continue;

                if (command('plutil', ['-insert', item.key, '-string', item.value, plistPath]).status != 0) {
                    fail('Failed to add ' + item.key + ' to ' + plistPath);
                }
            }
        }

    }

    /**
     * Generates a dSYM for the device slice of a prebuilt framework and
     * declares it in the xcframework, so that Xcode adds it to archives.
     * Prebuilt frameworks have no debug info: the dSYM only provides function
     * names, but its UUID matches and App Store Connect accepts it.
     * Does nothing if the slice already declares debug symbols.
     */
    public static function ensureFrameworkDebugSymbols(xcframeworkPath:String):Void {

        if (!FileSystem.exists(xcframeworkPath)) return;

        var name = Path.withoutExtension(Path.withoutDirectory(xcframeworkPath));
        var plistPath = Path.join([xcframeworkPath, 'Info.plist']);

        var i = 0;
        while (true) {
            var entry = 'AvailableLibraries.' + (i++);

            var identifier = command('plutil', ['-extract', entry + '.LibraryIdentifier', 'raw', '-o', '-', plistPath], { mute: true });
            if (identifier.status != 0) break;

            // Only device builds are archived
            if (command('plutil', ['-extract', entry + '.SupportedPlatformVariant', 'raw', '-o', '-', plistPath], { mute: true }).status == 0) continue;
            if (command('plutil', ['-extract', entry + '.DebugSymbolsPath', 'raw', '-o', '-', plistPath], { mute: true }).status == 0) continue;

            var slicePath = Path.join([xcframeworkPath, identifier.stdout.trim()]);
            var binaryPath = Path.join([slicePath, name + '.framework', name]);
            if (!FileSystem.exists(binaryPath)) continue;

            var dsymsPath = Path.join([slicePath, 'dSYMs']);
            if (!FileSystem.exists(dsymsPath)) {
                FileSystem.createDirectory(dsymsPath);
            }

            // Missing symbols don't prevent from building or uploading an app
            if (command('xcrun', ['dsymutil', binaryPath, '-o', Path.join([dsymsPath, name + '.framework.dSYM'])], { mute: true }).status != 0
                || command('plutil', ['-insert', entry + '.DebugSymbolsPath', '-string', 'dSYMs', plistPath]).status != 0) {
                warning('Failed to generate debug symbols of ' + binaryPath);
            }
        }

    }

    /**
     * Makes sure the app xcframework exists with both a device and a
     * simulator slice, creating placeholder slices when no compiled
     * library is available yet for a platform.
     */
    public static function ensureAppXcframework(cwd:String, project:Project, outTargetPath:String):Void {

        var deviceLib = compiledLibPath(project, outTargetPath, false);
        var simulatorLib = compiledLibPath(project, outTargetPath, true);
        if (deviceLib == null)
            deviceLib = appXcframeworkSliceLib(cwd, project, false);
        if (simulatorLib == null)
            simulatorLib = appXcframeworkSliceLib(cwd, project, true);

        if (deviceLib == null) {
            deviceLib = createPlaceholderLib(cwd, project, false, Path.join([outTargetPath, 'cpp', 'lib-iphoneos-placeholder']));
        }
        if (simulatorLib == null) {
            simulatorLib = createPlaceholderLib(cwd, project, true, Path.join([outTargetPath, 'cpp', 'lib-iphonesimulator-placeholder']));
        }

        packageAppXcframework(cwd, project, deviceLib, simulatorLib);

    }

    /**
     * Returns the path of the compiled per-platform app library
     * (produced by `ios compile`), or null if it doesn't exist yet.
     */
    public static function compiledLibPath(project:Project, outTargetPath:String, simulator:Bool):String {

        var sdkName = simulator ? 'iphonesimulator' : 'iphoneos';
        var libPath = Path.join([outTargetPath, 'cpp', 'lib-' + sdkName, 'lib' + project.app.name + '.a']);
        return FileSystem.exists(libPath) ? libPath : null;

    }

    public static function headerSearchPaths(cwd:String, project:Project, debug:Bool):Array<String> {

        // Get header search paths
        //
        var headerSearchPaths = [];

        // Project headers
        //
        var iosProjectPath = Path.join([cwd, 'project/ios']);

        // Classes included in project root's Classes dir
        headerSearchPaths.push(iosProjectPath + '/project/Classes');
        // Headers included in project root dir
        headerSearchPaths.push(iosProjectPath);
        // Headers included in ceramic project root dir as well
        headerSearchPaths.push(cwd);

        return headerSearchPaths;

    }

}

package backend.tools.tasks;

import haxe.Json;
import haxe.ds.ReadOnlyArray;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import tools.Files;
import tools.Helpers.*;

using StringTools;

class ClaySetup extends tools.Task {

    public static var requiredLibs(get,never):ReadOnlyArray<String>;
    static function get_requiredLibs():ReadOnlyArray<String> {
        var _requiredLibs:Array<String> = ['clay', 'linc_ogg', 'linc_opengl', 'linc_stb', 'linc_timestamp', 'linc_soloud', 'linc_efsw'];
        return cast _requiredLibs;
    }

/// Properties

    var target:tools.BuildTarget;

    var variant:String;

    var continueOnFail:Bool;

/// Lifecycle

    public function new(target:tools.BuildTarget, variant:String, continueOnFail:Bool) {

        super();

        this.target = target;
        this.variant = variant;
        this.continueOnFail = continueOnFail;

    }

    override function run(cwd:String, args:Array<String>):Void {

        // `--update-framework` used to force this step; it is now always performed
        // (cheap and self-repairing), so the flag is accepted but has no effect anymore
        ensureRequiredLibs(cwd);

        var project = new tools.Project();
        var projectPath = Path.join([cwd, 'ceramic.yml']);
        project.loadAppFile(projectPath);

        var backendName = 'clay';
        var ceramicPath = context.ceramicToolsPath;

        var sharedHxml = project.sharedHxml();

        var outPath = Path.join([cwd, 'out']);
        var targetPath = target.outPath(backendName, cwd, context.debug, variant);
        var hxmlPath = Path.join([targetPath, 'project.hxml']);
        var force = args.indexOf('--force') != -1;

        // Compute relative ceramicPath
        var runtimePath = Path.normalize(Path.join([ceramicPath, '../runtime']));
        var runtimePathRelative = getRelativePath(runtimePath, targetPath);
        var backendRuntimePath = Path.normalize(Path.join([context.plugin.path, 'runtime']));
        var backendRuntimePathRelative = getRelativePath(backendRuntimePath, targetPath);
        var clayOpenGLPath = Path.normalize(Path.join([ceramicPath, '../git/clay/src-opengl']));
        var clayOpenGLPathRelative = getRelativePath(clayOpenGLPath, targetPath);
        var clayMiniaudioPath = Path.normalize(Path.join([ceramicPath, '../git/clay/src-miniaudio']));
        var clayMiniaudioPathRelative = getRelativePath(clayMiniaudioPath, targetPath);

        // If ceramic.yml has changed, force setup update
        //if (!force && updateProject && !Files.haveSameLastModified(projectPath, hxmlPath)) {

            // For now, always update setup to prevent out of sync files
            // This could be improved later but is not critical
            force = true;

        //}

        if (FileSystem.exists(targetPath)) {
            if (!force) {
                if (continueOnFail) {
                    print('No need to update setup.');
                    return;
                } else {
                    fail('Target path already exists: $targetPath\nUse --force to run setup anyway.');
                }
            }
        }
        else {
            try {
                FileSystem.createDirectory(targetPath);
            } catch (e:Dynamic) {
                fail('Error when creating directory: ' + e);
            }
        }

        var libsHxml = [];

        var appLibs:Array<Dynamic> = project.app.libs;
        for (lib in appLibs) {
            var libName:String = null;
            var libVersion:String = "*";
            if (Std.isOfType(lib, String)) {
                libName = lib;
            } else {
                for (k in Reflect.fields(lib)) {
                    libName = k;
                    libVersion = Reflect.field(lib, k);
                    break;
                }
            }
            if (libVersion.trim() == '' || libVersion == '*') {
                libsHxml.push('-lib $libName');
            }
            else if (libVersion.startsWith('git:')) {
                libsHxml.push('-lib ' + libName + ':git');
            }
            else {
                libsHxml.push('-lib $libName:$libVersion');
            }
        }

        var haxeflagsHxml = [];

        if (project.app.hxml != null) {
            var parsedHxml = tools.Hxml.parse(project.app.hxml);
            if (parsedHxml != null && parsedHxml.length > 0) {
                parsedHxml = tools.Hxml.formatAndChangeRelativeDir(parsedHxml, cwd, targetPath);
                var flagParts = [];
                for (flag in parsedHxml) {
                    flag = flag.trim();
                    if (flag != '') {
                        if (!flag.startsWith('-')) {
                            flagParts.push(flag);
                        }
                        else {
                            if (flagParts.length > 0) {
                                haxeflagsHxml.push(flagParts.join(' '));
                            }
                            flagParts = [flag];
                        }
                    }
                }
                if (flagParts.length > 0) {
                    haxeflagsHxml.push(flagParts.join(' '));
                }
            }
        }

        if (project.app.defines.ceramic_use_electron) {
            haxeflagsHxml.push('-D clay_web_use_electron_fs');
            haxeflagsHxml.push('-D clay_web_use_electron_pngjs');
        }

        // Whether audio worklets run in the standalone library (see `standaloneAudioWorklets()`)
        var cppiaBuild = extractArgFlag(args, 'cppia') || context.defines.exists('ceramic_cppia');
        var standaloneWorklets = standaloneAudioWorklets(target, cppiaBuild, project.app.defines);

        for (key in Reflect.fields(project.app.defines)) {
            // Written below, from what was decided above: a project that sets
            // it still builds where the standalone library is not available
            if (key == 'ceramic_standalone_audio_worklets') continue;
            var val:Dynamic = Reflect.field(project.app.defines, key);
            if (val == true) {
                haxeflagsHxml.push('-D $key');
            } else {
                haxeflagsHxml.push('-D $key=$val');
            }
        }

        // Standalone audio worklets: the define every source checks, and the
        // path of the transpiled C++ output, used by the
        // linc_audio_worklets.xml build file to compile the standalone
        // library with the project
        if (standaloneWorklets) {
            haxeflagsHxml.push('-D ceramic_standalone_audio_worklets');
            haxeflagsHxml.push('-D audio_worklets_out=' + Path.join([targetPath, 'audio-filters', 'cpp']));
        }

        var classPathsHxml = '';
        for (entry in (project.app.paths:Array<String>)) {
            if (Path.isAbsolute(entry)) {
                var relativePath = getRelativePath(entry, targetPath);
                classPathsHxml += '-cp ' + relativePath + '\n';
            }
            else {
                var relativePath = getRelativePath(Path.join([cwd, entry]), targetPath);
                classPathsHxml += '-cp ' + relativePath + '\n';
            }
        }

        var targetFlags:String;
        if (target.name == 'web') {
            targetFlags = '-js ${Path.join([cwd, 'project', 'web', project.app.name + '.js'])}';
            targetFlags += '\n' + '-D clay_web';
            targetFlags += '\n' + '-D ceramic_soft_inline';
            targetFlags += '\n' + '-D clay_shader_from_source';
            targetFlags += '\n' + '-D ceramic_auto_block_default_scroll';
            targetFlags += '\n' + '-D clay_webgl_unpack_premultiply_alpha';

            if (!context.defines.exists('clipper_int64')) {
                targetFlags += '\n' + '-D clipper_int64_as_float64';
            }
        }
        else {
            if (target.name == 'cppia') {
                targetFlags = '-cppia app.cppia';
            }
            else {
                targetFlags = '-cpp cpp';
            }
            targetFlags += '\n' + '-D tracker_synchronized';
            targetFlags += '\n' + '-lib hxcpp';
            targetFlags += '\n' + '-lib linc_opengl';
            targetFlags += '\n' + '-lib linc_ogg';
            targetFlags += '\n' + '-lib linc_stb';
            targetFlags += '\n' + '-lib linc_timestamp';
            targetFlags += '\n' + '-D clay_soloud';
            targetFlags += '\n' + '-lib linc_soloud';
            if (target.name == 'mac' || target.name == 'windows' || target.name == 'linux') {
                // Folder watching with the notifications of the system (ceramic.NativeFileWatch).
                // Only compiled when the app uses it
                targetFlags += '\n' + '-lib linc_efsw';
            }
            targetFlags += '\n' + '-D hxcpp_static_std';
            targetFlags += '\n' + '-D HXCPP_CPP17';
            targetFlags += '\n' + '-D clay_native';
            targetFlags += '\n' + '-D clay_sdl';
            if (target.name == 'ios' || target.name == 'android' || context.defines.exists('gles_angle')) {
                targetFlags += '\n' + '-D linc_opengl_GLES';
            }
            if (target.name == 'android') {
                // On android, we ran into a shader bug when using "last" texture slot available
                targetFlags += '\n' + '-D ceramic_avoid_last_texture_slot';

                // And let's add ndk version (needed for linking with proper binary versions)
                targetFlags += '\n' + '-D clay_android_ndk_r' + tools.AndroidUtils.ndkVersionNumber();
            }
            if (context.defines.exists('gles_angle')) {
                // Add ANGLE-specific defines here if needed
                // if (target.name == 'ios') {
                //     targetFlags += '\n' + '-D clay_use_glad';
                //     targetFlags += '\n' + '-D linc_opengl_glad';
                // }
            }
            else {
                if (target.name == 'mac' || target.name == 'windows' || target.name == 'linux') {
                    targetFlags += '\n' + '-D clay_use_glew';
                    targetFlags += '\n' + '-D linc_opengl_glew';
                }
            }
            if (target.name == 'mac' && context.defines.exists('gles_angle') && !context.defines.exists('ceramic_no_clay_wait_drawable_first')) {
                // ANGLE Metal: the wait for the drawable lands in the first draw call of the
                // frame, so the loop takes it first (before reading input) and paces itself on it.
                // Not on iOS: its loop is a display link callback, and waiting for the drawable
                // inside it halves the frame rate (measured on a device)
                targetFlags += '\n' + '-D clay_wait_drawable_first';
            }
            targetFlags += '\n' + '-D clay_shader_from_source';
        }

        var hxmlFileContent = ('
-main ${target.name == 'cppia' ? 'CPPIAMain' : 'backend.Main'}
$targetFlags
-D ${target.name}
-D no-console
' + classPathsHxml + '-cp ' + Path.join([runtimePathRelative, 'src']) + '
-cp ' + Path.join([backendRuntimePathRelative, 'src']) + '
-cp ' + '../../../src' + '${sharedHxml != null && sharedHxml.length > 0 ? '\n' + sharedHxml.join('\n') : ''}
${libsHxml.join('\n')}
-lib clay
-cp ' + clayOpenGLPathRelative + '
-cp ' + clayMiniaudioPathRelative + '
-D clay_app_id=' + Json.stringify(project.app.name) + '${storageNameHxml(project.app.storageName)}
${haxeflagsHxml.join('\n')}
').ltrim();

        // Cppia split mode: the app is compiled as a native HOST (ceramic
        // runtime + clay backend, exporting its classes) and a cppia CLIENT
        // (the project code only, rebuilt in seconds). project.hxml becomes
        // the host build, project-cppia.hxml the client build.
        var cppiaMode = cppiaBuild;
        if (cppiaMode && target.name != 'web') {

            // Host: same as the monolithic build, minus the project code.
            // Only the paths living inside the project directory are project
            // code; plugin-contributed absolute paths (shade runtime, etc.)
            // belong to the host.
            var hostContent = hxmlFileContent;
            hostContent = hostContent.replace('-cp ' + '../../../src' + '\n', '');
            var normalizedCwd = Path.normalize(cwd);
            for (entry in (project.app.paths:Array<String>)) {
                var absEntry = Path.isAbsolute(entry) ? entry : Path.join([cwd, entry]);
                if (Path.normalize(absEntry).startsWith(normalizedCwd + '/')) {
                    var relativePath = getRelativePath(absEntry, targetPath);
                    hostContent = hostContent.replace('-cp ' + relativePath + '\n', '');
                }
            }
            // Typing order matters when no project code is compiled in:
            // if `ceramic.App` is the first module typed, its own typing
            // recursively reaches modules that use the `app` shortcut while
            // `App` is still being built, and `ceramic.Shortcuts` fails to
            // type. Forcing Shortcuts first (the canonical cppia-host
            // pattern of listing extra modules) restores a valid order.
            hostContent += 'ceramic.Shortcuts\n';
            hostContent += '-D ceramic_cppia_host\n';
            hostContent += '-D scriptable\n';
            hostContent += '-D dll_export=export_classes.info\n';
            hostContent += '-dce no\n';

            // Client: the project code compiled to cppia against the host
            // exports (same defines so conditional compilation matches)
            var clientContent = hxmlFileContent;
            clientContent = clientContent.replace('-main backend.Main', '-main CPPIAMain');
            clientContent = clientContent.replace('-cpp cpp', '-cppia app.cppia');
            clientContent += '-D cppia\n';
            clientContent += '-D dll_import=export_classes.info\n';
            clientContent += '-dce no\n';

            File.saveContent(hxmlPath, hostContent);
            Files.setToSameLastModified(projectPath, hxmlPath);

            var clientHxmlPath = Path.join([targetPath, 'project-cppia.hxml']);
            File.saveContent(clientHxmlPath, clientContent);
            Files.setToSameLastModified(projectPath, clientHxmlPath);

            print('Updated clay hxml (cppia host) at: $hxmlPath');
            print('Updated clay hxml (cppia client) at: $clientHxmlPath');
        }
        else {

            // Save hxml file
            File.saveContent(hxmlPath, hxmlFileContent);
            Files.setToSameLastModified(projectPath, hxmlPath);

            print('Updated clay hxml at: $hxmlPath');
        }

    }

    /**
     * Whether the audio worklets of a build run in the standalone library:
     * worklets transpiled to plain C++ by reflaxe.CPP, with an audio thread
     * that never enters the hxcpp runtime.
     *
     * This is the default on every native target. The legacy path (worklets
     * run through hxcpp on the audio thread) is used instead:
     *
     * - when the project or the command line sets
     *   `ceramic_no_standalone_audio_worklets`;
     * - in cppia builds, host and client: the worklets of the client are
     *   not known when the host is compiled.
     *
     * The tools derive `ceramic_standalone_audio_worklets` from this answer
     * and write it to the build file: that define is the one the sources
     * check. A project that sets it itself gets the same result, and the
     * opt out wins when both are set.
     *
     * @param target The build target
     * @param cppia `true` for a cppia build
     * @param projectDefines The defines of the project (the `defines` of its loaded `app`), if any
     */
    public static function standaloneAudioWorklets(target:tools.BuildTarget, cppia:Bool, ?projectDefines:Dynamic):Bool {

        if (target.name == 'web' || target.name == 'cppia')
            return false;

        if (cppia)
            return false;

        if (context.defines.exists('ceramic_no_standalone_audio_worklets'))
            return false;

        if (projectDefines != null && Reflect.hasField(projectDefines, 'ceramic_no_standalone_audio_worklets'))
            return false;

        return true;

    }

    /**
     * Returns the build file line that sets the `clay_app_storage_name` define from
     * the optional `storageName` key of the `app:` section of `ceramic.yml`, or an
     * empty string when the key is not set (or empty), which keeps the app storage
     * folder derived from the app identifier.
     *
     * With `storageName: com.example.game` the storage folder is named exactly
     * `com.example.game` (the name is not split at its dots).
     */
    public static function storageNameHxml(storageName:Dynamic):String {

        if (storageName == null)
            return '';

        final name = Std.string(storageName).trim();
        if (name.length == 0)
            return '';

        return '\n-D clay_app_storage_name=' + Json.stringify(name);

    }

    /**
     * Register the clay backend libraries (`requiredLibs`) as `dev` haxelibs of the
     * project's local `.haxelib` repository, pointing to ceramic's `git/` checkouts.
     *
     * Always runs: `ensureHaxelibDevToCeramicGit()` is idempotent and rewrites a
     * missing or stale `.dev` entry. Deciding from `haxelib list` (as it used to)
     * only checked library names, so a broken entry was never repaired, and the
     * listing walks up parent directories, which lies for a project nested in a
     * directory that has its own `.haxelib`.
     */
    public static function ensureRequiredLibs(cwd:String):Void {

        for (lib in requiredLibs) {
            ensureHaxelibDevToCeramicGit(lib, cwd);
        }

        // Check that every lib has a valid dev entry
        for (lib in requiredLibs) {
            var devPath = Path.join([cwd, '.haxelib', lib, '.dev']);
            if (!FileSystem.exists(devPath) || !FileSystem.exists(File.getContent(devPath).trim())) {
                fail('Failed to install $lib in $cwd/.haxelib. Check log.');
            }
        }

    }

}

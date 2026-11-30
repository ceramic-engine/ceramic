package backend.tools.tasks;

import haxe.DynamicAccess;
import haxe.Json;
import haxe.crypto.Md5;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import tools.Equal;
import tools.Files;
import tools.Helpers.*;
import tools.InstanceManager;

using StringTools;
using tools.Colors;

class ClayBuild extends tools.Task {

    /// Properties

    var target:tools.BuildTarget;

    var variant:String;

    var config:tools.BuildTarget.BuildConfig;

    /// Lifecycle

    public function new(target:tools.BuildTarget, variant:String, configIndex:Int) {
        super();

        this.target = target;
        this.variant = variant;
        this.config = target.configs[configIndex];

    }

    override function run(cwd:String, args:Array<String>):Void {

        var backendName = 'clay';
        var outTargetPath = target.outPath(backendName, cwd, context.debug, variant);

        // Get project file
        var project = ensureCeramicProject(cwd, args, App);

        // Ensure flow project exist
        if (!FileSystem.exists(outTargetPath)) {
            fail('Missing clay project file. Did you setup this target? (missing path $outTargetPath / ${context.debug})');
        }

        var ceramicPath = context.ceramicToolsPath;

        var outPath = Path.join([cwd, 'out']);
        var action = null;
        var debug = context.debug;
        var simulator = extractArgFlag(args, 'simulator');
        var noSkip = extractArgFlag(args, 'no-skip') || context.defines.exists('ceramic_no_skip');
        var useNativeBridge = extractArgFlag(args, 'native-bridge') || context.defines.exists('ceramic_native_bridge');
        var archs = extractArgValue(args, 'archs');
        var cppiaFlag = extractArgFlag(args, 'cppia') || context.defines.exists('ceramic_cppia');
        var didSkipCompilation = false;

        switch (config) {
            case Build(displayName):
                action = 'build';
            case Run(displayName):
                action = 'run';
            case Clean(displayName):
                action = 'clean';
        }

        if (action == 'run') {
            // Prevent multiple instances running
            InstanceManager.makeUnique('run ~ ' + cwd);
        }

        if (action == 'clean') {
            // Simply remove all generated file if cleaning
            runHooks(cwd, args, project.app.hooks, 'begin clean');
            tools.Files.deleteRecursive(outTargetPath);
            runHooks(cwd, args, project.app.hooks, 'end clean');
        }

        // Save last modified list callback
        var saveLastModifiedListCallback:Void->Void = null;

        // Forbid skip haxe compilation?
        var forbidSkipHaxeCompilation = false;
        var hotReloadFlag = extractArgFlag(args, 'hot-reload');
        var hotReloadPort = extractArgValue(args, 'hot-reload-port');
        if (target.name == 'web' && hotReloadFlag) {
            // If hot reload is enabled on web, yes, never skip
            forbidSkipHaxeCompilation = true;
        }

        // Check if we could skip haxe compilation
        var skipHaxeCompilation = false;
        if (!forbidSkipHaxeCompilation && (action == 'run' || action == 'build')) {
            var lastModifiedListFile = Path.join([outTargetPath, (debug ? 'lastModifiedList-debug.json' : 'lastModifiedList.json')]);
            var lastModifiedListBefore:DynamicAccess<Float> = null;
            var ceramicYmlPath = Path.join([cwd, 'ceramic.yml']);

            var pathsToScan = [Path.join([cwd, 'src'])];
            var projectPaths:Array<String> = context.project.app.paths;
            for (aPath in projectPaths) {
                if (Path.isAbsolute(aPath) && pathsToScan.indexOf(aPath) == -1) {
                    pathsToScan.push(aPath);
                } else {
                    aPath = Path.join([cwd, aPath]);
                    if (pathsToScan.indexOf(aPath) == -1) {
                        pathsToScan.push(aPath);
                    }
                }
            }
            var lastModifiedListAfter:DynamicAccess<Float> = {};
            for (toScan in pathsToScan) {
                Files.getDirectoryLastModifiedList(toScan, '.hx', lastModifiedListAfter);
            }
            lastModifiedListAfter.set(ceramicYmlPath, Files.getLastModified(ceramicYmlPath));

            // Read previous file
            if (FileSystem.exists(lastModifiedListFile)) {
                lastModifiedListBefore = Json.parse(File.getContent(lastModifiedListFile));
            }

            if (!noSkip && lastModifiedListBefore != null) {
                if (!Files.hasDirectoryChanged(lastModifiedListBefore, lastModifiedListAfter)) {
                    skipHaxeCompilation = true;
                }
            }

            if (!skipHaxeCompilation) {
                saveLastModifiedListCallback = function() {
                    // Save new last modified list
                    File.saveContent(lastModifiedListFile, Json.stringify(lastModifiedListAfter));
                };
            } else {
                print('Skip haxe compilation');
                didSkipCompilation = true;
            }
        }

        // Cppia split mode: the skip logic above (project sources) drives
        // the CLIENT compile; the native HOST is only rebuilt when the
        // engine side (runtime, backend, clay, hxml) changed
        var cppiaHostStale = false;
        var cppiaHostHashFile:String = null;
        var cppiaHostHash:String = null;
        if (cppiaFlag && (action == 'build' || action == 'run')) {
            cppiaHostHashFile = Path.join([outTargetPath, '.cppia-host-hash']);
            cppiaHostHash = Files.hashDirectory(Path.join([context.ceramicRuntimePath, 'src']))
                + '-' + Files.hashDirectory(Path.join([context.plugins.get('clay').path, 'runtime', 'src']))
                + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'clay', 'src']))
                + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'hxcpp', 'src']))
                + '-' + Md5.encode(File.getContent(Path.join([outTargetPath, 'project.hxml'])));
            var exportInfoPath = Path.join([outTargetPath, 'export_classes.info']);
            // The cppia build now has its own out/ dir (outPathWithName adds a
            // `-cppia` segment), so a standard build can no longer clobber the
            // host C++; the host is rebuilt only when the engine side changed.
            cppiaHostStale = !FileSystem.exists(exportInfoPath)
                || !FileSystem.exists(cppiaHostHashFile)
                || File.getContent(cppiaHostHashFile) != cppiaHostHash;
            if (!cppiaHostStale) {
                print('Skip cppia host compilation (up to date)');
            }
        }

        // Copy transpiled shaders to platform assets (directly in the
        // assets folder, no subfolder). This must also happen when haxe
        // compilation is skipped: the platform assets directory may have
        // been cleaned or regenerated since the previous build, and a
        // missing default shader otherwise only surfaces much later, as a
        // hard-to-diagnose null object reference on the first rendered
        // frame of the app.
        function copyTranspiledShadersToPlatformAssets():Void {
            var glslOutputPath = Path.join([outTargetPath, 'shade', 'glsl']);
            if (FileSystem.exists(glslOutputPath)) {
                var clayBackendTools:backend.tools.ClayBackendTools = cast context.backend;
                var dstAssetsPath:String = clayBackendTools.getDstAssetsPath(cwd, target, variant);

                if (dstAssetsPath != null) {
                    // Ensure assets directory exists
                    if (!FileSystem.exists(dstAssetsPath)) {
                        FileSystem.createDirectory(dstAssetsPath);
                    }

                    // Copy all generated shader files directly to assets folder
                    for (file in FileSystem.readDirectory(glslOutputPath)) {
                        Files.copyIfNeeded(
                            Path.join([glslOutputPath, file]),
                            Path.join([dstAssetsPath, file])
                        );
                    }
                }
            }
        }

        // Transpile the project/engine shade shaders to GLSL from one or more
        // `info.json` files (each written by a `ShadeMacro.initRegister` pass),
        // then copy the result to the platform assets. Taking several info
        // files lets the cppia split combine engine shaders (host compile) with
        // project shaders (client compile) in a single transpilation.
        function transpileShadersFromInfos(infoPaths:Array<String>):Void {

            var glslOutputPath = Path.join([outTargetPath, 'shade', 'glsl']);
            var prevShadersJsonPath = Path.join([outTargetPath, 'shade', 'prev-info.json']);

            // Union the shader references from every info file, deduped by hash
            var uniqueShaders:Map<String, String> = new Map();
            var combinedRefs:Array<Dynamic> = [];
            for (infoPath in infoPaths) {
                if (!FileSystem.exists(infoPath)) continue;
                var shaders:Dynamic = Json.parse(File.getContent(infoPath));
                if (shaders == null || shaders.shaders == null) continue;
                var refs:Array<{ pack:Array<String>, name:String, filePath:String, hash:String }> = shaders.shaders;
                for (ref in refs) {
                    if (!uniqueShaders.exists(ref.hash)) {
                        uniqueShaders.set(ref.hash, ref.filePath);
                        combinedRefs.push(ref);
                    }
                }
            }

            if (combinedRefs.length == 0) return;

            // Skip key: the combined refs + the transpiler sources hash (a
            // transpiler change must invalidate previously generated shaders)
            var combined:Dynamic = {
                shaders: combinedRefs,
                transpiler: Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'shade', 'src']))
                    + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'reflaxe', 'src']))
            };

            var prevShaders:Dynamic = null;
            if (FileSystem.exists(prevShadersJsonPath)) {
                prevShaders = Json.parse(File.getContent(prevShadersJsonPath));
            }

            var shouldSkipShaderCompilation = prevShaders != null && Equal.equal(prevShaders, combined, true)
                && FileSystem.exists(glslOutputPath);

            if (!shouldSkipShaderCompilation) {

                if (FileSystem.exists(glslOutputPath)) {
                    Files.deleteRecursive(glslOutputPath);
                }

                var shadeArgs:Array<String> = [];
                for (filePath in uniqueShaders) {
                    shadeArgs.push('--in');
                    shadeArgs.push(filePath);
                }
                shadeArgs.push('--target');
                shadeArgs.push('glsl');
                shadeArgs.push('--out');
                shadeArgs.push(glslOutputPath);
                print('Transpile shaders to GLSL');
                runTask('shade', shadeArgs);

                // Instanced variants: shader sources that opt in (they contain
                // `#if shade_instanced` blocks) are transpiled a second time
                // with the define; outputs get the `_inst` suffix.
                var instArgs:Array<String> = [];
                for (filePath in uniqueShaders) {
                    if (File.getContent(filePath).indexOf('shade_instanced') != -1) {
                        instArgs.push('--in');
                        instArgs.push(filePath);
                    }
                }
                if (instArgs.length > 0) {
                    instArgs.push('--target');
                    instArgs.push('glsl');
                    instArgs.push('--out');
                    instArgs.push(glslOutputPath);
                    instArgs.push('--hxml');
                    instArgs.push('-D shade_instanced');
                    print('Transpile instanced shader variants to GLSL');
                    runTask('shade', instArgs);
                }

                File.saveContent(prevShadersJsonPath, Json.stringify(combined, null, '    '));
            }

            copyTranspiledShadersToPlatformAssets();

        }

        // Build haxe
        var status = 0;
        if ((cppiaFlag ? cppiaHostStale : !skipHaxeCompilation) && (action == 'build' || action == 'run')) {

            runHooks(cwd, args, project.app.hooks, 'begin build');

            // General target build with haxe
            //
            var cmdArgs = ['project.hxml'];

            if (debug) {
                cmdArgs.push('-debug');
            }

            // Detect if a haxe compilation server is running
            var haxeServerPort = runningHaxeServerPort();
            if (haxeServerPort != -1) {
                cmdArgs.push('--connect');
                cmdArgs.push('' + haxeServerPort);
                cmdArgs.push('-D');
                cmdArgs.push('haxe_server=$haxeServerPort');
            }

            // Disable c++ compilation from haxe compiler when targetting these platforms,
            // because we will do it with hxcpp directly
            if (target.name == 'ios' || target.name == 'android' || target.name == 'mac' || target.name == 'windows' || target.name == 'linux') {
                cmdArgs.push('-D');
                cmdArgs.push('no-compilation');
            }

            if (haxeServerPort != -1) {
                print('Run haxe compiler (server on port $haxeServerPort)');
            }
            else {
                print('Run haxe compiler');
            }

            // Hot reload info
            if (target.name == 'web') {
                if (hotReloadFlag) {
                    cmdArgs.push('-D');
                    cmdArgs.push('ceramic_hotreload');
                }
                if (hotReloadPort != null) {
                    cmdArgs.push('-D');
                    cmdArgs.push('ceramic_hotreload_port=' + hotReloadPort);
                }
            }

            // Haxe shaders detection
            cmdArgs.push('--macro');
            cmdArgs.push('shade.macros.ShadeMacro.initRegister(' + Json.stringify(outTargetPath) + ')');

            // Audio filters
            cmdArgs.push('-D');
            cmdArgs.push('ceramic_audio_filters_collect_info');
            cmdArgs.push('--macro');
            cmdArgs.push('ceramic.macros.AudioFiltersMacro.init()');

            // Read previous audio-filters info
            var prevAudioFilters:Dynamic = null;
            final audioFiltersJsonPath = Path.join([outTargetPath, 'audio-filters', 'info.json']);
            final prevAudioFiltersJsonPath = Path.join([outTargetPath, 'audio-filters', 'prev-info.json']);
            if (FileSystem.exists(prevAudioFiltersJsonPath)) {
                prevAudioFilters = Json.parse(File.getContent(prevAudioFiltersJsonPath));
            }

            status = haxeWithChecksAndLogs(cmdArgs, {cwd: outTargetPath});

            if (status == 0) {
                // Read audio-filters.json
                var audioFilters:Dynamic = null;
                if (FileSystem.exists(audioFiltersJsonPath)) {
                    audioFilters = Json.parse(File.getContent(audioFiltersJsonPath));
                }

                // On native targets, worklets are only extracted and
                // transpiled for the standalone audio worklets library.
                // The legacy path runs the worklet classes compiled with
                // the app, and needs nothing from here.
                final standaloneWorklets = ClaySetup.standaloneAudioWorklets(target, cppiaFlag, project.app.defines);
                final extractWorklets = (target.name == 'web' || standaloneWorklets);

                if (audioFilters != null) {
                    if (extractWorklets) {
                        // The worklets output also depends on the audio plugin
                        // sources (glue + standalone backend), the transpiler
                        // sources and the runtime files copied into the worklets
                        // mini project: include their hash in the comparison so
                        // that changing them invalidates previous output
                        var standaloneInputsHash = Files.hashDirectory(Path.join([context.plugins.get('clay').path, 'audio']))
                            + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'reflaxe', 'src']))
                            + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'reflaxe.CPP', 'src']))
                            + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'reflaxe.CPP', 'std']));
                        for (runtimeFile in workletRuntimeFiles) {
                            standaloneInputsHash += '-' + Md5.encode(File.getContent(Path.join([context.ceramicRuntimePath, 'src/ceramic', runtimeFile])));
                        }
                        Reflect.setField(audioFilters, 'standalone', standaloneInputsHash);
                    }
                    else {
                        // (a build that goes back to the standalone library
                        // in the same output folder transpiles again)
                        Reflect.setField(audioFilters, 'standalone', 'off');
                    }
                }

                final workletsJsFilePath = Path.join([cwd, 'project', 'web', 'audio-worklets.js']);
                final workletsJsMinifiedFilePath = Path.join([cwd, 'project', 'web', 'audio-worklets.min.js']);

                final workletsCppPath = Path.join([outTargetPath, 'audio-filters', 'cpp']);

                if (audioFilters != null && !extractWorklets) {
                    // Legacy path on a native target: nothing to prepare
                    File.saveContent(prevAudioFiltersJsonPath, Json.stringify(audioFilters));
                }
                else if (audioFilters != null) {
                    // Compare previous and new audio filters json hashes
                    // (and skip if identical)
                    var workletIncludes = [];
                    var shouldSkipStandaloneFilters = true;
                    if (prevAudioFilters == null) {
                        shouldSkipStandaloneFilters = false;
                    }
                    else if (!Equal.equal(prevAudioFilters, audioFilters, true)) {
                        // (a deep comparison: both are trees just read from json)
                        shouldSkipStandaloneFilters = false;
                    }
                    else if (target.name != 'web' && ((audioFilters.worklets:Array<Dynamic>).length > 0)
                        != FileSystem.exists(Path.join([workletsCppPath, '_GeneratedFiles.json']))) {
                        // The transpiled output is gone, or there is one
                        // though the project has no worklet
                        shouldSkipStandaloneFilters = false;
                    }

                    // Prepare audio filters separate worklets project
                    if (!shouldSkipStandaloneFilters) {
                        var hasStandaloneFiltersToProcess = false;
                        final filterReferences:Array<{
                            pack: Array<String>,
                            name: String,
                            filePath: String,
                            hash: String,
                            min: Int,
                            max: Int
                        }> = audioFilters.filters;
                        final workletReferences:Array<{
                            pack: Array<String>,
                            name: String,
                            filePath: String,
                            hash: String,
                            min: Int,
                            max: Int
                        }> = audioFilters.worklets;

                        final copiedFiles:Map<String,Bool> = new Map();
                        final filtersHaxePath = Path.join([outTargetPath, 'audio-filters', 'haxe']);
                        if (FileSystem.exists(filtersHaxePath)) {
                            Files.deleteRecursive(filtersHaxePath);
                        }
                        FileSystem.createDirectory(filtersHaxePath);
                        for (ref in workletReferences) {
                            if (!hasStandaloneFiltersToProcess) {
                                hasStandaloneFiltersToProcess = true;
                                if (target.name == 'web') {
                                    print('Compile web audio worklets');
                                }
                                else {
                                    print('Transpile cpp audio worklets');
                                }
                            }

                            var pack = [].concat(ref.pack ?? []);
                            while (pack.length > 0 && pack[pack.length-1].charAt(0) != pack[pack.length-1].charAt(0).toLowerCase()) {
                                pack.pop();
                            }
                            final destPath = Path.join([filtersHaxePath].concat(pack).concat([ref.name + '.hx']));

                            var toInclude = ref.name;
                            if (pack.length > 0) {
                                toInclude = pack.join('.') + '.' + toInclude;
                            }
                            workletIncludes.push(toInclude);

                            if (!FileSystem.exists(Path.directory(destPath))) {
                                FileSystem.createDirectory(Path.directory(destPath));
                            }

                            var packDecl = '';
                            if (pack.length > 0) {
                                packDecl = 'package ' + pack.join('.') + ';' + #if windows '\r\n' #else '\n' #end;
                            }

                            File.saveContent(
                                destPath,
                                '$packDecl
import ceramic.AudioFilterWorklet;
import ceramic.AudioFilterBuffer;
import ceramic.Float32Array;
import ceramic.UInt8Array;
import haxe.ds.Vector;

${File.getContent(ref.filePath).substring(ref.min, ref.max)}
                                '
                            );
                        }
                        if (!hasStandaloneFiltersToProcess && target.name != 'web') {
                            // No worklet anymore: what was transpiled for the
                            // worklets of a previous build must not be compiled
                            // into this one
                            if (FileSystem.exists(workletsCppPath)) {
                                Files.deleteRecursive(workletsCppPath);
                            }
                        }
                        if (hasStandaloneFiltersToProcess) {
                            if (!FileSystem.exists(Path.join([filtersHaxePath, 'ceramic']))) {
                                FileSystem.createDirectory(Path.join([filtersHaxePath, 'ceramic']));
                            }
                            if (!FileSystem.exists(Path.join([filtersHaxePath, 'ceramic', 'macros']))) {
                                FileSystem.createDirectory(Path.join([filtersHaxePath, 'ceramic', 'macros']));
                            }
                            // The runtime files the worklets depend on
                            for (runtimeFile in workletRuntimeFiles) {
                                File.copy(
                                    Path.join([context.ceramicRuntimePath, 'src/ceramic', runtimeFile]),
                                    Path.join([filtersHaxePath, 'ceramic', runtimeFile])
                                );
                            }

                            var workletIncludesStr = '';
                            var workletResolveClassCases = '';
                            var workletFactoryCases = '';
                            for (toInclude in workletIncludes) {
                                workletIncludesStr += 'import ' + toInclude + ';' + #if windows '\r\n' #else '\n' #end;
                                workletResolveClassCases += '        case "' + toInclude + '": ' + toInclude + ';' + #if windows '\r\n' #else '\n' #end;
                                workletFactoryCases += '        case "' + toInclude + '": new ' + toInclude + '(filterId, bus);' + #if windows '\r\n' #else '\n' #end;
                            }

                            File.saveContent(
                                Path.join([filtersHaxePath, 'Main.hx']),
                                '
$workletIncludesStr
function main() {
    #if reflaxe
    backend.Audio.init(createWorkletInstance);
    #else
    backend.Audio.init(resolveWorkletClass);
    #end
}

#if reflaxe

// Standalone C++ context: worklet instances are created through this
// generated factory (plain constructor calls), as reflection is not
// available there
function createWorkletInstance(className:String, filterId:Int, bus:Int):Null<ceramic.AudioFilterWorklet> {
    return switch className {
$workletFactoryCases
        case _: null;
    }
}

#else

function resolveWorkletClass(className:String):Class<ceramic.AudioFilterWorklet> {
    return switch className {
$workletResolveClassCases
        case _: ceramic.AudioFilterWorklet;
    }
}

#end
                                '
                            );

                            if (target.name == 'web') {

                                final buildWorkletsStatus = haxeWithChecksAndLogs([
                                    '--class-path', '.',
                                    '--class-path', Path.join([context.plugins.get('clay').path, 'audio/src-web']),
                                    '--main', 'Main',
                                    '--js', workletsJsFilePath
                                ], {cwd: filtersHaxePath});

                                if (buildWorkletsStatus != 0) {
                                    // Worklet buils failed
                                    error('Error when building web audio worklets. (status = $buildWorkletsStatus)');
                                    Sys.exit(buildWorkletsStatus);
                                }

                            }
                            else {

                                var ceramicRoot = context.ceramicRootPath;
                                var reflaxePath = Path.join([ceramicRoot, 'git', 'reflaxe', 'src']);
                                var reflaxeExtraParams = Path.join([ceramicRoot, 'git', 'reflaxe', 'extraParams.hxml']);
                                // The reflaxe.CPP repository is used from its
                                // source layout: the target std lives in `std`
                                // and `std/cxx/_std`, which the published
                                // haxelib flattens into `src`. Same class path
                                // set as the upstream test suite.
                                var reflaxeCppStdPath = Path.join([ceramicRoot, 'git', 'reflaxe.CPP', 'std']);
                                var reflaxeCppCoreStdPath = Path.join([ceramicRoot, 'git', 'reflaxe.CPP', 'std/cxx/_std']);
                                var reflaxeCppPath = Path.join([ceramicRoot, 'git', 'reflaxe.CPP', 'src']);
                                var reflaxeCppExtraParams = Path.join([ceramicRoot, 'git', 'reflaxe.CPP', 'extraParams.hxml']);

                                // Transpiling doesn't remove the files it
                                // generated previously: start from a clean
                                // output so that no stale header can be picked
                                // up by the native build
                                if (FileSystem.exists(workletsCppPath)) {
                                    Files.deleteRecursive(workletsCppPath);
                                }

                                final transpileWorkletsStatus = haxeWithChecksAndLogs([
                                    '--class-path', '.',
                                    '--class-path', Path.join([context.plugins.get('clay').path, 'audio/src-cpp']),
                                    '--main', 'Main',
                                    '--class-path', reflaxePath,
                                    reflaxeExtraParams,
                                    '-D', 'reflaxe',
                                    '--class-path', reflaxeCppStdPath,
                                    '--class-path', reflaxeCppCoreStdPath,
                                    '--class-path', reflaxeCppPath,
                                    reflaxeCppExtraParams,
                                    '-D', 'reflaxe.CPP',
                                    // Audio worklets run on the audio thread:
                                    // dynamic typing and reflection have no
                                    // place there, and are reported as errors
                                    // instead of silently costing performance
                                    '--macro', 'cxx.Compiler.setDynamicTypeEnabled(false)',
                                    '-D', 'cpp-output=' + workletsCppPath
                                ], {cwd: filtersHaxePath});

                                if (transpileWorkletsStatus != 0) {
                                    // Worklet buils failed
                                    error('Error when transpiling cpp audio worklets. (status = $transpileWorkletsStatus)');
                                    Sys.exit(transpileWorkletsStatus);
                                }

                            }
                        }
                    }

                    // Save for next-time comparison
                    File.saveContent(prevAudioFiltersJsonPath, Json.stringify(audioFilters));
                }
                else {
                    if (FileSystem.exists(workletsJsFilePath)) {
                        FileSystem.deleteFile(workletsJsFilePath);
                    }
                    if (FileSystem.exists(workletsJsMinifiedFilePath)) {
                        FileSystem.deleteFile(workletsJsMinifiedFilePath);
                    }
                    if (standaloneWorklets && FileSystem.exists(workletsCppPath)) {
                        // Nothing is known about the worklets of this build:
                        // what a previous build transpiled is not compiled in
                        Files.deleteRecursive(workletsCppPath);
                    }
                }

                // The two files compiled with the project by
                // linc_audio_worklets.xml: always there in standalone mode,
                // whether worklets were just transpiled, were transpiled by
                // a previous build, or there is none
                if (standaloneWorklets) {
                    generateStandaloneWorkletsBuildFiles(workletsCppPath);
                }

                // Compile GLSL shaders from Haxe shaders. In cppia mode the
                // project shaders live in the client module and are transpiled
                // after the client compile (see below), so only do the engine
                // shaders here; a monolithic build does everything here.
                if (!cppiaFlag) {
                    transpileShadersFromInfos([Path.join([outTargetPath, 'shade', 'info.json'])]);
                }

                // We can now save last modified list, as build seems ok
                // (in cppia mode this is done after the client compile)
                if (!cppiaFlag && saveLastModifiedListCallback != null) {
                    saveLastModifiedListCallback();
                    saveLastModifiedListCallback = null;
                }
            }
            else {
                // Build failed
                error('Error when running clay $action with target ${target.name}. (status = $status)');
                Sys.exit(status);
            }

            // Strip line markers on a critical file (Renderer.cpp) when targetting cpp
            if (!debug && !context.defines.exists('ceramic_debug_draw') && !context.defines.exists('ceramic_no_strip_markers')) {
                if (target.name == 'ios' || target.name == 'android' || target.name == 'mac' || target.name == 'windows' || target.name == 'linux') {
                    var criticalFilePath = Path.join([outTargetPath, 'cpp', 'src', 'ceramic', 'Renderer.cpp']);
                    if (FileSystem.exists(criticalFilePath)) {
                        var cppContent = File.getContent(criticalFilePath);
                        var newCppContent = stripHxcppLineMarkers(cppContent);
                        if (cppContent != newCppContent) {
                            File.saveContent(criticalFilePath, newCppContent);
                        }
                    }
                }
            }

            runHooks(cwd, args, project.app.hooks, 'end build');
        }
        else if (didSkipCompilation && (action == 'build' || action == 'run')) {
            // Haxe compilation skipped: still make sure previously
            // transpiled shaders are present in the platform assets
            copyTranspiledShadersToPlatformAssets();
        }

        // Cppia split mode: compile the client (project code only) into
        // app.cppia against the host exports, then ship it with the assets
        if (cppiaFlag && status == 0 && (action == 'build' || action == 'run')) {
            var appCppiaPath = Path.join([outTargetPath, 'app.cppia']);
            var mustCompileClient = cppiaHostStale || !skipHaxeCompilation || !FileSystem.exists(appCppiaPath);
            if (mustCompileClient) {
                var clientArgs = ['project-cppia.hxml'];
                if (debug) {
                    clientArgs.push('-debug');
                }
                var haxeServerPort = runningHaxeServerPort();
                if (haxeServerPort != -1) {
                    clientArgs.push('--connect');
                    clientArgs.push('' + haxeServerPort);
                }
                // Collect the project shaders (they live in the client module):
                // written to a separate `shade-cppia/info.json` so it does not
                // clobber the engine shaders info produced by the host compile
                clientArgs.push('--macro');
                clientArgs.push('shade.macros.ShadeMacro.initRegister(' + Json.stringify(Path.join([outTargetPath, 'shade-cppia'])) + ')');
                print('Run haxe compiler (cppia client)');
                status = haxeWithChecksAndLogs(clientArgs, {cwd: outTargetPath});
                if (status != 0) {
                    error('Error when compiling cppia client. (status = $status)');
                    Sys.exit(status);
                }
                if (saveLastModifiedListCallback != null) {
                    saveLastModifiedListCallback();
                    saveLastModifiedListCallback = null;
                }

                // Transpile engine (host) + project (client) shaders together.
                // ShadeMacro.initRegister writes to <targetPath>/shade/info.json,
                // so the client info lives under shade-cppia/shade/. The client
                // compile actually sees both engine and project shaders (it
                // shares the ceramic runtime classpath), but the host info is
                // included too for robustness: dedup by hash handles overlap.
                transpileShadersFromInfos([
                    Path.join([outTargetPath, 'shade', 'info.json']),
                    Path.join([outTargetPath, 'shade-cppia', 'shade', 'info.json'])
                ]);
            }
            else {
                print('Skip cppia client compilation');
            }

            if (cppiaHostStale && cppiaHostHash != null) {
                File.saveContent(cppiaHostHashFile, cppiaHostHash);
            }

            if (FileSystem.exists(appCppiaPath)) {
                var clayBackendToolsForCppia:backend.tools.ClayBackendTools = cast context.backend;
                var cppiaDstAssetsPath:String = clayBackendToolsForCppia.getDstAssetsPath(cwd, target, variant);
                if (cppiaDstAssetsPath != null) {
                    if (!FileSystem.exists(cppiaDstAssetsPath)) {
                        FileSystem.createDirectory(cppiaDstAssetsPath);
                    }
                    Files.copyIfNeeded(appCppiaPath, Path.join([cppiaDstAssetsPath, 'app.cppia']));
                }
            }

            // Shaders may need re-copying even when the host was skipped
            copyTranspiledShadersToPlatformAssets();
        }

        // In cppia mode the native host is compiled once and reused; only
        // rebuild the host C++ when it is actually stale (first build, or the
        // engine / clay / hxcpp / project.hxml changed). A project-only cppia
        // iteration keeps the existing host binary: that reuse is the whole
        // point of the split, so running hxcpp Build.xml every time (a full
        // dependency scan + relink) would defeat the fast-iteration goal.
        var hostBinaryName = debug ? 'Main-debug' : 'Main';
        var skipHostCppCompile = cppiaFlag && !cppiaHostStale
            && FileSystem.exists(Path.join([outTargetPath, 'cpp', hostBinaryName]));
        if (skipHostCppCompile) {
            print('Skip cppia host C++ compilation (up to date)');
        }

        // Compile c++ for Windows
        if (!skipHostCppCompile && target.name == 'windows') {
            cleanCppObjectsIfDefinesChanged(Path.join([outTargetPath, 'cpp']));
            var hxcppArgs = ['run', 'hxcpp', 'Build.xml'];
            if (context.defines.exists('HXCPP_M32')) {
                hxcppArgs.push('-DHXCPP_M32');
            }
            else {
                hxcppArgs.push('-DHXCPP_M64');
            }
            if (debug) {
                hxcppArgs.push('-Ddebug');
            }
            if (!context.colors) {
                hxcppArgs.push('-DHXCPP_NO_COLOR');
            }
            hxcppArgs.push('-DHXCPP_CPP17');

            // Cross-compilation: when building for Windows from Mac/Linux,
            // use the clang-cl + lld-link toolchain with xwin SDK
            var isCrossCompile = Sys.systemName() != 'Windows';
            if (isCrossCompile) {
                var windowsPlugin = context.plugins.get('windows');
                if (windowsPlugin == null) {
                    fail('Windows plugin not found. Make sure the windows plugin is enabled.');
                }
                var hxcppCrossPath = Path.join([windowsPlugin.path, 'resources', 'hxcpp-windows-cross']);
                hxcppArgs.push('-DHXCPP_TARGET_PATHS=' + hxcppCrossPath);
                hxcppArgs.push('-DHXCPP_CUSTOM_TARGET=windows-cross');
                hxcppArgs.push('-DHXCPP_CUSTOM_BINDIR=Windows64');

                // Resolve xwin SDK path
                var xwinDir = Sys.getEnv('XWIN_DIR');
                if (xwinDir == null || xwinDir == '') {
                    var home = Sys.getEnv('HOME');
                    if (home == null) home = Sys.getEnv('USERPROFILE');
                    xwinDir = Path.join([home, '.ceramic', 'xwin']);
                }
                if (!FileSystem.exists(xwinDir) || !FileSystem.exists(Path.join([xwinDir, 'crt']))) {
                    fail('Windows SDK not found at: ' + xwinDir + '\nRun \'ceramic windows cross setup\' to install the Windows SDK, or set the XWIN_DIR environment variable.');
                }
                hxcppArgs.push('-DXWIN_DIR=' + xwinDir);

                // Resolve clang resource directory for builtin headers (SSE intrinsics, etc.)
                var clangResourceDir = command('clang', ['--print-resource-dir'], { mute: true }).stdout;
                if (clangResourceDir != null) {
                    clangResourceDir = clangResourceDir.trim();
                    if (clangResourceDir != '') {
                        hxcppArgs.push('-DCLANG_RESOURCE_DIR=' + clangResourceDir);
                    }
                }

                // Compile icon resource from app.ico if it exists
                var windowsProjectPath = Path.join([cwd, 'project/windows']);
                var appIcoPath = Path.join([windowsProjectPath, 'app.ico']);
                if (FileSystem.exists(appIcoPath)) {
                    var resDir = Path.join([outTargetPath, 'cpp']);
                    var rcPath = Path.join([resDir, 'app.rc']);
                    var resPath = Path.join([resDir, 'app.res']);
                    File.saveContent(rcPath, '1 ICON "' + appIcoPath.replace('\\', '/') + '"\n');
                    print('Compile icon resource');
                    if (command('llvm-rc', ['/foapp.res', 'app.rc'], { cwd: resDir }).status != 0) {
                        print('Warning: Failed to compile icon resource. The executable will have no icon.');
                    } else {
                        hxcppArgs.push('-DWINDOWS_ICON_RES=' + resPath);
                    }
                }

                print('Cross-compile C++ for Windows');
            } else {
                print('Compile C++');
            }

            if (haxelib(hxcppArgs, { cwd: Path.join([outTargetPath, 'cpp']) }).status != 0) {
                fail('Failed to compile C++');
            }
        }

        // Compile c++ for iOS on requested architectures
        if (!skipHostCppCompile && target.name == 'ios') {
            if (archs != null && archs.trim() != '') {
                var compileArgs = ['--archs', archs.trim()];
                if (simulator)
                    compileArgs.push('--simulator');
                runTask('ios compile', compileArgs);
            }
        }

        // Compile c++ for Android on requested architectures
        if (!skipHostCppCompile && target.name == 'android') {
            if (archs != null && archs.trim() != '') {
                runTask('android compile', ['--archs', archs.trim()]);
            }
        }

        // Compile c++ for Mac on requested architectures
        if (!skipHostCppCompile && target.name == 'mac') {
            if (archs == null || archs.trim() == '') {
                #if mac_arm64
                archs = 'arm64';
                #end
                #if mac_x86_64
                archs = 'x86_64';
                #end
            }
            runTask('mac compile', ['--archs', archs.trim()]);
        }

        // Compile c++ for Linux on requested architectures
        if (!skipHostCppCompile && target.name == 'linux') {
            if (archs == null || archs.trim() == '') {
                #if linux_arm64
                archs = 'arm64';
                #end
                #if linux_x86_64
                archs = 'x86_64';
                #end
            }
            runTask('linux compile', ['--archs', archs.trim()]);
        }

        // Hook
        if (action == 'run') {
            runHooks(cwd, args, project.app.hooks, 'begin run');
        }

        var projectDir = Path.join([cwd, 'project', target.name]);

        // Mac
        if ((action == 'run' || action == 'build') && target.name == 'mac') {
            runTask('mac app', action == 'run' ? ['--run'] : []);
            if (action == 'run') {
                runHooks(cwd, args, project.app.hooks, 'end run');
            }
        }
        // Linux
        else if ((action == 'run' || action == 'build') && target.name == 'linux') {
            runTask('linux app', action == 'run' ? ['--run'] : []);
            if (action == 'run') {
                runHooks(cwd, args, project.app.hooks, 'end run');
            }
        }
        // Windows
        else if ((action == 'run' || action == 'build') && target.name == 'windows') {
            runTask('windows app', action == 'run' ? ['--run'] : []);
            if (action == 'run') {
                runHooks(cwd, args, project.app.hooks, 'end run');
            }
        }
        // iOS
        else if (action == 'run' && target.name == 'ios') {
            final runDevice = extractArgFlag(args, 'run-device');
            if (runDevice) {
                runTask('ios run device', []);
            }
            else {
                runTask('ios xcode', ['--open']);
            }
            runHooks(cwd, args, project.app.hooks, 'end run');
        }
        // Android
        else if (action == 'run' && target.name == 'android') {
            final runApk = extractArgFlag(args, 'run-apk');
            final buildApk = extractArgFlag(args, 'build-apk');
            final openProject = extractArgFlag(args, 'open-project');
            var androidStudioArgs = [];
            if (runApk) androidStudioArgs.push('--run-apk');
            if (buildApk) androidStudioArgs.push('--build-apk');
            if (openProject) androidStudioArgs.push('--open-project');
            runTask('android studio', androidStudioArgs);
            runHooks(cwd, args, project.app.hooks, 'end run');
        }
        // Web
        else if ((action == 'run' || action == 'build') && target.name == 'web') {
            // Needs Web plugin
            var task = context.task('web project');
            if (task == null) {
                warning('Cannot run Web project because `ceramic web project` command doesn\'t exist.');
                warning('Did you enable ceramic\'s web plugin?');
            } else {

                // Run with electron runner
                var electronErrors = extractArgFlag(args, 'electron-errors');
                var taskArgs = ['web', 'project', '--variant', context.variant, '--audio-filters'];
                if (action == 'run')
                    taskArgs.push('--run');
                if (debug)
                    taskArgs.push('--debug');
                if (electronErrors) {
                    taskArgs.push('--electron-errors');
                }
                if (didSkipCompilation) {
                    taskArgs.push('--did-skip-compilation');
                }
                if (context.defines.exists('ceramic_web_minify')) {
                    taskArgs.push('--minify');
                }
                if (hotReloadFlag) {
                    taskArgs.push('--hot-reload');
                }
                if (hotReloadPort != null) {
                    taskArgs.push('--hot-reload-port');
                    taskArgs.push(hotReloadPort);
                }
                if (useNativeBridge) {
                    taskArgs.push('--native-bridge');
                }
                // if (watch) taskArgs.push('--watch');
                task.run(cwd, taskArgs);
            }

            if (action == 'run')
                runHooks(cwd, args, project.app.hooks, 'end run');
        } else if (action == 'run') {
            runHooks(cwd, args, project.app.hooks, 'end run');
        }
    }

    /**
     * The files of `runtime/src/ceramic` that the worklets mini project
     * (the extracted worklet classes, compiled on their own for the web or
     * transpiled to C++ for the standalone library) is made of, next to the
     * `backend` classes of `plugins/clay/audio`.
     */
    static final workletRuntimeFiles:Array<String> = [
        'AudioFilterWorklet.hx',
        'AudioFilterBuffer.hx',
        'Float32Array.hx',
        'UInt8Array.hx',
        'macros/AudioFiltersMacro.hx'
    ];

    /**
     * Generates the two files that `linc_audio_worklets.xml` compiles with
     * the project when `ceramic_standalone_audio_worklets` is enabled:
     *
     * - `audio_worklets_all.cpp`: the unity build file including every
     *   source transpiled from the audio worklet haxe code by reflaxe.CPP,
     *   except the C `main` entry point (which must not be part of the
     *   library);
     * - `audio_worklets_glue.cpp`: the C ABI of the library, which is
     *   `lib/audio_worklets.cpp`.
     *
     * A project with no worklet at all has nothing transpiled: the unity
     * file is then empty and the C ABI is `lib/audio_worklets_none.cpp`,
     * which does nothing. The app links the same way, and no filter can
     * reach the library since a filter cannot exist without its worklet.
     */
    function generateStandaloneWorkletsBuildFiles(workletsCppPath:String):Void {

        final generatedFilesJsonPath = Path.join([workletsCppPath, '_GeneratedFiles.json']);
        final hasWorklets = FileSystem.exists(generatedFilesJsonPath);

        if (!FileSystem.exists(workletsCppPath)) {
            FileSystem.createDirectory(workletsCppPath);
        }

        final content = new StringBuf();
        content.add('// Generated by ceramic (clay backend). Single translation unit\n');
        content.add('// gathering all the audio worklet sources transpiled by reflaxe.CPP,\n');
        content.add('// compiled with the project by linc_audio_worklets.xml\n');

        if (hasWorklets) {
            final generatedFiles:{filesGenerated:Array<String>} = Json.parse(File.getContent(generatedFilesJsonPath));

            // Hash of all the generated sources: embedded below so that any
            // change in the included/depended sources changes this file's
            // content, which is what the native build tool actually watches
            // (the includes themselves are invisible to it)
            var sourcesHash = '';
            for (file in generatedFiles.filesGenerated) {
                final filePath = Path.join([workletsCppPath, file]);
                if (FileSystem.exists(filePath)) {
                    sourcesHash = Md5.encode(sourcesHash + Md5.encode(File.getContent(filePath)));
                }
            }

            content.add('// generated sources hash: $sourcesHash\n');
            for (file in generatedFiles.filesGenerated) {
                if (file.endsWith('.cpp') && file != 'src/_main_.cpp') {
                    content.add('#include "$file"\n');
                }
            }
        }
        else {
            content.add('// (this project has no audio worklet)\n');
        }

        final glue = new StringBuf();
        glue.add('// Generated by ceramic (clay backend). The C ABI of the standalone\n');
        glue.add('// audio worklets library, compiled with the project by\n');
        glue.add('// linc_audio_worklets.xml\n');
        if (hasWorklets) {
            glue.add('#include "audio_worklets.cpp"\n');
        }
        else {
            glue.add('// (this project has no audio worklet)\n');
            glue.add('#include "audio_worklets_none.cpp"\n');
        }

        // Only rewrite the files when their content changes, to avoid
        // needless native rebuilds
        saveContentIfChanged(Path.join([workletsCppPath, 'audio_worklets_all.cpp']), content.toString());
        saveContentIfChanged(Path.join([workletsCppPath, 'audio_worklets_glue.cpp']), glue.toString());

    }

    function saveContentIfChanged(filePath:String, content:String):Void {

        if (!FileSystem.exists(filePath) || File.getContent(filePath) != content) {
            File.saveContent(filePath, content);
        }

    }

} // Setup

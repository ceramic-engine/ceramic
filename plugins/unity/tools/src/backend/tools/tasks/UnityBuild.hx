package backend.tools.tasks;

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

class UnityBuild extends tools.Task {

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

        var hxmlProjectPath = target.outPath('unity', cwd, context.debug, variant);

        // Load project file
        var project = new tools.Project();
        var projectPath = Path.join([cwd, 'ceramic.yml']);
        project.loadAppFile(projectPath);

        // Ensure hxml project exist
        if (!FileSystem.exists(hxmlProjectPath)) {
            fail('Missing hxml/unity project file. Did you setup this target?');
        }

        var action = null;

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
            runHooks(cwd, args, project.app.hooks, 'begin clean');

            // Remove generated assets on this target if cleaning
            //
            var targetAssetsPath = Path.join([hxmlProjectPath, 'assets']);
            if (FileSystem.exists(targetAssetsPath)) {
                print('Remove generated assets.');
                tools.Files.deleteRecursive(targetAssetsPath);
            }
        }
        else if (action == 'build' || action == 'run') {
            runHooks(cwd, args, project.app.hooks, 'begin build');
        }

        // Build
        //
        var cmdArgs = ['build.hxml'];
        var debug = extractArgFlag(args, 'debug');
        if (debug) cmdArgs.push('-debug');

        // Only generate C# files. No DLL compilation
        cmdArgs.push('-D');
        cmdArgs.push('no-compilation');

        // Detect if a haxe compilation server is running
        var haxeServerPort = runningHaxeServerPort();
        if (haxeServerPort != -1) {
            cmdArgs.push('--connect');
            cmdArgs.push('' + haxeServerPort);
            cmdArgs.push('-D');
            cmdArgs.push('haxe_server=$haxeServerPort');
        }

        // Haxe shaders detection
        cmdArgs.push('--macro');
        cmdArgs.push('shade.macros.ShadeMacro.initRegister(' + Json.stringify(hxmlProjectPath) + ')');

        // Audio filters: the worklets of the app are listed, to be compiled
        // on their own to Burst C# (see buildAudioWorklets)
        cmdArgs.push('-D');
        cmdArgs.push('ceramic_audio_filters_collect_info');
        cmdArgs.push('--macro');
        cmdArgs.push('ceramic.macros.AudioFiltersMacro.init()');

        if (haxeServerPort != -1) {
            print('Run haxe compiler (server on port $haxeServerPort)');
        }
        else {
            print('Run haxe compiler');
        }

        var status = 0;

        status = haxeWithChecksAndLogs(cmdArgs, {cwd: hxmlProjectPath});

        if (status != 0) {
            fail('Error when running unity $action.');
        }
        else {
            if (action == 'run' || action == 'build') {
                // Compile Unity shaders from Haxe shaders
                final shadersJsonPath = Path.join([hxmlProjectPath, 'shade', 'info.json']);
                final prevShadersJsonPath = Path.join([hxmlProjectPath, 'shade', 'prev-info.json']);

                if (FileSystem.exists(shadersJsonPath)) {
                    var shaders:Dynamic = Json.parse(File.getContent(shadersJsonPath));

                    // Shader output depends on the shade transpiler (and reflaxe) sources as well:
                    // include their hash in the comparison so that transpiler changes
                    // invalidate previously generated shaders.
                    Reflect.setField(shaders, 'transpiler', Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'shade', 'src'])) + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'reflaxe', 'src'])));

                    // Read previous shade/info.json for comparison
                    var prevShaders:Dynamic = null;
                    if (FileSystem.exists(prevShadersJsonPath)) {
                        prevShaders = Json.parse(File.getContent(prevShadersJsonPath));
                    }

                    if (shaders != null && shaders.shaders != null) {
                        final shaderReferences:Array<{
                            pack:Array<String>,
                            name:String,
                            filePath:String,
                            hash:String
                        }> = shaders.shaders;

                        if (shaderReferences.length > 0) {
                            // Check if shaders changed (skip if identical)
                            var shouldSkipShaderCompilation = false;
                            if (prevShaders != null && Equal.equal(prevShaders, shaders, true)) {
                                shouldSkipShaderCompilation = true;
                            }

                            // Build shade task arguments for Unity target
                            var unityOutputPath = Path.join([hxmlProjectPath, 'shade', 'unity']);

                            if (!shouldSkipShaderCompilation) {
                                // Collect unique shader files (by hash to avoid duplicates)
                                var uniqueShaders:Map<String, String> = new Map();
                                for (ref in shaderReferences) {
                                    if (!uniqueShaders.exists(ref.hash)) {
                                        uniqueShaders.set(ref.hash, ref.filePath);
                                    }
                                }

                                // Delete existing unity shader folder if any
                                if (FileSystem.exists(unityOutputPath)) {
                                    Files.deleteRecursive(unityOutputPath);
                                }

                                // Build args for shade task
                                var shadeArgs:Array<String> = [];
                                for (filePath in uniqueShaders) {
                                    shadeArgs.push('--in');
                                    shadeArgs.push(filePath);
                                }
                                shadeArgs.push('--target');
                                shadeArgs.push('unity');
                                shadeArgs.push('--out');
                                shadeArgs.push(unityOutputPath);

                                // Run shade task
                                print('Transpile shaders to Unity ShaderLab');
                                runTask('shade', shadeArgs);

                                // Instanced variants: shader sources that opt in
                                // (they contain `#if shade_instanced` blocks) are
                                // transpiled a second time with the define; outputs
                                // get the `_inst` suffix and land in the same folder.
                                var instArgs:Array<String> = [];
                                for (filePath in uniqueShaders) {
                                    if (File.getContent(filePath).indexOf('shade_instanced') != -1) {
                                        instArgs.push('--in');
                                        instArgs.push(filePath);
                                    }
                                }
                                if (instArgs.length > 0) {
                                    instArgs.push('--target');
                                    instArgs.push('unity');
                                    instArgs.push('--out');
                                    instArgs.push(unityOutputPath);
                                    instArgs.push('--hxml');
                                    instArgs.push('-D shade_instanced');
                                    print('Transpile instanced shader variants to Unity ShaderLab');
                                    runTask('shade', instArgs);
                                }

                                // Save current info (including transpiler hash) for next comparison
                                File.saveContent(prevShadersJsonPath, Json.stringify(shaders, null, '    '));
                            }

                            // Copy shaders to Unity project
                            // This must happen even when skipping compilation, as assets may have been cleaned
                            copyGeneratedShadersToUnity(cwd, unityOutputPath, project);
                        }
                    }
                }

                buildAudioWorklets(cwd, hxmlProjectPath, project);

                runHooks(cwd, args, project.app.hooks, 'end build');
            }
            else if (action == 'clean') {
                runHooks(cwd, args, project.app.hooks, 'end clean');
            }
        }

        if (action == 'run') {
            runHooks(cwd, args, project.app.hooks, 'begin run');
        }

        // Update unity project
        runTask('unity project', action == 'run' ? ['--run'] : []);

    }

    /**
     * The audio of the app in the Unity project (`Assets/CeramicAudio`):
     *
     * - the audio engine and the glue of the worklets, C# written for Burst,
     *   copied from the plugin at every build so that an existing project
     *   follows the plugin;
     * - the audio filter worklets of the app, extracted from it and compiled
     *   on their own to Burst C# by Reflaxe/Burst (`Generated/`);
     * - the number of each worklet class, for the managed side.
     *
     * Nothing managed runs on the audio thread: the engine and the worklets
     * are unmanaged code compiled by Burst.
     */
    function buildAudioWorklets(cwd:String, hxmlProjectPath:String, project:tools.Project):Void {

        final unityProjectPath = tools.UnityProject.resolveUnityProjectPath(cwd, project);
        final audioAssetsPath = Path.join([unityProjectPath, 'Assets', 'CeramicAudio']);
        final generatedPath = Path.join([audioAssetsPath, 'Generated']);
        final pluginAudioPath = Path.join([context.plugins.get('unity').path, 'audio']);

        // Engine and glue
        final enginePath = Path.join([pluginAudioPath, 'cs']);
        if (FileSystem.exists(enginePath)) {
            for (file in FileSystem.readDirectory(enginePath)) {
                if (file.endsWith('.cs') || file.endsWith('.asmdef') || file.endsWith('.meta')) {
                    Files.copyIfNeeded(Path.join([enginePath, file]), Path.join([audioAssetsPath, file]));
                }
            }
        }

        // What the audio of previous versions left in a project made from the template
        for (file in ['MiniLoud.cs', 'MiniLoudUnity.cs', 'CeramicAudioMaster.cs']) {
            for (suffix in ['', '.meta']) {
                final stale = Path.join([unityProjectPath, 'Assets', file + suffix]);
                if (FileSystem.exists(stale)) {
                    FileSystem.deleteFile(stale);
                }
            }
        }

        // Worklets
        final audioFiltersJsonPath = Path.join([hxmlProjectPath, 'audio-filters', 'info.json']);
        final prevAudioFiltersJsonPath = Path.join([hxmlProjectPath, 'audio-filters', 'prev-info.json']);

        var audioFilters:Dynamic = null;
        if (FileSystem.exists(audioFiltersJsonPath)) {
            audioFilters = Json.parse(File.getContent(audioFiltersJsonPath));
        }
        if (audioFilters == null) {
            audioFilters = { filters: [], worklets: [] };
        }

        // The output also depends on the transpiler, on the backend the
        // worklets are compiled with and on the runtime files copied next
        // to them: changing one of these compiles the worklets again
        var inputsHash = Files.hashDirectory(Path.join([pluginAudioPath, 'src-burst']))
            + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'reflaxe', 'src']))
            + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'reflaxe.Burst', 'src']))
            + '-' + Files.hashDirectory(Path.join([context.ceramicRootPath, 'git', 'reflaxe.Burst', 'std']));
        for (runtimeFile in tools.AudioWorkletsExtract.runtimeFiles) {
            inputsHash += '-' + Md5.encode(File.getContent(tools.AudioWorkletsExtract.runtimeFilePath(runtimeFile, context.ceramicRuntimePath)));
        }
        Reflect.setField(audioFilters, 'burst', inputsHash);

        var prevAudioFilters:Dynamic = null;
        if (FileSystem.exists(prevAudioFiltersJsonPath)) {
            prevAudioFilters = Json.parse(File.getContent(prevAudioFiltersJsonPath));
        }

        final typesPath = Path.join([audioAssetsPath, 'CeramicAudioWorkletTypes.cs']);

        final upToDate = prevAudioFilters != null
            && Equal.equal(prevAudioFilters, audioFilters, true)
            && FileSystem.exists(Path.join([generatedPath, '_GeneratedFiles.json']))
            && FileSystem.exists(typesPath);

        if (upToDate) return;

        print('Transpile audio worklets to Burst C#');

        final filtersHaxePath = Path.join([hxmlProjectPath, 'audio-filters', 'haxe']);
        final workletIncludes = tools.AudioWorkletsExtract.writeWorklets(audioFilters.worklets, filtersHaxePath);
        // (always: the engine is compiled with the factory and the base
        // class of the worklets, even when the app has no worklet)
        tools.AudioWorkletsExtract.writeRuntimeAndMain(workletIncludes, filtersHaxePath, context.ceramicRuntimePath);

        final ceramicRoot = context.ceramicRootPath;
        final status = haxeWithChecksAndLogs([
            '--class-path', '.',
            '--class-path', Path.join([pluginAudioPath, 'src-burst']),
            '--class-path', Path.join([ceramicRoot, 'git', 'reflaxe', 'src']),
            Path.join([ceramicRoot, 'git', 'reflaxe', 'extraParams.hxml']),
            '-D', 'reflaxe',
            '--class-path', Path.join([ceramicRoot, 'git', 'reflaxe.Burst', 'std']),
            '--class-path', Path.join([ceramicRoot, 'git', 'reflaxe.Burst', 'std', 'burst', '_std']),
            '--class-path', Path.join([ceramicRoot, 'git', 'reflaxe.Burst', 'src']),
            Path.join([ceramicRoot, 'git', 'reflaxe.Burst', 'extraParams.hxml']),
            '-D', 'burst-namespace=CeramicAudio.Worklets',
            '-D', 'burst-output=' + generatedPath,
            'Main'
        ], {cwd: filtersHaxePath});

        if (status != 0) {
            fail('Error when transpiling audio worklets to Burst C#. (status = $status)');
        }

        // The number of each worklet class, for the managed side
        var cases = '';
        for (i in 0...workletIncludes.length) {
            cases += '            case "' + workletIncludes[i] + '": return ' + i + ';\n';
        }
        final typesContent = '// Generated by the unity build of ceramic. Do not edit.
public static class CeramicAudioWorkletTypes
{
    /// <summary>
    /// The number of a worklet class of the app, from its haxe name, or -1.
    /// </summary>
    public static int IdOf(string className)
    {
        switch (className)
        {
' + cases + '        }
        return -1;
    }
}
';
        if (!FileSystem.exists(typesPath) || File.getContent(typesPath) != typesContent) {
            File.saveContent(typesPath, typesContent);
        }

        File.saveContent(prevAudioFiltersJsonPath, Json.stringify(audioFilters));

    }

    /**
     * Copies generated Unity ShaderLab files to the Unity project assets folder.
     * @param cwd Current working directory
     * @param sourcePath Path to generated shader files
     * @param project Ceramic project configuration
     */
    function copyGeneratedShadersToUnity(cwd:String, sourcePath:String, project:tools.Project):Void {
        if (!FileSystem.exists(sourcePath)) return;

        // Unity shaders go to same assets folder as other ceramic assets
        // (in the Unity project configured with `unity.project`, if any)
        var dstAssetsPath = Path.join([tools.UnityProject.resolveUnityProjectPath(cwd, project), 'Assets', 'Ceramic', 'Resources', 'assets']);

        // Ensure assets directory exists
        if (!FileSystem.exists(dstAssetsPath)) {
            FileSystem.createDirectory(dstAssetsPath);
        }

        // Copy all .shader files
        for (file in FileSystem.readDirectory(sourcePath)) {
            if (file.endsWith('.shader')) {
                File.copy(
                    Path.join([sourcePath, file]),
                    Path.join([dstAssetsPath, file])
                );
            }
        }
    }

}

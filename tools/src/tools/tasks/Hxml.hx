package tools.tasks;

import haxe.Json;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import tools.Helpers.*;

using StringTools;

class Hxml extends tools.Task {

    /**
     * Packages left out of the type suggestions of the completion hxml: the rendering
     * layer, the backend and its spec, and the native bindings they are built on.
     */
    static final COMPLETION_EXCLUDED_PACKAGES:Array<String> = [
        'clay', 'backend', 'spec',
        'opengl', 'glew', 'sdl', 'ogg', 'stb', 'soloud', 'timestamp', 'dialogs'
    ];

    override public function info(cwd:String):String {

        if (context.backend == null) {
            return "Print hxml data (uses --from-hxml param).";
        }
        else {
            return "Print hxml data using " + context.backend.name + " backend and the given target.";
        }

    }

    override function run(cwd:String, args:Array<String>):Void {

        var rawHxml:String;
        var hxmlOriginalCwd:String;
        var fromHxml = extractArgValue(args, 'from-hxml');
        var output = extractArgValue(args, 'output');

        var contextMuted = context.muted;
        if (output == null) {
            context.muted = true;
        }

        if (fromHxml != null) {
            // Got a source hxml to use.
            // Simply compare cwd with this source's directory
            // and convert relative paths as needed
            if (!Path.isAbsolute(fromHxml)) {
                fromHxml = Path.join([cwd, fromHxml]);
            }
            rawHxml = File.getContent(fromHxml);
            hxmlOriginalCwd = Path.directory(fromHxml);
        }
        else {

            // Get HXML from ceramic project
            var project = ensureCeramicProject(cwd, args, App);

            var availableTargets = context.backend.getBuildTargets();
            var targetName = getTargetName(args, availableTargets);

            if (targetName == null) {
                fail('You must specify a target to get hxml from.');
            }

            // Find target from name
            //
            var target = null;
            for (aTarget in availableTargets) {

                if (aTarget.name == targetName) {
                    target = aTarget;
                    break;
                }

            }

            if (target == null) {
                fail('Unknown target: $targetName');
            }

            // Add target define
            if (!context.defines.exists(target.name)) {
                context.defines.set(target.name, '');
            }

            // Update setup, if needed
            if (extractArgFlag(args, 'setup', true)) {
                ensureGeneratedFiles(cwd, project);
                context.backend.runSetup(cwd, ['setup', target.name, '--update-project'], target, context.variant, true);
            }

            // Get and run backend's setup task
            rawHxml = context.backend.getHxml(cwd, args, target, context.variant);
            hxmlOriginalCwd = context.backend.getHxmlCwd(cwd, args, target, context.variant);

            // Check hxml validity
            if (rawHxml == null) {
                fail('Failed to get hxml for ${target.name}. Did you run setup on this target?');
            }

            // Add completion flags
            rawHxml += "\n" + '-D completion -D no_inline';

            // Keep the packages that are internals of the framework out of the suggestions made
            // while typing a type name: `Texture` should offer `ceramic.Texture`, not the one of the
            // rendering layer. A type of these packages still completes, hovers and resolves once
            // it is imported or written with its package. A project that defines
            // `toplevel-completion-exclude` itself keeps its own list.
            if (rawHxml.indexOf('toplevel-completion-exclude=') == -1) {
                rawHxml += "\n" + '-D toplevel-completion-exclude=' + COMPLETION_EXCLUDED_PACKAGES.join(',');
            }

            // While a file is being edited, let the compilation server type that file again alone, and
            // keep the modules that depend on it for as long as what the file shows to them (its types,
            // its fields and their types) stays the same. A compiler that does not know this define
            // ignores it. A project that wants every dependent typed again at each change can add
            // `-D display-keep-dependents-off` to its own hxml.
            if (rawHxml.indexOf('display-keep-dependents') == -1) {
                rawHxml += "\n" + '-D display-keep-dependents';
            }

            // Add some completion cache optims
            //
            var pathFilters = [];
            var ceramicSrcContentPath = Path.join([context.ceramicRuntimePath, 'src/ceramic']);
            for (name in FileSystem.readDirectory(ceramicSrcContentPath)) {
                if (!FileSystem.isDirectory(Path.join([ceramicSrcContentPath, name]))) {
                    if (name.endsWith('.hx')) {
                        var className = name.substr(0, name.length - 3);
                        if (className != 'Assets') {
                            pathFilters.push('ceramic.' + className);
                        }
                    }
                }
            }

            // Let plugins extend completion HXML
            for (plugin in context.plugins) {
                if (plugin.instance?.extendCompletionHxml != null) {

                    var prevBackend = context.backend;
                    context.backend = plugin.instance.backend;

                    plugin.instance.extendCompletionHxml(rawHxml);

                    context.backend = prevBackend;
                }
            }
        }

        // Make every hxml paths absolute (to simplify IDE integration)
        //
        var hxmlData = tools.Hxml.parse(rawHxml);

        var hxmlTargetCwd = cwd;

        if (output != null) {

            if (!Path.isAbsolute(output)) {
                output = Path.join([cwd, output]);
            }
            var outputDir = Path.directory(output);
            if (!FileSystem.exists(outputDir)) {
                FileSystem.createDirectory(outputDir);
            }

            // Ensure hxml is relative to output (if output dir != cwd dir)
            if (Path.normalize(outputDir) != Path.normalize(hxmlTargetCwd)) {
                hxmlTargetCwd = outputDir;
            }
        }

        //var finalHxml = tools.Hxml.formatAndChangeRelativeDir(hxmlData, hxmlOriginalCwd, hxmlTargetCwd).join(" ").replace(" \n ", "\n").trim();

        var finalHxml = tools.Hxml.formatAndChangeRelativeDir(hxmlData, hxmlOriginalCwd, hxmlOriginalCwd).join(" ").replace(" \n ", "\n").trim();
        finalHxml = '--cwd ' + hxmlOriginalCwd + '\n' + finalHxml;

        if (output != null) {

            // Compare with existing
            var prevHxml = null;
            if (FileSystem.exists(output)) {
                prevHxml = File.getContent(output);
            }

            // Save result if changed
            if (finalHxml != prevHxml) {
                File.saveContent(output, finalHxml.rtrim() + "\n");
            }
        }
        else {
            // Print result
            context.muted = false;
            print(finalHxml.rtrim());
            context.muted = contextMuted;
        }

    }

}

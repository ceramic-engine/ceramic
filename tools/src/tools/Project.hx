package tools;

import haxe.Json;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import tools.Helpers.*;

using StringTools;

enum PluginKind {
    Runtime;
    Tools;
    Editor;
}

enum ProjectKind {
    App;
    Plugin(kinds:Array<PluginKind>);
}

typedef ProjectFormat = {
    @:optional var name:String;
    @:optional var displayName:String;
    @:optional var author:String;
    @:optional var version:String;
}

typedef ProjectApp = {
    > ProjectFormat,
}

typedef ProjectPlugin = {
    > ProjectFormat,
}

class Project {

    /** A list of haxe libraryes required to make ceramic runtime work */
    public static var runtimeLibraries:Array<Dynamic> = [
        'format',
        'bind',
        'clipper',
        'tracker',
        'hsluv',
        'bin-packing'
    ];

/// Properties

    public var app:Dynamic<Dynamic>;

    public var plugin:Dynamic<Dynamic>;

/// Lifecycle

    public function new():Void {

    }

    public function getKind(path:String):ProjectKind {

        if (app != null) return App;
        if (plugin != null) return Plugin([]);

        if (!FileSystem.exists(path)) {
            fail('There is no app project file at path: $path');
        }

        if (FileSystem.isDirectory(path)) {
            fail('A directory is not a valid ceramic project path at: $path');
        }

        var data:String = null;
        try {
            data = File.getContent(path).replace('{plugin:cwd}', context.cwd).replace('{cwd}', context.cwd);
        }
        catch (e:Dynamic) {
            fail('Unable to read project at path $path: $e');
        }

        // Parse YAML
        //
        try {
            var parsed:Dynamic = Yaml.parse(data);

            if (parsed.app == null) {
                if (parsed.plugin != null) {
                    return Plugin([]);
                } else {
                    return null;
                }
            } else {
                return App;
            }

            app = parsed.app;
        }
        catch (e:Dynamic) {
            fail("Error when parsing project YAML: " + e);
        }

        fail('Unable to retrieve project kind.');
        return null;

    }

    public function loadAppFile(path:String):Void {

        if (!FileSystem.exists(path)) {
            fail('There is no app project file at path: $path');
        }

        if (FileSystem.isDirectory(path)) {
            fail('A directory is not a valid app project path at: $path');
        }

        var data:String = null;
        try {
            data = File.getContent(path).replace('{plugin:cwd}', context.cwd).replace('{cwd}', context.cwd);
        }
        catch (e:Dynamic) {
            fail('Unable to read project at path $path: $e');
        }

        app = ProjectLoader.loadAppConfig(data, context.defines, context.plugins);

        // Add path
        app.path = Path.isAbsolute(path) ? path : Path.normalize(Path.join([context.cwd, path]));

        // Extend app config from tools plugin code
        if (context.plugins != null) {
            for (plugin in context.plugins) {
                if (plugin.instance?.extendProject != null) {

                    var prevPlugin = context.plugin;
                    context.plugin = plugin;

                    plugin.instance.extendProject(this);

                    context.plugin = prevPlugin;
                }
            }
        }

        if (app.hxml == null) app.hxml = '';

        // A project with schema files gets its generated types registered at startup
        if (SchemaFiles.hasSchema(Path.directory(app.path), this)) {
            app.hxml += "\n" + "-D ceramic_schema";
        }

        var appInfo:Dynamic = {};
        if (Reflect.field(app, 'package') != null)
            Reflect.setField(appInfo, 'package', Reflect.field(appInfo, 'package'));
        if (app.name != null)
            appInfo.name = app.name;
        if (app.displayName != null)
            appInfo.displayName = app.displayName;
        if (app.author != null)
            appInfo.author = app.author;
        if (app.version != null)
            appInfo.version = app.version;
        if (app.collections != null)
            appInfo.collections = app.collections;

        app.hxml += "\n" + "-D app_info=" + Json.stringify(Json.stringify(appInfo));
        app.hxml += "\n" + "--macro ceramic.macros.MacroCache.init()";
        app.hxml += "\n" + "--macro ceramic.macros.PluginsMacro.addPluginsUsing()";

        app.hxml += '\n' + '-D tracker_ceramic';
        app.hxml += '\n' + '-D tracker_no_default_backend';
        app.hxml += '\n' + '-D tracker_custom_entity=ceramic.Entity';
        app.hxml += '\n' + '-D tracker_custom_component=ceramic.Component';
        app.hxml += '\n' + '-D tracker_custom_array_pool=ceramic.ArrayPool';
        app.hxml += '\n' + '-D tracker_custom_backend=ceramic.TrackerBackend';
        app.hxml += '\n' + '-D tracker_custom_reusable_array=ceramic.ReusableArray';
        // app.hxml += '\n' + '--macro tracker.macros.TrackerMacro.setEntity("ceramic.Entity")';
        // app.hxml += '\n' + '--macro tracker.macros.TrackerMacro.setComponent("ceramic.Component")';
        // app.hxml += '\n' + '--macro tracker.macros.TrackerMacro.setBackend("ceramic.TrackerBackend")';
        // app.hxml += '\n' + '--macro tracker.macros.TrackerMacro.setArrayPool("ceramic.ArrayPool")';
        // app.hxml += '\n' + '--macro tracker.macros.TrackerMacro.setReusableArray("ceramic.ReusableArray")';

        if (context.defines.exists('android')) {
            app.hxml += "\n" + "-D NO_PRECOMPILED_HEADERS";
        }

    }

    public function loadPluginFile(path:String):Void {

        if (!FileSystem.exists(path)) {
            fail('There is no plugin project file at path: $path');
        }

        if (FileSystem.isDirectory(path)) {
            fail('A directory is not a valid plugin project path at: $path');
        }

        var data:String = null;
        try {
            data = File.getContent(path)
                .replace('{plugin:cwd}', Path.directory(path))
                .replace('{cwd}', context.cwd)
            ;
        }
        catch (e:Dynamic) {
            fail('Unable to read project at path $path: $e');
        }

        plugin = ProjectLoader.loadPluginConfig(data, context.defines);

        // Add path
        plugin.path = Path.isAbsolute(path) ? path : Path.normalize(Path.join([context.cwd, path]));

    }

/// Utilities

    public function sharedHxml():Array<String> {

        if (app != null) {

            return [
                // Needed to workaround some edge case on type resolution in StateMachineMacro
                // in case the state machine is created inside a `components` package.
                '--remap components_:components'
            ];

        }

        return [];

    }

}

/** Parsing/loading code to read ceramic project format. */
class ProjectLoader {

    static var RE_ALNUM_CHAR = ~/^[a-zA-Z0-9_]$/g;

    static var RE_IDENTIFIER = ~/^[a-zA-Z_][a-zA-Z0-9_]*$/g;

    public static function loadAppConfig(
        input:String,
        defines:Map<String,String>,
        plugins:Map<String, tools.spec.ToolsPlugin>
    ):Dynamic<Dynamic> {

        var app:Dynamic<Dynamic> = null;

        // Parse YAML
        //
        try {
            var parsed:Dynamic = Yaml.parse(input);

            if (parsed.app == null) {
                if (parsed.plugin != null) {
                    fail('This project is not a ceramic app project. Is it a plugin project?');
                } else {
                    fail('This project is not a ceramic app project.');
                }
            }

            app = parsed.app;
        }
        catch (e:Dynamic) {
            fail("Error when parsing project YAML: " + e);
        }

        try {

            // Update defines from app
            //
            /*var newDefines = new Map<String,String>();
            for (key in defines.keys()) {
                newDefines.set(key, defines.get(key));
            }
            defines = newDefines;*/

            // Defines (before evaluating conditions)
            if (app.defines != null) {
                if (Std.isOfType(app.defines, Array)) {
                    var appDefinesList:Array<Dynamic> = app.defines;
                    app.defines = {};
                    for (item in appDefinesList) {
                        if (Std.isOfType(item, String) || Std.isOfType(item, Bool) || Std.isOfType(item, Float) || Std.isOfType(item, Int)) {
                            Reflect.setField(app.defines, item, true);
                        } else {
                            for (key in Reflect.fields(item)) {
                                Reflect.setField(app.defines, key, Reflect.field(item, key));
                            }
                        }
                    }
                }
                for (key in Reflect.fields(app.defines)) {
                    if (!defines.exists(key)) {
                        var val:Dynamic = Reflect.field(app.defines, key);
                        defines.set(key, val == true ? '' : '' + val);
                    }
                }
            }
            else {
                app.defines = {};
            }

            // Extract enabled plugins
            var enabledPlugins = extractEnabledPlugins(app, defines, plugins);

            // Create `plugin_{plugin}` define from every plugin entry explicitly put in project file
            if (enabledPlugins != null && enabledPlugins.length > 0) {
                for (pluginName in enabledPlugins) {
                    var key = 'plugin_' + pluginName;
                    if (!defines.exists(key)) {
                        defines.set(key, '');
                    }
                }
            }

            // Add plugin runtime extra config
            var pluginI = 0;
            if (plugins != null) {
                for (plugin in plugins) {
                    if (plugin.runtime != null) {
                        Reflect.setField(
                            app,
                            'if true || plugin_runtime_' + (pluginI++), // Just a unique condition that is always true, to work with merging system
                            Json.parse(Json.stringify(plugin.runtime).replace('{plugin:cwd}', plugin.path).replace('{cwd}', context.cwd)) // Copy to prevent plugin to be modified, and perform some replaces
                        );
                    }
                }
            }

            inline function ensureDefaultConfig() {
                // Add additional/default config
                if (app.generated == null) {
                    app.generated = [];
                }
                if (app.libs == null) {
                    app.libs = [];
                }
                if (app.paths == null) {
                    app.paths = [];
                }
                if (app.hooks == null) {
                    app.hooks = [];
                }
            }

            ensureDefaultConfig();

            // Evaluate conditionals
            evaluateConditionals(app, defines, true);

            ensureDefaultConfig();

            // Add required libs
            for (item in Project.runtimeLibraries) {
                if (Std.isOfType(item, String)) {
                    app.libs.push(item);
                }
                else {
                    var libName:String = null;
                    var libVersion:String = null;
                    for (key in Reflect.fields(item)) {
                        libName = key;
                        libVersion = Reflect.field(item, key);
                        break;
                    }
                    if (libVersion != null && libVersion.startsWith('git:')) {
                        app.libs.push(libName);
                    }
                    else {
                        app.libs.push(item);
                    }
                }
            }

            // `gen/` is generated by the build itself (asset name classes, plugin
            // templates, bind hooks), so it may not exist yet when the project is
            // loaded: always declare the class path instead of depending on what is
            // currently on disk, otherwise a first build without `gen/` writes an hxml
            // that lacks it and fails, while the second one succeeds.
            var paths:Array<String> = app.paths;
            if (paths.indexOf('gen') == -1) {
                paths.push('gen');
            }

            if (app.icon == null) {
                app.icon = 'resources/AppIcon.png';
            }
            if (app.iconFlat == null) {
                app.iconFlat = 'resources/AppIcon-flat.png';
            }
            if (app.screen == null) app.screen = {};
            if (app.screen.width == null) {
                app.screen.width = 320;
                app.screen.height = 568;
            }
            if (app.screen.orientation == null) {
                if (app.screen.width > app.screen.height) {
                    app.screen.orientation = 'landscape';
                } else {
                    app.screen.orientation = 'portrait';
                }
            }
            app.lowercaseName = app.name.toLowerCase();

            if (Reflect.hasField(app, 'package')) {
                app.packagePath = (''+Reflect.field(app, 'package')).replace('.', '/');
            }

            // Defines (after evaluating conditions)
            if (app.defines != null) {
                for (key in Reflect.fields(app.defines)) {
                    if (!defines.exists(key)) {
                        var val:Dynamic = Reflect.field(app.defines, key);
                        defines.set(key, val == true ? '' : '' + val);
                    }
                }
            }
            // Benchmark and profiling builds: `ceramic_no_hxcpp_checks` drops
            // the hxcpp pointer checks, safe mode and stack bookkeeping that
            // the tools add for crash dumps (see Helpers.extractDefines)
            if (defines.exists('ceramic_no_hxcpp_checks')) {
                defines.remove('HXCPP_CHECK_POINTER');
                defines.remove('safeMode');
                defines.remove('HXCPP_STACK_LINE');
                defines.remove('HXCPP_STACK_TRACE');
            }
            app.defines = {};
            for (key in defines.keys()) {
                var val = defines.get(key);
                Reflect.setField(app.defines, key, val == null || val.trim() == '' ? true : val.trim());
            }
        }
        catch (e:Dynamic) {
            fail("Error when processing app project content: " + e);
        }

        return app;

    }

    public static function loadPluginConfig(input:String, defines:Map<String,String>):Dynamic<Dynamic> {

        var plugin:Dynamic<Dynamic> = null;

        // Parse YAML
        //
        try {
            var parsed:Dynamic = Yaml.parse(input);

            if (parsed.plugin == null) {
                if (parsed.app != null) {
                    fail('This project is not a ceramic plugin project. Is it an app project?');
                } else {
                    fail('This project is not a ceramic plugin project.');
                }
            }

            plugin = parsed.plugin;
        }
        catch (e:Dynamic) {
            fail("Error when parsing project YAML: " + e);
        }

        // Remove runtime key if any
        if (plugin.runtime != null) {
            Reflect.deleteField(plugin, 'runtime');
        }

        try {

            // Update defines from app
            //
            /*var newDefines = new Map<String,String>();
            for (key in defines.keys()) {
                newDefines.set(key, defines.get(key));
            }
            defines = newDefines;*/

            // Defines (before evaluating conditions)
            if (plugin.defines != null) {
                if (Std.isOfType(plugin.defines, Array)) {
                    var pluginDefinesList:Array<Dynamic> = plugin.defines;
                    plugin.defines = {};
                    for (item in pluginDefinesList) {
                        if (Std.isOfType(item, String) || Std.isOfType(item, Bool) || Std.isOfType(item, Float) || Std.isOfType(item, Int)) {
                            Reflect.setField(plugin.defines, item, true);
                        } else {
                            for (key in Reflect.fields(item)) {
                                Reflect.setField(plugin.defines, key, Reflect.field(item, key));
                            }
                        }
                    }
                }
                for (key in Reflect.fields(plugin.defines)) {
                    if (!defines.exists(key)) {
                        var val:Dynamic = Reflect.field(plugin.defines, key);
                        defines.set(key, val == true ? '' : '' + val);
                    }
                }
            }

            // Evaluate conditionals
            evaluateConditionals(plugin, defines, true);

            // Add additional/default config
            if (plugin.libs == null) {
                plugin.libs = [];
            }
            if (plugin.paths == null) {
                plugin.paths = [];
            }

            plugin.lowercaseName = plugin.name.toLowerCase();

            // Defines (after evaluating conditions)
            if (plugin.defines != null) {
                for (key in Reflect.fields(plugin.defines)) {
                    if (!defines.exists(key)) {
                        var val:Dynamic = Reflect.field(plugin.defines, key);
                        defines.set(key, val == true ? '' : '' + val);
                    }
                }
            } else {
                plugin.defines = {};
            }
            for (key in defines.keys()) {
                var val = defines.get(key);
                Reflect.setField(plugin.defines, key, val == null || val.trim() == '' ? true : val.trim());
            }
        }
        catch (e:Dynamic) {
            fail("Error when processing plugin project content: " + e);
        }

        return plugin;

    }

/// Internal

    static function extractEnabledPlugins(data:Dynamic, defines:Map<String,String>, plugins:Map<String, tools.spec.ToolsPlugin>):Array<String> {

        var result = [];
        data = Json.parse(Json.stringify(data));
        defines = defines.copy();

        evaluateConditionals(data, defines, true);

        if (plugins != null) {
            for (plugin in plugins) {
                if (plugin.runtime != null) {
                    var pluginRuntime:Dynamic = Json.parse(Json.stringify(plugin.runtime));
                    var mergedPluginRuntime:Dynamic = { };
                    var pluginDefines = defines.copy();
                    mergeConfigs(mergedPluginRuntime, pluginRuntime, pluginDefines, true);
                    if (mergedPluginRuntime.plugins != null) {
                        var pluginList:Array<String> = mergedPluginRuntime.plugins;
                        for (pluginName in pluginList) {
                            if (!result.contains(pluginName)) {
                                result.push(pluginName);
                            }
                        }
                    }
                }
            }
        }

        if (data.plugins != null && Std.isOfType(data.plugins, Array)) {
            var pluginList:Array<String> = data.plugins;
            for (pluginName in pluginList) {
                if (!result.contains(pluginName)) {
                    result.push(pluginName);
                }
            }
        }

        return result;

    }

    static function evaluateConditionals(data:Dynamic, defines:Map<String,String>, isRoot:Bool):Void {

        // Parse conditionals
        for (key in Reflect.fields(data)) {
            if (key.startsWith('if ')) {

                // Setup context from defines
                var variables = new Map<String,Any>();
                for (defKey in defines.keys()) {
                    var val = defines.get(defKey);
                    variables.set(defKey, val == null || val.trim() == '' ? true : val);
                }

                // Add os-specific defines
                variables.set('os_' + Sys.systemName().toLowerCase(), true);

                // Evaluate condition
                var result:Bool = false;
                try {
                    result = Condition.evaluate(key.substring(3), variables);
                } catch (e:Dynamic) {
                    warning('Error when evaluating expression \'' + key.substring(3) + '\': ' + e);
                }

                // Merge config if condition is true
                if (result) {
                    mergeConfigs(data, Reflect.field(data, key), defines, isRoot);
                }

                // Remove condition from keys
                Reflect.deleteField(data, key);
            }
        }

    }

    static function mergeConfigs(data:Dynamic, extra:Dynamic, defines:Map<String,String>, isRoot:Bool):Void {

        // Evaluate conditionals of extra (if any)
        evaluateConditionals(extra, defines, false);

        // Merge keys
        for (key in Reflect.fields(extra)) {
            var modifier = null;
            if (key.startsWith('+')) {
                modifier = '+';
                key = key.substring(1);
            }
            else if (key.startsWith('-')) {
                modifier = '-';
                key = key.substring(1);
            }
            var origKey = isRoot || modifier == null ? key : modifier + key;
            var orig:Dynamic = Reflect.field(data, origKey);
            var value:Dynamic = Reflect.field(extra, (modifier != null ? modifier : '') + key);

            // Ensure defines is a map and not an array
            if (key == 'defines') {
                if (Std.isOfType(value, Array)) {
                    var valueList:Array<Dynamic> = value;
                    value = {};
                    for (item in valueList) {
                        if (Std.isOfType(item, String) || Std.isOfType(item, Bool) || Std.isOfType(item, Float) || Std.isOfType(item, Int)) {
                            Reflect.setField(value, item, true);
                        } else {
                            for (key in Reflect.fields(item)) {
                                Reflect.setField(value, key, Reflect.field(item, key));
                            }
                        }
                    }
                }
            }

            if (orig != null && modifier == '+') {
                // Add in array
                if (Std.isOfType(orig, Array) && Std.isOfType(value, Array)) {
                    var list:Array<Dynamic> = cast value;
                    var origList:Array<Dynamic> = cast orig;
                    for (entry in list) {
                        origList.push(entry);
                    }
                }
                // Add in string
                else if (Std.isOfType(orig, String) && Std.isOfType(value, String)) {
                    var str:String = cast value;
                    var origStr:String = cast orig;
                    origStr = origStr.rtrim() + "\n" + str.ltrim();
                    orig = origStr;
                    Reflect.setField(data, origKey, orig);
                }
                // Add in mapping
                else if (!Std.isOfType(orig, String) && !Std.isOfType(orig, Bool) && !Std.isOfType(orig, Int) && !Std.isOfType(orig, Float)) {
                    for (subKey in Reflect.fields(value)) {
                        var subValue:Dynamic = Reflect.field(value, subKey);
                        Reflect.setField(orig, subKey, subValue);
                    }
                }
                else {
                    // We cannot add anything, nothing to do
                }
            }
            else if (orig != null && modifier == '-') {
                // Remove in array
                if (Std.isOfType(orig, Array) && Std.isOfType(value, Array)) {
                    var list:Array<Dynamic> = cast value;
                    var origList:Array<Dynamic> = cast orig;
                    for (entry in list) {
                        origList.remove(entry);
                    }
                }
                // Remove in string
                else if (Std.isOfType(orig, String) && Std.isOfType(value, String)) {
                    var str:String = cast value;
                    var origStr:String = cast orig;
                    origStr = origStr.replace(str, '');
                    orig = origStr;
                    Reflect.setField(data, origKey, orig);
                }
                // Remove in mapping
                else if (!Std.isOfType(orig, String) && !Std.isOfType(orig, Bool) && !Std.isOfType(orig, Int) && !Std.isOfType(orig, Float)) {
                    if (Std.isOfType(value, Array)) {
                        var list:Array<Dynamic> = cast value;
                        for (entry in list) {
                            Reflect.deleteField(orig, entry);
                        }
                    } else {
                        for (subKey in Reflect.fields(value)) {
                            Reflect.deleteField(orig, subKey);
                        }
                    }
                }
                else {
                    // We cannot remove anything, nothing to do
                }
            }
            else {
                // Replace
                Reflect.setField(data, origKey, value);
            }

        }

    }

    static function extractIdentifiers(input:String):Array<String> {

        var identifiers:Map<String,Bool> = new Map();
        var i = 0;
        var len = input.length;
        var cleaned = '';

        while (i < len) {
            var c = input.charAt(i);
            if (RE_ALNUM_CHAR.match(c)) {
                cleaned += c;
            }
            else if (!cleaned.endsWith(' ')) {
                cleaned += ' ';
            }
            i++;
        }

        for (part in cleaned.split(' ')) {
            if (RE_IDENTIFIER.match(part)) {
                var lowerCasePart = part.toLowerCase();
                if (lowerCasePart != 'true' && lowerCasePart != 'false' && lowerCasePart != 'null') {
                    identifiers.set(part, true);
                }
            }
        }

        var result = [];
        for (key in identifiers.keys()) {
            result.push(key);
        }
        return result;

    }

}

package tools;

import haxe.io.Path;
import sys.FileSystem;
import tools.Files;
import tools.Helpers.*;
import tools.Project;
import tools.Templates;

class MacApp {

    /**
     * Name of the app bundle folder in `project/mac`: `app.displayName` of
     * `ceramic.yml` (`My Game.app`), which is the name macOS shows for the
     * app in the Dock, in Finder and in the app switcher. Whatever its
     * `Info.plist` says, an app is shown under the name of its bundle
     * folder. A project without a display name keeps the app name
     * lowercased (`mygame.app`).
     *
     * Every path to the bundle must go through this (or `appPath()`): the
     * name can have spaces, and its case matters on a case sensitive volume.
     */
    public static function appBundleName(project:Project):String {

        var displayName:Null<String> = project.app.displayName;
        if (displayName != null) {
            // What a file name cannot have
            var name = StringTools.trim(~/[\/:\x00-\x1f]/g.replace('' + displayName, ' '));
            name = ~/ +/g.replace(name, ' ');
            while (StringTools.startsWith(name, '.')) name = name.substr(1);
            if (name != '') return name + '.app';
        }
        return legacyAppBundleName(project);

    }

    /**
     * The name the bundle had before it took the display name: the app
     * name lowercased, which is also what the template is renamed to.
     */
    public static function legacyAppBundleName(project:Project):String {

        return ('' + project.app.name).toLowerCase() + '.app';

    }

    /**
     * Path of the app bundle in `project/mac` (see `appBundleName()`). A
     * bundle that is there under its former name is given its name first,
     * with everything it holds, so that a project made before follows.
     */
    public static function appPath(cwd:String, project:Project):String {

        var macProjectPath = Path.join([cwd, 'project', 'mac']);
        renameAppBundleIfNeeded(macProjectPath, project);
        return Path.join([macProjectPath, appBundleName(project)]);

    }

    /**
     * Renames the bundle of `project/mac` that has the former name, or the
     * right name with another case, to `appBundleName()`. Nothing is
     * deleted: when a bundle with the right name is there already, the
     * other one is left as it is.
     */
    static function renameAppBundleIfNeeded(macProjectPath:String, project:Project):Void {

        if (!FileSystem.exists(macProjectPath) || !FileSystem.isDirectory(macProjectPath)) return;

        var wanted = appBundleName(project);
        var legacy = legacyAppBundleName(project);

        // What is really there, with its case
        var found:Null<String> = null;
        var hasWanted = false;
        for (name in FileSystem.readDirectory(macProjectPath)) {
            if (name == wanted) hasWanted = true;
            else if (name == legacy || name.toLowerCase() == wanted.toLowerCase()) found = name;
        }
        if (hasWanted || found == null) return;

        var from = Path.join([macProjectPath, found]);
        var to = Path.join([macProjectPath, wanted]);
        if (!FileSystem.isDirectory(from)) return;

        print('Rename ' + found + ' to ' + wanted);
        if (found.toLowerCase() == wanted.toLowerCase()) {
            // Only the case changes: through another name, for a case insensitive volume
            var aside = Path.join([macProjectPath, wanted + '.ceramic-renaming']);
            if (FileSystem.exists(aside)) return;
            FileSystem.rename(from, aside);
            FileSystem.rename(aside, to);
        }
        else {
            FileSystem.rename(from, to);
        }

    }

    public static function createMacAppIfNeeded(cwd:String, project:Project):Void {

        var macProjectPath = Path.join([cwd, 'project/mac']);
        var defaultMacAppPath = Path.join([macProjectPath, 'myapp.app']);
        var macAppPath = appPath(cwd, project);
        var macAppInfoFile = Path.join([macAppPath, 'Contents', 'Info.plist']);
        var macAppAssetsPath = Path.join([macAppPath, 'Contents', 'Resources', 'assets']);
        var tmpAppAssetsPath = Path.join([cwd, 'project', 'mac-tmp-assets']);

        // Copy template project (only if not existing already)
        if (!FileSystem.exists(macAppInfoFile)) {

            // We are expecting assets to be in destination directory already.
            // Move them to a temporary place, process template files,
            // then put them back where they were.
            if (FileSystem.exists(macAppAssetsPath)) {
                if (FileSystem.exists(tmpAppAssetsPath)) {
                    Files.deleteRecursive(tmpAppAssetsPath);
                }
                FileSystem.rename(macAppAssetsPath, tmpAppAssetsPath);
            }

            // Cleanup before copying
            Files.deleteRecursive(macAppPath);

            // Plugin path
            var pluginPath = context.plugins.get('mac').path;

            // Create directory if needed
            if (!FileSystem.exists(macProjectPath)) {
                FileSystem.createDirectory(macProjectPath);
            }

            // Copy from template project
            print('Copy from Mac project template');
            Files.copyDirectory(
                Path.join([pluginPath, 'tpl/project/mac']),
                macProjectPath
            );

            // Replace in names
            print('Perform replaces in names');
            var replacementsInNames = new Map<String,String>();
            replacementsInNames['mycompany.MyApp'] = Reflect.field(project.app, 'package');
            replacementsInNames['mycompany.myapp'] = Reflect.field(project.app, 'package').toLowerCase();
            replacementsInNames['MyApp'] = project.app.name;
            replacementsInNames['myapp'] = (''+project.app.name).toLowerCase();
            Templates.replaceInNames(macProjectPath, replacementsInNames);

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
            replacementsInContents['mycompany.myapp'] = Reflect.field(project.app, 'package').toLowerCase();
            replacementsInContents['MyApp'] = project.app.name;
            replacementsInContents['My App'] = project.app.displayName;
            replacementsInContents['myapp'] = (''+project.app.name).toLowerCase();
            Templates.replaceInContents(macProjectPath, replacementsInContents);

            // The template is now a bundle named after the app name lowercased: give it its name
            renameAppBundleIfNeeded(macProjectPath, project);

            // Delete remaining template folders, if any
            if (FileSystem.exists(defaultMacAppPath) && FileSystem.isDirectory(defaultMacAppPath)) {
                Files.deleteRecursive(defaultMacAppPath);
            }

            // Put assets back
            if (FileSystem.exists(tmpAppAssetsPath)) {
                if (FileSystem.exists(macAppAssetsPath)) {
                    Files.deleteRecursive(macAppAssetsPath);
                }
                FileSystem.rename(tmpAppAssetsPath, macAppAssetsPath);
            }
        }

        applyDisplayName(macAppInfoFile, project);
        applyCategory(macAppInfoFile, project);
        applyIcon(cwd, macAppPath, project);

    }

    /**
     * Writes `app.displayName` of `ceramic.yml` in `CFBundleName` (the title
     * of the app's menu in the menu bar) and `CFBundleDisplayName` of the
     * bundle's Info.plist, at every build so that an existing project follows
     * a change. Projects made from an older template had the lowercased app
     * name in `CFBundleName`.
     */
    static function applyDisplayName(infoPlistPath:String, project:Project):Void {

        var displayName:Null<String> = project.app.displayName;
        if (displayName == null || StringTools.trim(displayName) == '' || !FileSystem.exists(infoPlistPath)) return;

        var value = StringTools.replace(displayName, '&', '&amp;');
        value = StringTools.replace(value, '<', '&lt;');
        value = StringTools.replace(value, '>', '&gt;');

        var content = sys.io.File.getContent(infoPlistPath);
        var updated = content;
        for (key in ['CFBundleName', 'CFBundleDisplayName']) {
            var re = new EReg('(<key>' + key + '</key>\\s*<string>)([^<]*)(</string>)', '');
            if (re.match(updated)) {
                if (re.matched(2) != value) {
                    updated = re.matchedLeft() + re.matched(1) + value + re.matched(3) + re.matchedRight();
                }
            }
            else {
                // Only the first <dict>, the root one
                var at = updated.indexOf('<dict>');
                if (at == -1) continue;
                at += '<dict>'.length;
                updated = updated.substring(0, at) + '\n    <key>' + key + '</key>\n    <string>' + value + '</string>' + updated.substring(at);
            }
        }
        if (updated != content) {
            sys.io.File.saveContent(infoPlistPath, updated);
        }

    }

    /**
     * Copies `project/mac/app.icns` (made from `app.iconMac` by the icons
     * task) to the bundle's `Contents/Resources/app.icns`, the icon the
     * template's Info.plist names, at every build. When it changes, the
     * bundle is touched so that the Dock and the Finder read it again.
     */
    static function applyIcon(cwd:String, macAppPath:String, project:Project):Void {

        var icon = Path.join([cwd, 'project', 'mac', 'app.icns']);
        var resourcesPath = Path.join([macAppPath, 'Contents', 'Resources']);
        if (!FileSystem.exists(icon) || !FileSystem.exists(resourcesPath)) return;
        var target = Path.join([resourcesPath, 'app.icns']);
        var bytes = sys.io.File.getBytes(icon);
        if (FileSystem.exists(target) && sys.io.File.getBytes(target).compare(bytes) == 0) return;

        sys.io.File.saveBytes(target, bytes);
        command('touch', [macAppPath], { mute: true });

    }

    /**
     * Writes `app.macCategory` of `ceramic.yml` (a value of
     * `LSApplicationCategoryType`, like `public.app-category.productivity`)
     * in the bundle's Info.plist, at every build so that an existing project
     * follows a change. Without it the template's value stays
     * (`public.app-category.games`, which lets macOS turn Game Mode on for
     * the app).
     */
    static function applyCategory(infoPlistPath:String, project:Project):Void {

        var category:Null<String> = Reflect.field(project.app, 'macCategory');
        if (category == null || StringTools.trim(category) == '' || !FileSystem.exists(infoPlistPath)) return;

        var content = sys.io.File.getContent(infoPlistPath);
        var re = ~/(<key>LSApplicationCategoryType<\/key>\s*<string>)([^<]*)(<\/string>)/;
        var updated = if (re.match(content)) {
            if (re.matched(2) == category) return;
            re.matchedLeft() + re.matched(1) + category + re.matched(3) + re.matchedRight();
        }
        else {
            StringTools.replace(content, '<dict>', '<dict>\n    <key>LSApplicationCategoryType</key>\n    <string>' + category + '</string>');
        }
        sys.io.File.saveContent(infoPlistPath, updated);

    }

}

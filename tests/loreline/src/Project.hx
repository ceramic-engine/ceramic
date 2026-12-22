package;

import ceramic.App;
import ceramic.Assets;
import ceramic.Entity;
import ceramic.InitSettings;
import ceramic.LorelineAsset;
import loreline.Loreline;

using ceramic.LorelinePlugin;

/**
 * Checks of the loreline plugin (see `check.sh`): a script and its
 * translations, loaded side by side with the option `locale`.
 */
class Project extends Entity {

    var checks = 0;

    var failures = 0;

    var assets:Assets;

    var finished = false;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 240;

        App.app.onceReady(this, ready);

    }

    function ready() {

        assets = new Assets();
        assets.add('loreline:tale/story');
        assets.add('loreline:tale/story', 'fr', { locale: 'fr' });
        assets.add('loreline:tale/story', 'de', { locale: 'de' });
        assets.onceComplete(this, success -> {
            try {
                check('assets: loaded', success);
                sideBySide();
                fromAChild();
            }
            catch (e:Dynamic) {
                fail('uncaught: $e');
            }
            invalid(finish);
        });
        assets.load();

        // Never hangs: a load that does not end is a failure
        ceramic.Timer.delay(this, 20.0, () -> {
            fail('timed out');
            finish();
        });

    }

    function sideBySide():Void {

        final english = assets.lorelineAsset('tale/story');
        final french = assets.lorelineAsset('tale/story', 'fr');
        final german = assets.lorelineAsset('tale/story', 'de');
        check('two assets', english != null && french != null && english != french);
        check('no locale: no translations', english.translations == null);
        check('french: translations', french.translations != null);
        check('missing locale: the script still plays', german.status == READY && german.lorelineScript != null);

        // The line of the imported script comes from its own file
        check('played in english', played(english) == 'Hello traveller.|Good night.');
        check('played in french', played(french) == 'Bonjour voyageur.|Bonne nuit.');
        check('played without the locale', played(german) == 'Hello traveller.|Good night.');

    }

    /** The assets of a scene look into the ones of the app. */
    function fromAChild():Void {

        final child = new Assets();
        child.parent = assets;
        check('from a child: script', child.lorelineAsset('tale/story') == assets.lorelineAsset('tale/story'));
        check('from a child: variant', child.lorelineAsset('tale/story', 'fr') == assets.lorelineAsset('tale/story', 'fr'));
        // The same when the child has scripts of its own
        child.add('loreline:tale/parts/ending');
        check('from a child with scripts: variant', child.lorelineAsset('tale/story', 'fr') == assets.lorelineAsset('tale/story', 'fr'));
        child.destroy();

    }

    /** A translation that cannot be read is a failure, not a story in the wrong language. */
    function invalid(done:()->Void):Void {

        final broken = new Assets();
        broken.add('loreline:tale/story', 'xx', { locale: 'xx' });
        broken.onceComplete(this, success -> {
            check('invalid translation: failure', !success && broken.lorelineAsset('tale/story', 'xx').status == BROKEN);
            done();
        });
        broken.load();

    }

    /** The lines of the story, one after the other. */
    static function played(asset:LorelineAsset):String {

        final lines:Array<String> = [];
        Loreline.play(
            asset.lorelineScript,
            (_, _, text, _, next) -> {
                lines.push(text);
                next();
            },
            (_, _, _) -> {},
            _ -> {},
            'Start',
            { translations: asset.translations }
        );
        return lines.join('|');

    }

    function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) fail(name);

    }

    function fail(name:String):Void {

        failures++;
        App.app.logger.error('FAILED $name');

    }

    function finish():Void {

        if (finished) return;
        finished = true;
        App.app.logger.info('loreline: $checks checks, $failures failed');
        #if (headless && nodejs)
        js.Node.process.exit(failures == 0 ? 0 : 1);
        #end

    }

}

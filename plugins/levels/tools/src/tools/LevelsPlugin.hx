package tools;

import tools.Context;

@:keep
class LevelsPlugin {

/// Tools

    public function new() {}

    public function init(context:Context):Void {

        // Add tasks
        context.addTask('levels', new tools.tasks.levels.Levels());

    }

}

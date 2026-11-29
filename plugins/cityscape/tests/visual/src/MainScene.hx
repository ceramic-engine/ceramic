// New code for Cityscape (not a port): the visual check of the view.
package;

import ceramic.Platform;
import ceramic.Scene;
import cityscape.Cityscape;
import cityscape.common.core.Range;
import cityscape.common.core.Selection;
import cityscape.common.model.TextModel;
import cityscape.CityscapeEditor;
import cityscape.view.CityscapeView;
import glaze.App;
import glaze.Context;
import glaze.Entity;
import glaze.Glaze;
import glaze.IntoElement;
import glaze.Model;
import glaze.Render;
import glaze.Window;

import glaze.Prelude.*;

class MainScene extends Scene {

    static inline var SETTLE_FRAMES = 30;

    var ui:Glaze;

    var frames:Int = 0;

    var captured:Bool = false;

    var columnsChecked:Bool = false;

    var out:Null<String> = null;

    var view:Null<Entity<VisualView>> = null;

    var foldingView:Null<Entity<FoldingVisualView>> = null;

    var apiView:Null<Entity<ApiVisualView>> = null;

    var columnsView:Null<Entity<ColumnsVisualView>> = null;

    var findView:Null<Entity<FindVisualView>> = null;

    var editingView:Null<Entity<EditingVisualView>> = null;

    var editingReady:Bool = false;

    var languageView:Null<Entity<LanguageVisualView>> = null;

    var languageReady:Bool = false;

    var diffView:Null<Entity<DiffVisualView>> = null;

    // Step 7 scenes (cs7-rest): `peek` and the other features of the rest of Monaco
    var restView:Null<Entity<Dynamic>> = null;

    var restUpdate:Null<(window:Window, cx:App) -> Bool> = null;

    var restReady:Bool = false;

    override function create() {

        out = Platform.getEnv('CITYSCAPE_VISUAL_OUT');

        final scene = Platform.getEnv('CITYSCAPE_VISUAL_SCENE');
        ui = new Glaze((window, cx) -> {
            if (scene == 'folding') {
                // Folded regions (FoldingVisualView.hx)
                foldingView = cx.newEntity((viewCx:Context<FoldingVisualView>) -> new FoldingVisualView(viewCx));
                return foldingView;
            }
            if (scene == 'columns') {
                // Column positions of wide text against Monaco (ColumnsVisualView.hx)
                columnsView = cx.newEntity((viewCx:Context<ColumnsVisualView>) -> new ColumnsVisualView(viewCx));
                return columnsView;
            }
            if (scene == 'api') {
                // The editor API (ApiVisualView.hx)
                apiView = cx.newEntity((viewCx:Context<ApiVisualView>) -> new ApiVisualView(viewCx));
                return apiView;
            }
            if (scene == 'editing') {
                // Bracket pairs, guides, word highlight, multicursor, sticky scroll (EditingVisualView.hx)
                editingView = cx.newEntity((viewCx:Context<EditingVisualView>) -> new EditingVisualView(viewCx));
                return editingView;
            }
            if (scene == 'suggest' || scene == 'hover' || scene == 'quickfix') {
                // The suggest widget, the marker hover with a quick fix (LanguageVisualView.hx)
                final dark = Platform.getEnv('CITYSCAPE_VISUAL_THEME') != 'light';
                languageView = cx.newEntity((viewCx:Context<LanguageVisualView>) -> new LanguageVisualView(viewCx, scene, dark));
                return languageView;
            }
            if (scene == 'diff') {
                // The diff editor, side by side and inline (DiffVisualView.hx)
                diffView = cx.newEntity((viewCx:Context<DiffVisualView>) -> new DiffVisualView(viewCx));
                return diffView;
            }
            if (scene == 'peek') {
                // The references peek view (RestPeekVisualView.hx)
                final v = cx.newEntity((viewCx:Context<RestPeekVisualView>) -> new RestPeekVisualView(viewCx));
                restView = cast v;
                restUpdate = (window, cx) -> (v.read(cx) : RestPeekVisualView).update(window, cx);
                return v;
            }
            if (scene == 'links') {
                // Links and color swatches with the color picker (RestLinksColorsVisualView.hx)
                final dark = Platform.getEnv('CITYSCAPE_VISUAL_THEME') != 'light';
                final v = cx.newEntity((viewCx:Context<RestLinksColorsVisualView>) -> new RestLinksColorsVisualView(viewCx, dark));
                restView = cast v;
                restUpdate = (window, cx) -> (v.read(cx) : RestLinksColorsVisualView).update(window, cx);
                return v;
            }
            if (scene == 'snippet') {
                // A snippet session and the parameter hints (RestSnippetHintsVisualView.hx)
                final dark = Platform.getEnv('CITYSCAPE_VISUAL_THEME') != 'light';
                final v = cx.newEntity((viewCx:Context<RestSnippetHintsVisualView>) -> new RestSnippetHintsVisualView(viewCx, dark));
                restView = cast v;
                restUpdate = (window, cx) -> (v.read(cx) : RestSnippetHintsVisualView).update(window, cx);
                return v;
            }
            if (scene == 'semantic') {
                // Semantic tokens and the rename input (RestSemanticRenameVisualView.hx)
                final dark = Platform.getEnv('CITYSCAPE_VISUAL_THEME') != 'light';
                final v = cx.newEntity((viewCx:Context<RestSemanticRenameVisualView>) -> new RestSemanticRenameVisualView(viewCx, dark));
                restView = cast v;
                restUpdate = (window, cx) -> (v.read(cx) : RestSemanticRenameVisualView).update(window, cx);
                return v;
            }
            if (scene == 'inlay') {
                // Inlay hints and code lenses (RestInlayCodeLensVisualView.hx)
                final dark = Platform.getEnv('CITYSCAPE_VISUAL_THEME') != 'light';
                final v = cx.newEntity((viewCx:Context<RestInlayCodeLensVisualView>) -> new RestInlayCodeLensVisualView(viewCx, dark));
                restView = cast v;
                restUpdate = (window, cx) -> (v.read(cx) : RestInlayCodeLensVisualView).update(window, cx);
                return v;
            }
            if (scene == 'inline') {
                // Inline completions (ghost text) (RestInlineCompletionsVisualView.hx)
                final dark = Platform.getEnv('CITYSCAPE_VISUAL_THEME') != 'light';
                final v = cx.newEntity((viewCx:Context<RestInlineCompletionsVisualView>) -> new RestInlineCompletionsVisualView(viewCx, dark));
                restView = cast v;
                restUpdate = (window, cx) -> (v.read(cx) : RestInlineCompletionsVisualView).update(window, cx);
                return v;
            }
            if (scene == 'find') {
                // The find widget open over one editor (FindVisualView.hx)
                findView = cx.newEntity((viewCx:Context<FindVisualView>) -> new FindVisualView(viewCx));
                return findView;
            }
            view = cx.newEntity((viewCx:Context<VisualView>) -> new VisualView(viewCx));
            return view;
        });
        ui.size(width, height);
        add(ui);

    }

    override function resize(width:Float, height:Float) {

        if (ui != null) ui.size(width, height);

    }

    override function update(delta:Float) {

        // The cursors are drawn while the editor has focus
        if (view != null && ui.glazeWindow != null) {
            final v:VisualView = view;
            v.focusLeft(ui.glazeWindow, Glaze.app);
        }
        if (foldingView != null && ui.glazeWindow != null) {
            final v:FoldingVisualView = foldingView;
            v.focusLeft(ui.glazeWindow, Glaze.app);
        }
        if (apiView != null && ui.glazeWindow != null) {
            final v:ApiVisualView = apiView;
            v.focusLeft(ui.glazeWindow, Glaze.app);
        }
        if (editingView != null && ui.glazeWindow != null && !editingReady) {
            final v:EditingVisualView = editingView;
            editingReady = v.update(ui.glazeWindow, Glaze.app);
        }
        if (languageView != null && ui.glazeWindow != null && !languageReady) {
            final v:LanguageVisualView = languageView;
            languageReady = v.update(ui.glazeWindow, Glaze.app);
        }
        if (restUpdate != null && ui.glazeWindow != null && !restReady) {
            restReady = restUpdate(ui.glazeWindow, Glaze.app);
        }
        if (findView != null && ui.glazeWindow != null) {
            final v:FindVisualView = findView;
            v.openFind(ui.glazeWindow, Glaze.app);
        }

        if (columnsView != null && !columnsChecked && frames >= SETTLE_FRAMES) {
            final v:ColumnsVisualView = columnsView;
            columnsChecked = v.check(Platform.getEnv('CITYSCAPE_VISUAL_COLUMNS_OUT'));
        }

        if (out == null || out == '' || captured) {
            frames++;
            return;
        }
        frames++;
        if (frames < SETTLE_FRAMES || (columnsView != null && !columnsChecked) || (editingView != null && !editingReady) || (languageView != null && !languageReady) || (restUpdate != null && !restReady)) {
            return;
        }
        captured = true;
        final path:String = out;
        screen.toPng(path, () -> {
            log.success('Captured $path');
            #if web
            final runner = backend.ElectronRunner.electronRunner;
            if (runner != null && runner.takeScreenshot != null) {
                runner.takeScreenshot();
            }
            #else
            Sys.exit(0);
            #end
        });

    }

}

/**
 * Two editors on one Haxe model (the Haxe grammar bundled with Glaze, Monaco's
 * VS Code's Dark+ theme), with typed decorations, a hidden range shown again on the
 * cursor line, injected text, wrapping with an indent per level, CJK and
 * emoji.
 */
class VisualView extends Model implements Render {

    static final SAMPLE = [
        '// 日本語のコメント 😀: CJK and emoji',
        'package demo;',
        '',
        'import ceramic.Color;',
        '',
        '/**',
        ' * A small sample for the visual check of the Cityscape view.',
        ' */',
        'class Greeter {',
        '',
        '    public static final DEFAULT_NAME:String = "world";',
        '',
        '    var count:Int = 0;',
        '',
        '    public function new() {}',
        '',
        '    public function greet(?name:String):String {',
        '        count++;',
        '        final who = name != null ? name : DEFAULT_NAME; /* tag */',
        "        return 'Hello, $who! This is a long line that wraps, to show the indent of the continuation lines in the editor.';",
        '    }',
        '',
        '    public function colors():Array<Color> {',
        '        return [for (i in 0...count) Color.fromHSB(i * 30, 0.5, 0.9)];',
        '    }',
        '',
        '}',
    ].join('\n');

    final context:Cityscape;

    final model:TextModel;

    var focused:Bool = false;

    var left:Null<Entity<CityscapeView>> = null;

    public function new(cx:Context<VisualView>) {
        super();
        context = new Cityscape();
        context.languageService.registerLanguage({id: 'haxe', extensions: ['.hx'], aliases: ['Haxe']});
        context.textMate.registerGrammar({languageId: 'haxe', grammar: Embed.file('../../../../glaze/assets/glaze/grammars/haxe.json'), path: 'haxe.json'});
        DemoThemes.apply(context, true);

        context.registerDecorationStyle('demo-type', {background: '#2c313c', borderRadius: 4, paddingTop: 1, paddingBottom: 1});

        model = new TextModel(SAMPLE, 'haxe', TextModel.DEFAULT_CREATION_OPTIONS, null, context);
        inline function col(lineNumber:Int, needle:String):Int {
            return model.getLineContent(lineNumber).indexOf(needle) + 1;
        }
        final tagStart = col(19, ' /* tag */');
        model.deltaDecorations([], [
            // A typed style through a registered class name
            {range: new Range(9, col(9, 'Greeter'), 9, col(9, 'Greeter') + 7), options: {description: 'type', inlineClassName: 'demo-type'}},
            // Injected text with a typed style
            {range: new Range(13, model.getLineMaxColumn(13), 13, model.getLineMaxColumn(13)), options: {description: 'hint', showIfCollapsed: true, after: {content: '  (field)', inlineStyle: {color: '#6a9955', fontStyle: 'italic'}}}},
            // A hidden range, shown again on the cursor line of each editor
            {range: new Range(19, tagStart, 19, tagStart + 10), options: {description: 'tag', hidden: true, revealOnCursorLine: true}},
            // A whole line style and an overview ruler mark
            {range: new Range(17, 1, 17, 5), options: {description: 'line', isWholeLine: true, lineStyle: {background: '#2a2a22'}, overviewRuler: {color: '#d7ba7d', position: 4}}},
        ]);
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        final editorOptions:cityscape.common.config.EditorOptions.IEditorOptions = {
            lineNumbers: 'on',
            wordWrap: 'on',
            wrappingIndent: 'indent',
            fontSize: 14,
            lineHeight: 22,
            rulers: [80],
            renderWhitespace: 'boundary',
            cursorBlinking: 'solid',
            padding: {top: 8},
        };
        final rightOptions:cityscape.common.config.EditorOptions.IEditorOptions = {
            lineNumbers: 'on',
            wordWrap: 'off',
            fontSize: 13,
            lineHeight: 20,
            cursorStyle: 'block',
            cursorBlinking: 'solid',
            renderWhitespace: 'all',
        };
        return div().flex().sizeFull().bg(rgb(0x1e1e1e))
            .child(
                CityscapeEditor.component().model(model).context(context).options(editorOptions)
                    .wrappingIndentColumns(2).onCreate(e -> onLeft(e.getView())).flex1()
            )
            .child(div().w(px(1)).hFull().bg(rgb(0x3a3a3a)))
            .child(
                CityscapeEditor.component().model(model).context(context).options(rightOptions)
                    .onCreate(e -> onRight(e.getView())).w(px(300))
            );
    }

    function onLeft(view:Entity<CityscapeView>):Void {
        left = view;
        final v:CityscapeView = view;
        // A selection over a wrapped line, and a second cursor in the CJK text
        v.viewModel.setSelections('visual', [
            new Selection(20, 30, 20, 90),
            new Selection(1, 6, 1, 6),
        ]);
    }

    function onRight(view:Entity<CityscapeView>):Void {
        final v:CityscapeView = view;
        // On the line of the hidden range: shown in this editor only
        v.viewModel.setSelections('visual', [new Selection(19, 9, 19, 9)]);
    }

    public function focusLeft(window:Window, cx:App):Void {
        if (focused || left == null) {
            return;
        }
        focused = true;
        final v:CityscapeView = left;
        v.focusHandle.focus(window, cx);
    }

}

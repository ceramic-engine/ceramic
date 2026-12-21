package cityscape;

import cityscape.base.common.Event;
import cityscape.base.common.Lifecycle.IDisposable;
import cityscape.base.common.Uri;
import cityscape.common.Languages.ITokenizationSupport;
import cityscape.common.Model.ITextModel;
import cityscape.common.services.MarkerDecorationsService;
import cityscape.common.services.ModelService;
import cityscape.platform.commands.common.Commands;
import cityscape.platform.contextkey.view.ContextKeyService;
import cityscape.platform.keybinding.common.KeybindingsRegistry;
import cityscape.platform.markers.common.MarkerService;
import cityscape.platform.markers.common.Markers;
import cityscape.standalone.StandaloneLanguages;
import cityscape.standalone.StandaloneServices;
import cityscape.view.EditorExtensions.EditorExtensionsRegistry;
import cityscape.common.TokenizationRegistry;
import cityscape.common.languages.LanguageConfigurationRegistry.LanguageConfigurationService;
import cityscape.common.languages.ModesRegistry.EditorModesRegistry;
import cityscape.common.services.BackgroundScheduler;
import cityscape.common.services.LanguageService;
import cityscape.standalone.StandaloneThemeService;
import cityscape.standalone.common.StandaloneTheme.IStandaloneThemeData;
import cityscape.textmate.TextMateService;

#if (!plugin_glaze && !display)
#error "Cityscape needs Glaze: list both glaze and cityscape in the plugins of the project's ceramic.yml"
#end

/**
 * A keybinding rule of `Cityscape.addKeybindingRule(s)` (Monaco's public
 * `IKeybindingRule`): `when` is a `when` clause (a string).
 */
typedef IKeybindingRuleDescriptor = {
    /** `KeyMod.CtrlCmd | KeyCode.KeyS`, or `KeyCodes.KeyChord(a, b)` */
    var keybinding:Int;
    /** The command id, `'-id'` to remove a keybinding of `id`, null to unbind */
    @:optional var command:Null<String>;
    @:optional var commandArgs:Any;
    @:optional var when:Null<String>;
}

/**
 * The context shared by a set of Cityscape editors: what Monaco keeps in
 * services and registries (languages and grammars, themes, providers,
 * models, LSP clients). Cityscape has no dependency injection and no editor
 * state in statics: services are fields of a context, and several contexts
 * can live side by side to keep two uses apart.
 *
 * The static functions are Monaco's `monaco.editor` functions on the
 * default context (or on the context given as the last argument):
 * `Cityscape.createModel`, `getModel`, `getModels`, `setModelMarkers`,
 * `getModelMarkers`, `defineTheme`, `setTheme`, `addKeybindingRule(s)`,
 * `registerCommand`.
 */
class Cityscape {

    /**
     * The undo/redo stacks of the models of this context (Monaco's
     * `IUndoRedoService`).
     */
    public final undoRedoService:cityscape.platform.undoRedo.common.UndoRedoService;

    static var _defaultContext:Null<Cityscape> = null;

    /**
     * The context used when an editor or a model is created without one.
     */
    public static var defaultContext(get, never):Cityscape;
    static function get_defaultContext():Cityscape {
        if (_defaultContext == null) {
            _defaultContext = new Cityscape();
        }
        return _defaultContext;
    }

    /**
     * The registered languages (Monaco's global `ModesRegistry`).
     */
    public final modesRegistry:EditorModesRegistry;

    /**
     * The tokenizers of the languages and the token color map (Monaco's
     * global `TokenizationRegistry`).
     */
    public final tokenizationRegistry:TokenizationRegistry<ITokenizationSupport>;

    /**
     * The language service (Monaco's `ILanguageService`).
     */
    public final languageService:LanguageService;

    /**
     * The language configurations: brackets, comments, auto closing pairs,
     * indentation and on enter rules (Monaco's
     * `ILanguageConfigurationService`).
     */
    public final languageConfigurationService:LanguageConfigurationService;

    /**
     * Runs the background work of the models (background tokenization) with
     * one time budget per frame shared by all of them (Monaco uses idle
     * callbacks).
     */
    public final backgroundScheduler:BackgroundScheduler;

    var _textMate:Null<TextMateService> = null;

    /**
     * The TextMate grammars and token theme of the context, created on first use.
     */
    public var textMate(get, never):TextMateService;
    function get_textMate():TextMateService {
        if (_textMate == null) {
            final textMate = new TextMateService(this);
            _textMate = textMate;
            // The token colors follow the theme of the theme service
            themeService.tokenColorMapProvider = theme -> textMate.colorMapForTheme(theme);
            themeService.refreshColorMap();
        }
        return _textMate;
    }

    /**
     * The themes (Monaco's standalone theme service: `defineTheme`,
     * `setTheme`, theme colors, token color map).
     */
    public final themeService:StandaloneThemeService;

    /**
     * The registries of the language feature providers (Monaco's
     * `ILanguageFeaturesService`): completion, hover, definition, symbols,
     * code actions, folding ranges... `registerXProvider` (Monaco's
     * `monaco.languages.registerXProvider`) registers in them.
     */
    public final languageFeaturesService:cityscape.common.services.LanguageFeaturesService = new cityscape.common.services.LanguageFeaturesService();

    /**
     * Decoration styles registered by class name
     * (`registerDecorationStyle`): Monaco's class names keep working with
     * Cityscape's typed decoration style.
     */
    public final decorationStyles:cityscape.common.DecorationStyle.DecorationStyles = new cityscape.common.DecorationStyle.DecorationStyles();

    /**
     * The translations of the editor's texts (Monaco's `nls`). Load a table
     * before creating the first editor of the context.
     */
    public final nls:Nls = new Nls();

    /**
     * The commands of the context (Monaco's `CommandsRegistry`).
     */
    public final commandsRegistry:CommandsRegistry;

    /**
     * The default keybindings of the context (Monaco's `KeybindingsRegistry`).
     */
    public final keybindingsRegistry:KeybindingsRegistry;

    /**
     * The root context key service; each editor has a scoped one.
     */
    public final contextKeyService:ContextKeyService;

    /**
     * Runs the commands of the context (Monaco's `ICommandService`).
     */
    public final commandService:StandaloneCommandService;

    /**
     * The keybindings of the context: the default ones and the ones added
     * with `addCommand`, `addAction`, `addKeybindingRule(s)`.
     */
    public final keybindingService:StandaloneKeybindingService;

    /**
     * The editors of the context and the focused one.
     */
    public final codeEditorService:CodeEditorService;

    /**
     * The settings of the context (Monaco's standalone configuration
     * service): the editors write their options there, the model service
     * reads the model options (`editor.tabSize`, `editor.insertSpaces`,
     * `editor.detectIndentation`...) from there.
     */
    public final configurationService:cityscape.standalone.StandaloneConfiguration.StandaloneConfigurationService;

    /**
     * The models created by `Cityscape.createModel` (Monaco's model service).
     */
    public final modelService:ModelService;

    /**
     * The markers of the models (Monaco's `IMarkerService`).
     */
    public final markerService:MarkerService;

    /**
     * Renders the markers as decorations.
     */
    public final markerDecorationsService:MarkerDecorationsService;

    var _editorExtensions:Null<EditorExtensionsRegistry> = null;

    /**
     * The editor commands, actions and contributions of the context,
     * registered (`EditorAll.registerAll`) the first time this is read.
     */
    public var editorExtensions(get, never):EditorExtensionsRegistry;
    function get_editorExtensions():EditorExtensionsRegistry {
        if (_editorExtensions == null) {
            final registry = new EditorExtensionsRegistry(this);
            _editorExtensions = registry;
            EditorAll.registerAll(registry);
        }
        return _editorExtensions;
    }

    /**
     * The storage of the context (vscode's `IStorageService`): the options
     * of the find widget (case, whole word, regex, preserve case) are kept
     * there, so a new find widget starts with the last ones. In memory by
     * default; a host can set its own to persist them.
     */
    /**
     * Reads the text of the clipboard for the `CLIPBOARD` variable of
     * snippets (Monaco's `IClipboardService.readText`); null when the host
     * gives no clipboard text.
     */
    public var readClipboardText:Null<() -> Null<String>> = null;

    /**
     * Monaco's global snippet completion provider
     * (`setSnippetSuggestSupport`), asked with the other completion
     * providers; null for none.
     */
    public var snippetSuggestSupport:Null<cityscape.common.Languages.CompletionItemProvider> = null;

    /**
     * Applies a workspace edit before Cityscape does (a code action's
     * edit): returns true when it applied it (Monaco's bulk edit service
     * of the host). Cityscape applies the text edits of models it knows
     * (the model service, the models of its editors); a host handles file
     * operations and models it opens itself here. Null: Cityscape only.
     */
    public var workspaceEditHandler:Null<(edit:cityscape.common.Languages.WorkspaceEdit, editor:Null<cityscape.view.EditorBrowser.ICodeEditor>) -> Bool> = null;

    /**
     * Called with the messages Monaco shows next to the cursor (its
     * `MessageController`): "No definition found for 'x'"... Null: no
     * message.
     */
    public var onNoResult:Null<(editor:cityscape.view.EditorBrowser.ICodeEditor, message:String, position:cityscape.common.core.Position) -> Void> = null;

    /**
     * The words of the documents suggested by the word based completions
     * (Monaco's global `wordBasedSuggestions` option): `'off'`,
     * `'currentDocument'`, `'matchingDocuments'` (documents of the same
     * language, the default) or `'allDocuments'`.
     */
    public var wordBasedSuggestions:String = 'matchingDocuments';

    /**
     * Cityscape addition: whether the rows of the quick fix menu start
     * with the codicon of their group (Monaco's action list: the wrench of
     * a refactoring, the lightbulb of a quick fix). `false` leaves the
     * titles of the groups alone tell what the actions are, for a host
     * whose menus have no icons. True by default, like Monaco.
     */
    public var codeActionIcons:Bool = true;

    /**
     * Cityscape addition: where the quick fix menu opens when the
     * selection is not empty. `false`, the default, like Monaco: under the
     * start of the selection, over the lines selected after it. `true`:
     * under the end of the selection (above it when there is no room
     * below), so that what an action is about to change stays in view. A
     * selection that ends at the start of a line ends, for this, at the
     * end of the line before.
     */
    public var codeActionsBelowSelection:Bool = false;

    /**
     * Cityscape addition: the height of the rename input (F2), to draw it
     * like a text field of the host. 0, the default, is Monaco's look: the
     * input, 3 pixels of padding and an outline in a box that keeps a band
     * on its right for a button. Above 0: the box is the field alone, this
     * many pixels high, 8 pixels of padding on its sides, its corners
     * rounded by `renameFieldRadius`, on `input.background` (else
     * `editorWidget.background`), ringed by `widget.border` (`focusBorder`
     * while focused, when the theme has one) with the `widget.shadow`.
     */
    public var renameFieldHeight:Float = 0;

    /** Cityscape addition: the corner radius of the rename input when `renameFieldHeight` is above 0. */
    public var renameFieldRadius:Float = 4;

    var _hoverParticipants:Null<Array<(editor:cityscape.view.EditorBrowser.ICodeEditor) -> cityscape.contrib.hover.view.HoverTypes.IEditorHoverParticipant>> = null;

    /**
     * The participants of the content hover (Monaco's
     * `HoverParticipantRegistry`): the markdown and marker participants by
     * default; a host adds its own before creating editors.
     */
    public var hoverParticipants(get, never):Array<(editor:cityscape.view.EditorBrowser.ICodeEditor) -> cityscape.contrib.hover.view.HoverTypes.IEditorHoverParticipant>;
    function get_hoverParticipants():Array<(editor:cityscape.view.EditorBrowser.ICodeEditor) -> cityscape.contrib.hover.view.HoverTypes.IEditorHoverParticipant> {
        if (_hoverParticipants == null) {
            _hoverParticipants = [
                editor -> new cityscape.contrib.hover.view.MarkdownHoverParticipant(editor),
                editor -> new cityscape.contrib.hover.view.MarkerHoverParticipant(editor)
            ];
        }
        return _hoverParticipants;
    }

    /**
     * The code block highlighter of the markdown of the widgets and the
     * token colors it was made for (`MarkdownRenderer.codeBlockHighlighter`).
     */
    var _markdownCodeBlockHighlighter:Null<{colorMap:Null<Array<cityscape.base.common.Color>>, highlighter:glaze.kit.base.text.CodeBlockHighlighterFn}> = null;

    /**
     * Restyles the surface of the hovers of the context's editors after
     * Monaco's look (1 pixel border, 3 pixels corners, no shadow), like a
     * host's style sheet: rounder corners, a shadow... Null by default.
     */
    public var hoverChrome:Null<(surface:glaze.Div) -> Void> = null;

    var _suggestMemoryService:Null<cityscape.contrib.suggest.view.SuggestMemory.SuggestMemoryService> = null;

    /**
     * The accepted completions remembered by the suggest widget (Monaco's
     * `ISuggestMemoryService`), created on first use.
     */
    public var suggestMemoryService(get, never):cityscape.contrib.suggest.view.SuggestMemory.SuggestMemoryService;
    function get_suggestMemoryService():cityscape.contrib.suggest.view.SuggestMemory.SuggestMemoryService {
        if (_suggestMemoryService == null) {
            _suggestMemoryService = new cityscape.contrib.suggest.view.SuggestMemory.SuggestMemoryService();
        }
        return _suggestMemoryService;
    }

    public var storageService:cityscape.platform.storage.common.Storage.IStorageService = new cityscape.platform.storage.common.Storage.InMemoryStorageService();

    public function new() {
        this.undoRedoService = new cityscape.platform.undoRedo.common.UndoRedoService();
        commandsRegistry = new CommandsRegistry();
        keybindingsRegistry = new KeybindingsRegistry(commandsRegistry);
        contextKeyService = new ContextKeyService();
        commandService = new StandaloneCommandService(this);
        keybindingService = new StandaloneKeybindingService(contextKeyService, commandService, keybindingsRegistry);
        codeEditorService = new CodeEditorService();
        configurationService = new cityscape.standalone.StandaloneConfiguration.StandaloneConfigurationService();
        modelService = new ModelService(this, configurationService);
        markerService = new MarkerService();
        markerDecorationsService = new MarkerDecorationsService(modelService, markerService);
        registerDefaultDecorationStyles();
        backgroundScheduler = new BackgroundScheduler();
        modesRegistry = new EditorModesRegistry();
        tokenizationRegistry = new TokenizationRegistry<ITokenizationSupport>();
        languageService = new LanguageService(modesRegistry, tokenizationRegistry);
        languageConfigurationService = new LanguageConfigurationService(languageService);
        themeService = new StandaloneThemeService(tokenizationRegistry);
    }

    /**
     * Binds the keys of this context's keybindings in the Glaze app `cx`
     * now (a Glaze binding per chord, in the `CityscapeEditor` key
     * context), instead of at the first render of an editor.
     *
     * Glaze resolves a key to the binding added last among those of the
     * deepest matching context, so the order of the calls decides who
     * wins a chord that both the editor and the application bind in the
     * `CityscapeEditor` context:
     *
     * - `context.bindKeys(cx)` first, then the application's `cx.bindKeys`:
     *   the application's bindings win;
     * - the application's `cx.bindKeys` first, then `context.bindKeys(cx)`
     *   (or nothing: the editor binds its keys when it is first drawn):
     *   the editor's keybindings win, as before.
     *
     * Calling it again binds only the chords added since (keybindings added
     * later with `addKeybindingRule` or `addCommand` are bound when they are
     * added, after everything bound before).
     */
    public function bindKeys(cx:glaze.App):Void {
        cityscape.view.KeyboardEvents.CityscapeKeyBindings.ensure(this, cx);
    }

    /**
     * The styles of Monaco's built-in decoration class names (its CSS):
     * the squiggles of the markers, in the theme colors.
     */
    function registerDefaultDecorationStyles():Void {
        decorationStyles.registerDecorationStyle('squiggly-error', {underline: {color: {id: 'editorError.foreground'}, wavy: true}});
        decorationStyles.registerDecorationStyle('squiggly-warning', {underline: {color: {id: 'editorWarning.foreground'}, wavy: true}});
        decorationStyles.registerDecorationStyle('squiggly-info', {underline: {color: {id: 'editorInfo.foreground'}, wavy: true}});
        decorationStyles.registerDecorationStyle('squiggly-hint', {underline: {color: {id: 'editorHint.foreground'}, thickness: 1}});
        decorationStyles.registerDecorationStyle('squiggly-inline-unnecessary', {opacity: 0.667});
        decorationStyles.registerDecorationStyle('squiggly-inline-deprecated', {strikethrough: {}});
    }

    static inline function ctx(context:Null<Cityscape>):Cityscape {
        return context != null ? context : defaultContext;
    }

    //#region monaco.editor

    /**
     * Creates a model (`monaco.editor.createModel`): `language` is a
     * language id (guessed from `uri` when null, plain text otherwise),
     * `uri` its uri (`inmemory://model/N` when null).
     */
    public static function createModel(value:String, ?language:String, ?uri:Uri, ?context:Cityscape):ITextModel {
        final c = ctx(context);
        var languageId = language;
        if (languageId == null && uri != null) {
            final firstLine = value.split('\n')[0];
            languageId = c.languageService.guessLanguageIdByFilepathOrFirstLine(uri, firstLine);
        }
        return c.modelService.createModel(value, languageId != null ? languageId : 'plaintext', uri);
    }

    /**
     * The model with this uri (`monaco.editor.getModel`).
     */
    public static function getModel(uri:Uri, ?context:Cityscape):Null<ITextModel> {
        return ctx(context).modelService.getModel(uri);
    }

    /**
     * The models created with `createModel` and not disposed
     * (`monaco.editor.getModels`).
     */
    public static function getModels(?context:Cityscape):Array<ITextModel> {
        return ctx(context).modelService.getModels();
    }

    /**
     * Sets the markers of `owner` for a model (`monaco.editor.setModelMarkers`),
     * in the context of the model.
     */
    public static function setModelMarkers(model:ITextModel, owner:String, markers:Array<IMarkerData>):Void {
        if (model != null) {
            contextOfModel(model).markerService.changeOne(owner, model.uri, markers);
        }
    }

    /**
     * Removes the markers of `owner` on every model (`monaco.editor.removeAllMarkers`).
     */
    public static function removeAllMarkers(owner:String, ?context:Cityscape):Void {
        ctx(context).markerService.changeAll(owner, []);
    }

    /**
     * The markers (`monaco.editor.getModelMarkers`), filtered by owner,
     * resource, severities, count.
     */
    public static function getModelMarkers(filter:IMarkerReadFilter, ?context:Cityscape):Array<IMarker> {
        return ctx(context).markerService.read(filter);
    }

    /**
     * Fired when markers change (`monaco.editor.onDidChangeMarkers`).
     */
    public static function onDidChangeMarkers(listener:(resources:Array<Uri>) -> Void, ?context:Cityscape):IDisposable {
        return ctx(context).markerService.onMarkerChanged(listener);
    }

    /**
     * Defines a theme (`monaco.editor.defineTheme`).
     */
    public static function defineTheme(themeName:String, themeData:IStandaloneThemeData, ?context:Cityscape):Void {
        ctx(context).themeService.defineTheme(themeName, themeData);
    }

    /**
     * Switches to a theme (`monaco.editor.setTheme`).
     */
    public static function setTheme(themeName:String, ?context:Cityscape):Void {
        ctx(context).themeService.setTheme(themeName);
    }

    /**
     * Adds a keybinding rule (`monaco.editor.addKeybindingRule`): a
     * `command` of `'-id'` removes the default keybinding of `id` (on this
     * keybinding, or every keybinding of `id` when `keybinding` is 0), null
     * unbinds the keybinding.
     */
    public static function addKeybindingRule(rule:IKeybindingRuleDescriptor, ?context:Cityscape):IDisposable {
        return addKeybindingRules([rule], context);
    }

    /**
     * Adds keybinding rules (`monaco.editor.addKeybindingRules`).
     */
    public static function addKeybindingRules(rules:Array<IKeybindingRuleDescriptor>, ?context:Cityscape):IDisposable {
        final c = ctx(context);
        // the default keybindings must exist before their removals are resolved
        c.editorExtensions;
        return c.keybindingService.addDynamicKeybindings([for (rule in rules) ({
            keybinding: rule.keybinding,
            command: rule.command,
            commandArgs: rule.commandArgs,
            when: cityscape.platform.contextkey.common.ContextKey.ContextKeyExpr.deserialize(rule.when)
        } : IStandaloneKeybindingRule)]);
    }

    /**
     * Gives a command these keybindings in place of its default ones
     * (Cityscape addition): every default keybinding of `command` is removed
     * (a `'-command'` rule), and each of `keybindings` is added under the
     * conditions its default keybindings had (each distinct `when` once,
     * none when it had no default). An application that decides the keys of
     * the editor in its own table of shortcuts tells them this way, without
     * knowing the `when` clauses of the editor. A command whose defaults hold
     * under different conditions (the Enter of a field of the find widget) has
     * every new key under each of them: give such a command its keys with
     * `addKeybindingRules` instead. An empty `keybindings` leaves the command
     * without keys. Disposing gives the defaults back.
     */
    public static function rebindCommand(command:String, keybindings:Array<Int>, ?context:Cityscape):IDisposable {
        final c = ctx(context);
        // the default keybindings must exist before their conditions are read
        c.editorExtensions;
        final whens:Array<Null<cityscape.platform.contextkey.common.ContextKey.ContextKeyExpression>> = [];
        final seen = new Map<String, Bool>();
        for (item in c.keybindingsRegistry.getDefaultKeybindings()) {
            if (item.command != command) {
                continue;
            }
            final key = item.when != null ? item.when.serialize() : '';
            if (seen.exists(key)) {
                continue;
            }
            seen.set(key, true);
            whens.push(item.when);
        }
        if (whens.length == 0) {
            whens.push(null);
        }
        final rules:Array<IStandaloneKeybindingRule> = [{keybinding: 0, command: '-' + command}];
        for (keybinding in keybindings) {
            for (when in whens) {
                rules.push({keybinding: keybinding, command: command, when: when});
            }
        }
        return c.keybindingService.addDynamicKeybindings(rules);
    }

    /**
     * The conditions under which the default keybindings of `command` hold, each once, as `when`
     * clauses (Cityscape addition): what `rebindCommand` gives the new keys.
     */
    public static function defaultKeybindingConditions(command:String, ?context:Cityscape):Array<String> {
        final c = ctx(context);
        c.editorExtensions;
        final found:Array<String> = [];
        for (item in c.keybindingsRegistry.getDefaultKeybindings()) {
            if (item.command != command) {
                continue;
            }
            final key = item.when != null ? item.when.serialize() : '';
            if (found.indexOf(key) == -1) {
                found.push(key);
            }
        }
        return found;
    }

    /**
     * Registers a command (`monaco.editor.registerCommand`).
     */
    public static function registerCommand(id:String, handler:ICommandHandler, ?context:Cityscape):IDisposable {
        return ctx(context).commandsRegistry.registerCommandHandler(id, handler);
    }

    static function contextOfModel(model:ITextModel):Cityscape {
        final textModel = Std.downcast(model, cityscape.common.model.TextModel);
        return textModel != null && textModel.context != null ? textModel.context : defaultContext;
    }

    //#endregion

    //#region monaco.languages

    /**
     * Registers a hover provider (`monaco.languages.registerHoverProvider`):
     * a hover without range gets the range of the word at the position.
     */
    public function registerHoverProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.HoverProvider):IDisposable {
        return StandaloneLanguages.registerHoverProvider(this, languageSelector, provider);
    }

    /**
     * Registers a completion item provider
     * (`monaco.languages.registerCompletionItemProvider`).
     */
    public function registerCompletionItemProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.CompletionItemProvider):IDisposable {
        return languageFeaturesService.completionProvider.register(languageSelector, provider);
    }

    /**
     * Registers a definition provider (`monaco.languages.registerDefinitionProvider`).
     */
    public function registerDefinitionProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.DefinitionProvider):IDisposable {
        return languageFeaturesService.definitionProvider.register(languageSelector, provider);
    }

    /**
     * Registers a declaration provider (`monaco.languages.registerDeclarationProvider`).
     */
    public function registerDeclarationProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.DeclarationProvider):IDisposable {
        return languageFeaturesService.declarationProvider.register(languageSelector, provider);
    }

    /**
     * Registers a type definition provider (`monaco.languages.registerTypeDefinitionProvider`).
     */
    public function registerTypeDefinitionProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.TypeDefinitionProvider):IDisposable {
        return languageFeaturesService.typeDefinitionProvider.register(languageSelector, provider);
    }

    /**
     * Registers an implementation provider (`monaco.languages.registerImplementationProvider`).
     */
    public function registerImplementationProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.ImplementationProvider):IDisposable {
        return languageFeaturesService.implementationProvider.register(languageSelector, provider);
    }

    /**
     * Registers a reference provider (`monaco.languages.registerReferenceProvider`).
     */
    public function registerReferenceProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.ReferenceProvider):IDisposable {
        return languageFeaturesService.referenceProvider.register(languageSelector, provider);
    }

    /**
     * Registers a document symbol provider (`monaco.languages.registerDocumentSymbolProvider`).
     */
    public function registerDocumentSymbolProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.DocumentSymbolProvider):IDisposable {
        return languageFeaturesService.documentSymbolProvider.register(languageSelector, provider);
    }

    /**
     * Registers a code action provider (`monaco.languages.registerCodeActionProvider`):
     * the context given to the provider has the markers touching the range.
     */
    public function registerCodeActionProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.CodeActionProvider, ?metadata:cityscape.standalone.StandaloneLanguages.CodeActionProviderMetadata):IDisposable {
        return StandaloneLanguages.registerCodeActionProvider(this, languageSelector, provider, metadata);
    }

    /**
     * Registers a signature help provider (`monaco.languages.registerSignatureHelpProvider`).
     */
    public function registerSignatureHelpProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.SignatureHelpProvider):IDisposable {
        return languageFeaturesService.signatureHelpProvider.register(languageSelector, provider);
    }

    /**
     * Registers a document highlight provider (`monaco.languages.registerDocumentHighlightProvider`).
     */
    public function registerDocumentHighlightProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.DocumentHighlightProvider):IDisposable {
        return languageFeaturesService.documentHighlightProvider.register(languageSelector, provider);
    }

    /**
     * Registers a link provider (`monaco.languages.registerLinkProvider`).
     */
    public function registerLinkProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.LinkProvider):IDisposable {
        return languageFeaturesService.linkProvider.register(languageSelector, provider);
    }

    /**
     * Registers a rename provider (`monaco.languages.registerRenameProvider`).
     */
    public function registerRenameProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.RenameProvider):IDisposable {
        return languageFeaturesService.renameProvider.register(languageSelector, provider);
    }

    /**
     * Registers a formatter of whole documents
     * (`monaco.languages.registerDocumentFormattingEditProvider`).
     */
    public function registerDocumentFormattingEditProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.DocumentFormattingEditProvider):IDisposable {
        return languageFeaturesService.documentFormattingEditProvider.register(languageSelector, provider);
    }

    /**
     * Registers a formatter of ranges
     * (`monaco.languages.registerDocumentRangeFormattingEditProvider`).
     */
    public function registerDocumentRangeFormattingEditProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.DocumentRangeFormattingEditProvider):IDisposable {
        return languageFeaturesService.documentRangeFormattingEditProvider.register(languageSelector, provider);
    }

    /**
     * Registers a formatter running as you type
     * (`monaco.languages.registerOnTypeFormattingEditProvider`): the
     * `formatOnType` option turns it on in an editor.
     */
    public function registerOnTypeFormattingEditProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.OnTypeFormattingEditProvider):IDisposable {
        return languageFeaturesService.onTypeFormattingEditProvider.register(languageSelector, provider);
    }

    /**
     * Registers a selection range provider (`monaco.languages.registerSelectionRangeProvider`):
     * the ranges of the smart select commands (expand and shrink selection).
     */
    public function registerSelectionRangeProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.SelectionRangeProvider):IDisposable {
        return languageFeaturesService.selectionRangeProvider.register(languageSelector, provider);
    }

    /**
     * Registers a color provider (`monaco.languages.registerColorProvider`).
     */
    public function registerColorProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.DocumentColorProvider):IDisposable {
        return languageFeaturesService.colorProvider.register(languageSelector, provider);
    }

    /**
     * Registers a folding range provider (`monaco.languages.registerFoldingRangeProvider`).
     */
    public function registerFoldingRangeProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.FoldingRangeProvider):IDisposable {
        return languageFeaturesService.foldingRangeProvider.register(languageSelector, provider);
    }

    /**
     * Registers an inlay hints provider (`monaco.languages.registerInlayHintsProvider`).
     */
    public function registerInlayHintsProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.InlayHintsProvider):IDisposable {
        return languageFeaturesService.inlayHintsProvider.register(languageSelector, provider);
    }

    /**
     * Registers a code lens provider (`monaco.languages.registerCodeLensProvider`).
     */
    public function registerCodeLensProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.CodeLensProvider):IDisposable {
        return languageFeaturesService.codeLensProvider.register(languageSelector, provider);
    }

    /**
     * Registers a semantic tokens provider of whole documents
     * (`monaco.languages.registerDocumentSemanticTokensProvider`).
     */
    public function registerDocumentSemanticTokensProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.DocumentSemanticTokensProvider):IDisposable {
        return languageFeaturesService.documentSemanticTokensProvider.register(languageSelector, provider);
    }

    /**
     * Registers a semantic tokens provider of ranges
     * (`monaco.languages.registerDocumentRangeSemanticTokensProvider`).
     */
    public function registerDocumentRangeSemanticTokensProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.DocumentRangeSemanticTokensProvider):IDisposable {
        return languageFeaturesService.documentRangeSemanticTokensProvider.register(languageSelector, provider);
    }

    //#endregion

    //#region cs7-rest: peek view and symbol navigation

    /**
     * Shows a message in the host's status bar, until the returned
     * disposable is disposed (Monaco's `INotificationService.status`, used
     * by the symbol navigation: "Symbol 1 of 3, F12 for next"). Null: no
     * message.
     */
    public var onStatusMessage:Null<(message:String) -> IDisposable> = null;

    //#endregion
    // Links (step 7, cs7-rest-links)

    /**
     * Opens the links of the editors (Cmd+click on a detected link, `Open
     * Link`), before Cityscape does: returns true when it opened `uri`
     * (Monaco's contributed openers of its `IOpenerService`).
     * `fromUserGesture` is true for a click. Null, or false returned:
     * Cityscape opens `http:`, `https:` and `mailto:` links with the
     * platform (Ceramic's `openUrl`), runs `command:` links, and opens other
     * resources with `codeEditorService.openCodeEditor`.
     */
    public var openLink:Null<(uri:Uri, fromUserGesture:Bool) -> Bool> = null;

    var _openerService:Null<cityscape.view.services.OpenerService> = null;

    /**
     * Opens links (Monaco's `IOpenerService`), created on first use.
     */
    public var openerService(get, never):cityscape.view.services.OpenerService;
    function get_openerService():cityscape.view.services.OpenerService {
        if (_openerService == null) {
            _openerService = new cityscape.view.services.OpenerService(this);
        }
        return _openerService;
    }

    // Inlay hints and code lens (step 7, cs7-rest-inlay)

    var _inlayHintsCache:Null<cityscape.contrib.inlayHints.view.InlayHintsController.InlayHintsCache> = null;

    /**
     * The inlay hints of the models, shown at once when an editor shows a
     * model again (Monaco's `IInlayHintsCache` service).
     */
    public var inlayHintsCache(get, never):cityscape.contrib.inlayHints.view.InlayHintsController.InlayHintsCache;
    function get_inlayHintsCache():cityscape.contrib.inlayHints.view.InlayHintsController.InlayHintsCache {
        if (_inlayHintsCache == null) {
            _inlayHintsCache = new cityscape.contrib.inlayHints.view.InlayHintsController.InlayHintsCache();
        }
        return _inlayHintsCache;
    }

    var _codeLensCache:Null<cityscape.contrib.codelens.view.CodeLensCache> = null;

    /**
     * The code lenses of the models, shown at once when an editor shows a
     * model again (Monaco's `ICodeLensCache` service, in the
     * `storageService` of the context: `codeLensCache.saveState()` stores
     * it, Monaco does so when the window closes).
     */
    public var codeLensCache(get, never):cityscape.contrib.codelens.view.CodeLensCache;
    function get_codeLensCache():cityscape.contrib.codelens.view.CodeLensCache {
        if (_codeLensCache == null) {
            _codeLensCache = new cityscape.contrib.codelens.view.CodeLensCache(storageService);
        }
        return _codeLensCache;
    }

    /**
     * Cityscape addition: a line of text under the list of the suggest
     * widget, asked each time the list shows for a model (null or nothing
     * returned: no line). Monaco's status bar of the widget is not ported;
     * this lets a host say something about the list, such as that it may
     * be incomplete while a language server is still reading a project.
     */
    public var suggestNote:Null<(model:ITextModel) -> Null<String>> = null;

    // Snippets (step 7, cs7-rest-snip)

    /**
     * The labels of resources for the file variables of snippets
     * (`TM_FILEPATH`, `TM_DIRECTORY`, `RELATIVE_FILEPATH`; Monaco's
     * `ILabelService`). Monaco's standalone one by default: the file system
     * path of `file` URIs, the path of the others.
     */
    public var labelService:cityscape.platform.label.common.Label.ILabelService = new cityscape.standalone.StandaloneServices.StandaloneUriLabelService();

    /**
     * The workspace of the `WORKSPACE_NAME` and `WORKSPACE_FOLDER` variables
     * of snippets (Monaco's `IWorkspaceContextService`). Monaco's standalone
     * one by default: one folder, `inmemory://model/`.
     */
    public var workspaceContextService:cityscape.platform.workspace.common.Workspace.IWorkspaceContextService = new cityscape.standalone.StandaloneServices.StandaloneWorkspaceContextService();

    //#region inline completions (step 7, cs7-rest-inline)

    /**
     * Registers an inline completions provider
     * (`monaco.languages.registerInlineCompletionsProvider`).
     */
    public function registerInlineCompletionsProvider(languageSelector:cityscape.common.LanguageSelector, provider:cityscape.common.Languages.InlineCompletionsProvider):IDisposable {
        return languageFeaturesService.inlineCompletionsProvider.register(languageSelector, provider);
    }

    //#endregion

    // Semantic tokens and rename (step 7, cs7-rest-sem)

    var _semanticTokensStylingService:Null<cityscape.common.services.SemanticTokensStylingService> = null;

    /**
     * The styling of the semantic tokens of each provider in the current
     * theme (Monaco's `ISemanticTokensStylingService`), created on first use.
     */
    public var semanticTokensStylingService(get, never):cityscape.common.services.SemanticTokensStylingService;
    function get_semanticTokensStylingService():cityscape.common.services.SemanticTokensStylingService {
        if (_semanticTokensStylingService == null) {
            final themeService = this.themeService;
            _semanticTokensStylingService = new cityscape.common.services.SemanticTokensStylingService(
                cityscape.contrib.semanticTokens.view.DocumentSemanticTokens.DocumentSemanticTokensFeature.themeSourceOf(themeService),
                listener -> themeService.onDidColorThemeChange(_ -> listener()),
                languageService.languageIdCodec
            );
        }
        return _semanticTokensStylingService;
    }

    var _documentSemanticTokensFeature:Null<cityscape.contrib.semanticTokens.view.DocumentSemanticTokens.DocumentSemanticTokensFeature> = null;

    /**
     * The semantic coloring of the models of this context by the document
     * semantic tokens providers (Monaco's editor feature
     * `DocumentSemanticTokensFeature`), created with the editor extensions
     * (when the first editor of the context is created) or on first use.
     * Semantic tokens color a model while `editor.semanticHighlighting.enabled`
     * (`configurationService`) is true, or is `'configuredByTheme'` (the
     * default) and the theme has `semanticHighlighting`.
     */
    public var documentSemanticTokensFeature(get, never):cityscape.contrib.semanticTokens.view.DocumentSemanticTokens.DocumentSemanticTokensFeature;
    function get_documentSemanticTokensFeature():cityscape.contrib.semanticTokens.view.DocumentSemanticTokens.DocumentSemanticTokensFeature {
        if (_documentSemanticTokensFeature == null) {
            _documentSemanticTokensFeature = new cityscape.contrib.semanticTokens.view.DocumentSemanticTokens.DocumentSemanticTokensFeature(
                semanticTokensStylingService,
                modelService,
                cityscape.contrib.semanticTokens.view.DocumentSemanticTokens.DocumentSemanticTokensFeature.themeSourceOf(themeService),
                configurationService,
                languageFeaturesService
            );
        }
        return _documentSemanticTokensFeature;
    }

    /**
     * Gives a typed style to a decoration class name (`className`,
     * `inlineClassName`, `glyphMarginClassName`, `linesDecorationsClassName`,
     * `lineNumberClassName`, `marginClassName`, the class names of injected
     * text), for every editor of this context.
     */
    public function registerDecorationStyle(className:String, style:cityscape.common.DecorationStyle.IDecorationStyle):Void {
        decorationStyles.registerDecorationStyle(className, style);
    }

}

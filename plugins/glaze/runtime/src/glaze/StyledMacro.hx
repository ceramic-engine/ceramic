// Ported from gpui-pre-macros 0.3.10: src/styles.rs (tables and generators of the
// style helper methods) and gpui-pre 0.3.10: src/styled.rs (hand written methods)
// Original code Copyright 2022-2025 Zed Industries, Inc., licensed under Apache-2.0.
// Modified: translated from Rust procedural macros to a Haxe build macro for Ceramic. See NOTICE.md.
package glaze;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

using StringTools;

private typedef BoxPrefix = {
    prefix:String,
    autoAllowed:Bool,
    fields:Array<String>
}

private typedef Suffix = {
    suffix:String,
    /** `px:<value>`, `rems:<value>`, `relative:<value>` or `auto` */
    value:String
}
#end

/**
 * Generates the fluent style methods of `Styled` (GPUI's `gpui_macros`
 * `style_helpers!`, `margin_style_methods!`... plus the methods written by
 * hand in `styled.rs`), and the shared length constants of `StyledValues`.
 *
 * The about 900 methods are generated once, as `extern inline` static
 * extensions of `StyledMethods` (attached to every `Styled` with `@:using`):
 * they take the element and return it with its own type, produce no code of
 * their own, and each call site is inlined into a field assignment on
 * `style()`. Generating them on every class implementing `Styled` instead
 * would parse and type them again for each class, which made compilation
 * and completion very slow. Lengths of the predefined scales are shared
 * constants (`StyledValues`), so calling `gap2()` allocates nothing.
 *
 * Being static extensions, they need an explicit receiver inside a class
 * body (`this.flex()`, not `flex()`). A field of the class with the same
 * name takes precedence over the generated method.
 *
 * Names are converted to camelCase: `gap_2` -> `gap2`, `px_0p5` -> `px0p5`,
 * `w_full` -> `wFull`, `m_neg_2` -> `mNeg2`, `rounded_md` -> `roundedMd`.
 * An underscore is kept between two numbers: `w_1_2` -> `w1_2`.
 */
class StyledMacro {

    /**
     * Converts a Rust method name to camelCase, keeping an underscore between two numbers.
     */
    public static function camelCase(name:String):String {
        final parts = name.split('_');
        var result = parts[0];
        for (i in 1...parts.length) {
            final part = parts[i];
            if (part.length == 0)
                continue;
            final first = part.charCodeAt(0);
            final isDigit = first >= '0'.code && first <= '9'.code;
            if (isDigit) {
                final last = result.charCodeAt(result.length - 1);
                if (last >= '0'.code && last <= '9'.code) {
                    result += '_' + part;
                }
                else {
                    result += part;
                }
            }
            else {
                result += part.charAt(0).toUpperCase() + part.substr(1);
            }
        }
        return result;
    }

    #if macro

    static function boxStyleSuffixes():Array<Suffix> {
        return [
            {suffix: '0', value: 'px:0.0'},
            {suffix: '0p5', value: 'rems:0.125'},
            {suffix: '1', value: 'rems:0.25'},
            {suffix: '1p5', value: 'rems:0.375'},
            {suffix: '2', value: 'rems:0.5'},
            {suffix: '2p5', value: 'rems:0.625'},
            {suffix: '3', value: 'rems:0.75'},
            {suffix: '3p5', value: 'rems:0.875'},
            {suffix: '4', value: 'rems:1.0'},
            {suffix: '5', value: 'rems:1.25'},
            {suffix: '6', value: 'rems:1.5'},
            {suffix: '7', value: 'rems:1.75'},
            {suffix: '8', value: 'rems:2.0'},
            {suffix: '9', value: 'rems:2.25'},
            {suffix: '10', value: 'rems:2.5'},
            {suffix: '11', value: 'rems:2.75'},
            {suffix: '12', value: 'rems:3.0'},
            {suffix: '16', value: 'rems:4.0'},
            {suffix: '20', value: 'rems:5.0'},
            {suffix: '24', value: 'rems:6.0'},
            {suffix: '32', value: 'rems:8.0'},
            {suffix: '40', value: 'rems:10.0'},
            {suffix: '48', value: 'rems:12.0'},
            {suffix: '56', value: 'rems:14.0'},
            {suffix: '64', value: 'rems:16.0'},
            {suffix: '72', value: 'rems:18.0'},
            {suffix: '80', value: 'rems:20.0'},
            {suffix: '96', value: 'rems:24.0'},
            {suffix: '112', value: 'rems:28.0'},
            {suffix: '128', value: 'rems:32.0'},
            {suffix: 'auto', value: 'auto'},
            {suffix: 'px', value: 'px:1.0'},
            {suffix: 'full', value: 'relative:1.0'},
            {suffix: '1_2', value: 'relative:0.5'},
            {suffix: '1_3', value: 'relative:(1.0 / 3.0)'},
            {suffix: '2_3', value: 'relative:(2.0 / 3.0)'},
            {suffix: '1_4', value: 'relative:0.25'},
            {suffix: '2_4', value: 'relative:0.5'},
            {suffix: '3_4', value: 'relative:0.75'},
            {suffix: '1_5', value: 'relative:0.2'},
            {suffix: '2_5', value: 'relative:0.4'},
            {suffix: '3_5', value: 'relative:0.6'},
            {suffix: '4_5', value: 'relative:0.8'},
            {suffix: '1_6', value: 'relative:(1.0 / 6.0)'},
            {suffix: '5_6', value: 'relative:(5.0 / 6.0)'},
            {suffix: '1_12', value: 'relative:(1.0 / 12.0)'}
        ];
    }

    static function cornerSuffixes():Array<Suffix> {
        return [
            {suffix: 'none', value: 'px:0.0'},
            {suffix: 'xs', value: 'rems:0.125'},
            {suffix: 'sm', value: 'rems:0.25'},
            {suffix: 'md', value: 'rems:0.375'},
            {suffix: 'lg', value: 'rems:0.5'},
            {suffix: 'xl', value: 'rems:0.75'},
            {suffix: '2xl', value: 'rems:1.0'},
            {suffix: '3xl', value: 'rems:1.5'},
            {suffix: 'full', value: 'px:9999.0'}
        ];
    }

    static function borderSuffixes():Array<Suffix> {
        return [for (w in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 16, 20, 24, 32]) {suffix: '$w', value: 'px:$w.0'}];
    }

    static function marginPrefixes():Array<BoxPrefix> {
        return [
            {prefix: 'm', autoAllowed: true, fields: ['marginTop', 'marginBottom', 'marginLeft', 'marginRight']},
            {prefix: 'mt', autoAllowed: true, fields: ['marginTop']},
            {prefix: 'mb', autoAllowed: true, fields: ['marginBottom']},
            {prefix: 'my', autoAllowed: true, fields: ['marginTop', 'marginBottom']},
            {prefix: 'mx', autoAllowed: true, fields: ['marginLeft', 'marginRight']},
            {prefix: 'ml', autoAllowed: true, fields: ['marginLeft']},
            {prefix: 'mr', autoAllowed: true, fields: ['marginRight']}
        ];
    }

    static function paddingPrefixes():Array<BoxPrefix> {
        return [
            {prefix: 'p', autoAllowed: false, fields: ['paddingTop', 'paddingBottom', 'paddingLeft', 'paddingRight']},
            {prefix: 'pt', autoAllowed: false, fields: ['paddingTop']},
            {prefix: 'pb', autoAllowed: false, fields: ['paddingBottom']},
            {prefix: 'px', autoAllowed: false, fields: ['paddingLeft', 'paddingRight']},
            {prefix: 'py', autoAllowed: false, fields: ['paddingTop', 'paddingBottom']},
            {prefix: 'pl', autoAllowed: false, fields: ['paddingLeft']},
            {prefix: 'pr', autoAllowed: false, fields: ['paddingRight']}
        ];
    }

    static function positionPrefixes():Array<BoxPrefix> {
        return [
            {prefix: 'inset', autoAllowed: true, fields: ['insetTop', 'insetRight', 'insetBottom', 'insetLeft']},
            {prefix: 'top', autoAllowed: true, fields: ['insetTop']},
            {prefix: 'bottom', autoAllowed: true, fields: ['insetBottom']},
            {prefix: 'left', autoAllowed: true, fields: ['insetLeft']},
            {prefix: 'right', autoAllowed: true, fields: ['insetRight']}
        ];
    }

    static function boxPrefixes():Array<BoxPrefix> {
        return [
            {prefix: 'w', autoAllowed: true, fields: ['sizeWidth']},
            {prefix: 'h', autoAllowed: true, fields: ['sizeHeight']},
            {prefix: 'size', autoAllowed: true, fields: ['sizeWidth', 'sizeHeight']},
            {prefix: 'min_size', autoAllowed: true, fields: ['minSizeWidth', 'minSizeHeight']},
            {prefix: 'min_w', autoAllowed: true, fields: ['minSizeWidth']},
            {prefix: 'min_h', autoAllowed: true, fields: ['minSizeHeight']},
            {prefix: 'max_size', autoAllowed: true, fields: ['maxSizeWidth', 'maxSizeHeight']},
            {prefix: 'max_w', autoAllowed: true, fields: ['maxSizeWidth']},
            {prefix: 'max_h', autoAllowed: true, fields: ['maxSizeHeight']},
            {prefix: 'gap', autoAllowed: false, fields: ['gapWidth', 'gapHeight']},
            {prefix: 'gap_x', autoAllowed: false, fields: ['gapWidth']},
            {prefix: 'gap_y', autoAllowed: false, fields: ['gapHeight']}
        ];
    }

    static function cornerPrefixes():Array<BoxPrefix> {
        return [
            {prefix: 'rounded', autoAllowed: false, fields: ['cornerRadiusTopLeft', 'cornerRadiusTopRight', 'cornerRadiusBottomRight', 'cornerRadiusBottomLeft']},
            {prefix: 'rounded_t', autoAllowed: false, fields: ['cornerRadiusTopLeft', 'cornerRadiusTopRight']},
            {prefix: 'rounded_b', autoAllowed: false, fields: ['cornerRadiusBottomLeft', 'cornerRadiusBottomRight']},
            {prefix: 'rounded_r', autoAllowed: false, fields: ['cornerRadiusTopRight', 'cornerRadiusBottomRight']},
            {prefix: 'rounded_l', autoAllowed: false, fields: ['cornerRadiusTopLeft', 'cornerRadiusBottomLeft']},
            {prefix: 'rounded_tl', autoAllowed: false, fields: ['cornerRadiusTopLeft']},
            {prefix: 'rounded_tr', autoAllowed: false, fields: ['cornerRadiusTopRight']},
            {prefix: 'rounded_bl', autoAllowed: false, fields: ['cornerRadiusBottomLeft']},
            {prefix: 'rounded_br', autoAllowed: false, fields: ['cornerRadiusBottomRight']}
        ];
    }

    static function borderPrefixes():Array<BoxPrefix> {
        return [
            {prefix: 'border', autoAllowed: false, fields: ['borderWidthTop', 'borderWidthRight', 'borderWidthBottom', 'borderWidthLeft']},
            {prefix: 'border_t', autoAllowed: false, fields: ['borderWidthTop']},
            {prefix: 'border_b', autoAllowed: false, fields: ['borderWidthBottom']},
            {prefix: 'border_r', autoAllowed: false, fields: ['borderWidthRight']},
            {prefix: 'border_l', autoAllowed: false, fields: ['borderWidthLeft']},
            {prefix: 'border_x', autoAllowed: false, fields: ['borderWidthLeft', 'borderWidthRight']},
            {prefix: 'border_y', autoAllowed: false, fields: ['borderWidthTop', 'borderWidthBottom']}
        ];
    }

    /** Target type of a length constant */
    static inline final LENGTH = 'LENGTH';
    static inline final DEFINITE = 'DEFINITE';
    static inline final ABSOLUTE = 'ABSOLUTE';

    static function constantName(kind:String, scale:String, suffix:String, negate:Bool):String {
        return kind + '_' + scale + (negate ? '_NEG_' : '_') + suffix.toUpperCase();
    }

    /**
     * Haxe expression (source) of a scale value converted to the given kind.
     */
    static function valueSource(kind:String, value:String, negate:Bool):String {
        if (value == 'auto') {
            return 'glaze.Length.Auto';
        }
        final colon = value.indexOf(':');
        final unit = value.substr(0, colon);
        var number = value.substr(colon + 1);
        if (number.indexOf('.') == -1 && number.indexOf('e') == -1) number += '.0';
        final n = negate ? '-' + number : number;
        final absolute = switch unit {
            case 'px': 'glaze.AbsoluteLength.Pixels($n)';
            case 'rems': 'glaze.AbsoluteLength.Rems($n)';
            case _: null;
        }
        final definite = absolute != null ? 'glaze.DefiniteLength.Absolute($absolute)' : 'glaze.DefiniteLength.Fraction($n)';
        return switch kind {
            case 'ABSOLUTE': absolute;
            case 'DEFINITE': definite;
            case _: 'glaze.Length.Definite($definite)';
        }
    }

    static function typeOfKind(kind:String):ComplexType {
        return switch kind {
            case 'ABSOLUTE': macro :glaze.AbsoluteLength;
            case 'DEFINITE': macro :glaze.DefiniteLength;
            case _: macro :glaze.Length;
        }
    }

    /**
     * Build macro of `StyledValues`: one static constant per scale value and target type.
     */
    public static function buildValues():Array<Field> {
        final fields = Context.getBuildFields();
        final pos = Context.currentPos();
        final added = new Map<String, Bool>();

        function add(kind:String, scale:String, suffix:Suffix, negate:Bool):Void {
            final name = constantName(kind, scale, suffix.suffix, negate);
            if (added.exists(name))
                return;
            added.set(name, true);
            fields.push({
                name: name,
                access: [APublic, AStatic, AFinal],
                kind: FVar(typeOfKind(kind), Context.parseInlineString(valueSource(kind, suffix.value, negate), pos)),
                pos: pos
            });
        }

        for (suffix in boxStyleSuffixes()) {
            for (kind in [LENGTH, DEFINITE]) {
                if (suffix.value == 'auto' && kind != LENGTH)
                    continue;
                add(kind, 'BOX', suffix, false);
                if (suffix.value != 'auto') {
                    add(kind, 'BOX', suffix, true);
                }
            }
        }
        for (suffix in cornerSuffixes()) {
            add(ABSOLUTE, 'CORNER', suffix, false);
        }
        for (suffix in borderSuffixes()) {
            add(ABSOLUTE, 'BORDER', suffix, false);
        }

        return fields;
    }

    /**
     * Build macro of `StyledMethods`: adds the fluent style methods as
     * static extensions of any `Styled` (`self:T` in, `T` out).
     */
    public static function buildMethods():Array<Field> {
        final fields = Context.getBuildFields();
        final pos = Context.currentPos();

        final existing = new Map<String, Bool>();
        for (field in fields) existing.set(field.name, true);

        final selfType:ComplexType = TPath({pack: [], name: 'T'});
        final selfArg:FunctionArg = {name: 'self', type: selfType};
        final params:Array<TypeParamDecl> = [{name: 'T', constraints: [macro :glaze.Styled]}];

        // The documentation of GPUI's methods (`StyledReflection.json`, the table of the inspector), by method
        // name: it has the Tailwind link and the value of each method of a scale (`p4`: 16px, 1rem)
        final gpuiDocs = new Map<String, String>();
        final tableFile = haxe.io.Path.join([haxe.io.Path.directory(sys.FileSystem.fullPath(Context.getPosInfos(pos).file)), 'StyledReflection.json']);
        if (sys.FileSystem.exists(tableFile)) {
            Context.registerModuleDependency(Context.getLocalModule(), tableFile);
            final table:{methods:Array<Array<Dynamic>>, docs:Array<String>} = haxe.Json.parse(sys.io.File.getContent(tableFile));
            for (method in table.methods) {
                final docIndex:Int = method[1];
                gpuiDocs.set(camelCase(method[0]), table.docs[docIndex]);
            }
        }

        function addMethod(name:String, args:Array<FunctionArg>, body:String, ?doc:String, ownDoc:Bool = false):Void {
            if (existing.exists(name))
                return;
            existing.set(name, true);
            if (!ownDoc && gpuiDocs.exists(name))
                doc = gpuiDocs.get(name);
            final expr = Context.parseInlineString('{ final style:glaze.StyleRefinement = self.style(); ' + body + ' return self; }', pos);
            fields.push({
                name: name,
                doc: doc,
                access: [APublic, AStatic, AExtern, AInline],
                kind: FFun({args: [selfArg].concat(args), ret: selfType, expr: expr, params: params}),
                pos: pos
            });
        }

        function arg(name:String, type:ComplexType):FunctionArg {
            return {name: name, type: type};
        }

        // Generated setters (gpui_macros)

        // What a scale method sets, in words: the first paragraph of the GPUI documentation of a method
        // of the same prefix (`Sets the padding of the element. [Docs](...)`)
        function prefixDoc(prefix:BoxPrefix, suffixes:Array<Suffix>):Null<String> {
            for (suffix in suffixes) {
                final doc = gpuiDocs.get(camelCase(prefix.prefix + '_' + suffix.suffix));
                if (doc != null)
                    return doc.split('\n\n')[0];
            }
            return null;
        }

        // A scale value as it reads in CSS: `rems:0.25` -> `0.25rem`, `relative:0.5` -> `50%`
        function readableValue(value:String, negate:Bool):String {
            if (value == 'auto')
                return 'auto';
            final colon = value.indexOf(':');
            final unit = value.substr(0, colon);
            final number = value.substr(colon + 1);
            final sign = negate ? '-' : '';
            return switch unit {
                case 'px': sign + Std.string(Std.parseFloat(number)) + 'px';
                case 'rems': sign + Std.string(Std.parseFloat(number) * 16) + 'px (' + sign + Std.string(Std.parseFloat(number)) + 'rem)';
                case _ if (number.startsWith('(')):
                    final parts = number.substring(1, number.length - 1).split('/');
                    sign + Std.string(Std.int(Std.parseFloat(parts[0]))) + '/' + Std.string(Std.int(Std.parseFloat(parts[1])));
                case _: sign + Std.string(Math.round(Std.parseFloat(number) * 1000) / 10) + '%';
            }
        }

        function boxMethods(prefixes:Array<BoxPrefix>, suffixes:Array<Suffix>, scale:String, customType:String):Void {
            for (prefix in prefixes) {
                final kind = customType == 'auto' ? (prefix.autoAllowed ? LENGTH : DEFINITE) : customType;
                final intoType = switch kind {
                    case 'ABSOLUTE': macro :glaze.IntoAbsoluteLength;
                    case 'DEFINITE': macro :glaze.IntoDefiniteLength;
                    case _: macro :glaze.IntoLength;
                }
                final fieldType = switch kind {
                    case 'ABSOLUTE': 'glaze.AbsoluteLength';
                    case 'DEFINITE': 'glaze.DefiniteLength';
                    case _: 'glaze.Length';
                }
                final what = prefixDoc(prefix, suffixes);
                // Custom value setter
                var body = 'final value:$fieldType = length; ';
                for (field in prefix.fields) body += 'style.$field = value; ';
                final accepted = switch kind {
                    case 'ABSOLUTE': 'a number of pixels, `Pixels` or `Rems`';
                    case 'DEFINITE': 'a number of pixels, `Pixels`, `Rems` or a fraction of the parent (`DefiniteLength.Fraction`)';
                    case _: 'a number of pixels, `Pixels`, `Rems`, a fraction of the parent (`DefiniteLength.Fraction`) or `Length.Auto`';
                }
                addMethod(camelCase(prefix.prefix), [arg('length', intoType)], body,
                    (what != null ? what : 'Sets ${prefix.fields.join(", ")}.') + '\n\nTakes any length: $accepted.');

                for (suffix in suffixes) {
                    final isAuto = suffix.value == 'auto';
                    if (!isAuto || prefix.autoAllowed) {
                        var body = '';
                        for (field in prefix.fields) body += 'style.$field = glaze.StyledValues.${constantName(kind, scale, suffix.suffix, false)}; ';
                        addMethod(camelCase(prefix.prefix + '_' + suffix.suffix), [], body,
                            (what != null ? what : 'Sets ${prefix.fields.join(", ")}.') + '\n\n' + readableValue(suffix.value, false));
                    }
                    if (!isAuto && scale == 'BOX') {
                        var body = '';
                        for (field in prefix.fields) body += 'style.$field = glaze.StyledValues.${constantName(kind, scale, suffix.suffix, true)}; ';
                        // (GPUI documents the negative values without their sign)
                        addMethod(camelCase(prefix.prefix + '_neg_' + suffix.suffix), [], body,
                            (what != null ? what : 'Sets ${prefix.fields.join(", ")}.') + '\n\n' + readableValue(suffix.value, true), true);
                    }
                }
            }
        }

        boxMethods(boxPrefixes(), boxStyleSuffixes(), 'BOX', 'auto');
        boxMethods(cornerPrefixes(), cornerSuffixes(), 'CORNER', ABSOLUTE);
        boxMethods(marginPrefixes(), boxStyleSuffixes(), 'BOX', 'auto');
        boxMethods(paddingPrefixes(), boxStyleSuffixes(), 'BOX', 'auto');
        boxMethods(positionPrefixes(), boxStyleSuffixes(), 'BOX', 'auto');
        boxMethods(borderPrefixes(), borderSuffixes(), 'BORDER', ABSOLUTE);

        // visibility_style_methods!
        addMethod('visible', [], 'style.visibility = glaze.Visibility.Visible;', 'Sets the visibility of the element to `visible`.');
        addMethod('invisible', [], 'style.visibility = glaze.Visibility.Hidden;', 'Sets the visibility of the element to `hidden`.');

        // position_style_methods!
        addMethod('relative', [], 'style.position = glaze.Position.Relative;', 'Sets the position of the element to `relative`.');
        addMethod('absolute', [], 'style.position = glaze.Position.Absolute;', 'Sets the position of the element to `absolute`.');

        // overflow_style_methods!
        addMethod('overflowHidden', [], 'style.overflowX = glaze.Overflow.Hidden; style.overflowY = glaze.Overflow.Hidden;', 'Sets the behavior of content that overflows the container to be hidden.');
        addMethod('overflowXHidden', [], 'style.overflowX = glaze.Overflow.Hidden;', 'Sets the behavior of content that overflows the container on the X axis to be hidden.');
        addMethod('overflowYHidden', [], 'style.overflowY = glaze.Overflow.Hidden;', 'Sets the behavior of content that overflows the container on the Y axis to be hidden.');

        // cursor_style_methods!
        addMethod('cursor', [arg('cursor', macro :glaze.CursorStyle)], 'style.mouseCursor = cursor;', 'Set the cursor style when hovering over this element');
        for (entry in [
            ['default', 'Arrow'], ['pointer', 'PointingHand'], ['text', 'IBeam'], ['move', 'ClosedHand'],
            ['not_allowed', 'OperationNotAllowed'], ['context_menu', 'ContextualMenu'], ['crosshair', 'Crosshair'],
            ['vertical_text', 'IBeamCursorForVerticalLayout'], ['alias', 'DragLink'], ['copy', 'DragCopy'],
            ['no_drop', 'OperationNotAllowed'], ['grab', 'OpenHand'], ['grabbing', 'ClosedHand'],
            ['ew_resize', 'ResizeLeftRight'], ['ns_resize', 'ResizeUpDown'], ['nesw_resize', 'ResizeUpRightDownLeft'],
            ['nwse_resize', 'ResizeUpLeftDownRight'], ['col_resize', 'ResizeColumn'], ['row_resize', 'ResizeRow'],
            ['n_resize', 'ResizeUp'], ['e_resize', 'ResizeRight'], ['s_resize', 'ResizeDown'], ['w_resize', 'ResizeLeft']
        ]) {
            addMethod(camelCase('cursor_' + entry[0]), [], 'style.mouseCursor = glaze.CursorStyle.${entry[1]};', 'Sets the cursor style when hovering an element to `${entry[0]}`.');
        }

        // border_style_methods!
        addMethod('borderColor', [arg('borderColor', macro :glaze.IntoHsla)], 'style.borderColor = borderColor;', 'Sets the border color of the element.');

        // box_shadow_style_methods!
        addMethod('shadow', [arg('shadows', macro :Array<glaze.BoxShadow>)], 'style.boxShadow = shadows;', 'Sets the box shadow of the element.');
        addMethod('shadowNone', [], 'style.boxShadow = [];', 'Clears the box shadow of the element.');
        // Preset values are in `StyledValues.SHADOW_PRESETS`
        for (preset in ['2xs', 'xs', 'sm', 'md', 'lg', 'xl', '2xl']) {
            addMethod(camelCase('shadow_' + preset), [], 'style.boxShadow = glaze.StyledValues.shadowPreset("$preset");', 'Sets the box shadow of the element (`shadow-$preset`).');
        }

        // styled.rs (name, documentation when GPUI has none, body)
        final hand:Array<Array<String>> = [
            ['block', '', 'style.display = glaze.Display.Block;'],
            ['flex', '', 'style.display = glaze.Display.Flex;'],
            ['grid', '', 'style.display = glaze.Display.Grid;'],
            ['hidden', '', 'style.display = glaze.Display.None;'],
            ['whitespaceNormal', '', 'style.textStyle().whiteSpace = glaze.WhiteSpace.Normal;'],
            ['whitespaceNowrap', '', 'style.textStyle().whiteSpace = glaze.WhiteSpace.Nowrap;'],
            ['textEllipsis', '', 'style.textStyle().textOverflow = glaze.TextOverflow.Truncate(glaze.StyledValues.ELLIPSIS);'],
            ['textEllipsisStart', '', 'style.textStyle().textOverflow = glaze.TextOverflow.TruncateStart(glaze.StyledValues.ELLIPSIS);'],
            ['textEllipsisMiddle', '', 'style.textStyle().textOverflow = glaze.TextOverflow.TruncateMiddle(glaze.StyledValues.ELLIPSIS);'],
            // Port additions without GPUI equivalent: Tailwind's letter spacings (`TextStyle.letterSpacing`)
            ['trackingTighter', 'Sets the letter spacing of the text to `tracking-tighter` (-0.05em). [Docs](https://tailwindcss.com/docs/letter-spacing)', 'style.textStyle().letterSpacing = glaze.StyledValues.TRACKING_TIGHTER;'],
            ['trackingTight', 'Sets the letter spacing of the text to `tracking-tight` (-0.025em). [Docs](https://tailwindcss.com/docs/letter-spacing)', 'style.textStyle().letterSpacing = glaze.StyledValues.TRACKING_TIGHT;'],
            ['trackingNormal', 'Sets the letter spacing of the text to `tracking-normal` (0em). [Docs](https://tailwindcss.com/docs/letter-spacing)', 'style.textStyle().letterSpacing = glaze.StyledValues.TRACKING_NORMAL;'],
            ['trackingWide', 'Sets the letter spacing of the text to `tracking-wide` (0.025em). [Docs](https://tailwindcss.com/docs/letter-spacing)', 'style.textStyle().letterSpacing = glaze.StyledValues.TRACKING_WIDE;'],
            ['trackingWider', 'Sets the letter spacing of the text to `tracking-wider` (0.05em). [Docs](https://tailwindcss.com/docs/letter-spacing)', 'style.textStyle().letterSpacing = glaze.StyledValues.TRACKING_WIDER;'],
            ['trackingWidest', 'Sets the letter spacing of the text to `tracking-widest` (0.1em). [Docs](https://tailwindcss.com/docs/letter-spacing)', 'style.textStyle().letterSpacing = glaze.StyledValues.TRACKING_WIDEST;'],
            ['textLeft', '', 'style.textStyle().textAlign = glaze.TextAlign.Left;'],
            ['textCenter', '', 'style.textStyle().textAlign = glaze.TextAlign.Center;'],
            ['textRight', '', 'style.textStyle().textAlign = glaze.TextAlign.Right;'],
            ['truncate', '', 'style.overflowX = glaze.Overflow.Hidden; style.overflowY = glaze.Overflow.Hidden; style.textStyle().whiteSpace = glaze.WhiteSpace.Nowrap; style.textStyle().textOverflow = glaze.TextOverflow.Truncate(glaze.StyledValues.ELLIPSIS);'],
            ['flexCol', '', 'style.flexDirection = glaze.FlexDirection.Column;'],
            ['flexColReverse', '', 'style.flexDirection = glaze.FlexDirection.ColumnReverse;'],
            ['flexRow', '', 'style.flexDirection = glaze.FlexDirection.Row;'],
            ['flexRowReverse', '', 'style.flexDirection = glaze.FlexDirection.RowReverse;'],
            ['flex1', '', 'style.flexGrow = 1.0; style.flexShrink = 1.0; style.flexBasis = glaze.StyledValues.LENGTH_RELATIVE_ZERO;'],
            ['flexAuto', '', 'style.flexGrow = 1.0; style.flexShrink = 1.0; style.flexBasis = glaze.Length.Auto;'],
            ['flexInitial', '', 'style.flexGrow = 0.0; style.flexShrink = 1.0; style.flexBasis = glaze.Length.Auto;'],
            ['flexNone', '', 'style.flexGrow = 0.0; style.flexShrink = 0.0; style.flexBasis = glaze.Length.Auto;'],
            ['flexGrow0', '', 'style.flexGrow = 0.0;'],
            ['flexGrow1', '', 'style.flexGrow = 1.0;'],
            ['flexShrink0', '', 'style.flexShrink = 0.0;'],
            ['flexShrink1', '', 'style.flexShrink = 1.0;'],
            ['flexWrap', '', 'style.flexWrap = glaze.FlexWrap.Wrap;'],
            ['flexWrapReverse', '', 'style.flexWrap = glaze.FlexWrap.WrapReverse;'],
            ['flexNowrap', '', 'style.flexWrap = glaze.FlexWrap.NoWrap;'],
            ['itemsStart', '', 'style.alignItems = glaze.AlignItems.FlexStart;'],
            ['itemsEnd', '', 'style.alignItems = glaze.AlignItems.FlexEnd;'],
            ['itemsCenter', '', 'style.alignItems = glaze.AlignItems.Center;'],
            ['itemsBaseline', '', 'style.alignItems = glaze.AlignItems.Baseline;'],
            ['itemsStretch', '', 'style.alignItems = glaze.AlignItems.Stretch;'],
            ['selfStart', '', 'style.alignSelf = glaze.AlignItems.Start;'],
            ['selfEnd', '', 'style.alignSelf = glaze.AlignItems.End;'],
            ['selfFlexStart', '', 'style.alignSelf = glaze.AlignItems.FlexStart;'],
            ['selfFlexEnd', '', 'style.alignSelf = glaze.AlignItems.FlexEnd;'],
            ['selfCenter', '', 'style.alignSelf = glaze.AlignItems.Center;'],
            ['selfBaseline', '', 'style.alignSelf = glaze.AlignItems.Baseline;'],
            ['selfStretch', '', 'style.alignSelf = glaze.AlignItems.Stretch;'],
            ['justifyStart', '', 'style.justifyContent = glaze.AlignContent.Start;'],
            ['justifyEnd', '', 'style.justifyContent = glaze.AlignContent.End;'],
            ['justifyCenter', '', 'style.justifyContent = glaze.AlignContent.Center;'],
            ['justifyBetween', '', 'style.justifyContent = glaze.AlignContent.SpaceBetween;'],
            ['justifyAround', '', 'style.justifyContent = glaze.AlignContent.SpaceAround;'],
            ['justifyEvenly', '', 'style.justifyContent = glaze.AlignContent.SpaceEvenly;'],
            ['contentNormal', '', 'style.unset(glaze.StyleRefinement.ALIGN_CONTENT);'],
            ['contentCenter', '', 'style.alignContent = glaze.AlignContent.Center;'],
            ['contentStart', '', 'style.alignContent = glaze.AlignContent.FlexStart;'],
            ['contentEnd', '', 'style.alignContent = glaze.AlignContent.FlexEnd;'],
            ['contentBetween', '', 'style.alignContent = glaze.AlignContent.SpaceBetween;'],
            ['contentAround', '', 'style.alignContent = glaze.AlignContent.SpaceAround;'],
            ['contentEvenly', '', 'style.alignContent = glaze.AlignContent.SpaceEvenly;'],
            ['contentStretch', '', 'style.alignContent = glaze.AlignContent.Stretch;'],
            ['aspectSquare', '', 'style.aspectRatio = 1.0;'],
            ['borderDashed', '', 'style.borderStyle = glaze.scene.BorderStyle.Dashed;'],
            ['textXs', '', 'style.textStyle().fontSize = glaze.StyledValues.TEXT_XS;'],
            ['textSm', '', 'style.textStyle().fontSize = glaze.StyledValues.TEXT_SM;'],
            ['textBase', '', 'style.textStyle().fontSize = glaze.StyledValues.TEXT_BASE;'],
            ['textLg', '', 'style.textStyle().fontSize = glaze.StyledValues.TEXT_LG;'],
            ['textXl', '', 'style.textStyle().fontSize = glaze.StyledValues.TEXT_XL;'],
            ['text2xl', '', 'style.textStyle().fontSize = glaze.StyledValues.TEXT_2XL;'],
            ['text3xl', '', 'style.textStyle().fontSize = glaze.StyledValues.TEXT_3XL;'],
            ['italic', '', 'style.textStyle().fontStyle = glaze.FontStyle.Italic;'],
            ['notItalic', '', 'style.textStyle().fontStyle = glaze.FontStyle.Normal;'],
            ['underline', '', 'style.textStyle().underline = new glaze.UnderlineStyle(1.0);'],
            ['lineThrough', '', 'style.textStyle().strikethrough = new glaze.StrikethroughStyle(1.0);'],
            ['textDecorationNone', '', 'style.textStyle().underline = null;'],
            ['textDecorationSolid', '', 'glaze.StyledValues.underlineOf(style).wavy = false;'],
            ['textDecorationWavy', '', 'glaze.StyledValues.underlineOf(style).wavy = true;'],
            ['textDecoration0', '', 'glaze.StyledValues.underlineOf(style).thickness = 0.0;'],
            ['textDecoration1', '', 'glaze.StyledValues.underlineOf(style).thickness = 1.0;'],
            ['textDecoration2', '', 'glaze.StyledValues.underlineOf(style).thickness = 2.0;'],
            ['textDecoration4', '', 'glaze.StyledValues.underlineOf(style).thickness = 4.0;'],
            ['textDecoration8', '', 'glaze.StyledValues.underlineOf(style).thickness = 8.0;'],
            ['colStartAuto', '', 'style.gridLocationMut().columnStart = glaze.GridPlacement.Auto;'],
            ['colEndAuto', '', 'style.gridLocationMut().columnEnd = glaze.GridPlacement.Auto;'],
            ['colSpanFull', '', 'final location = style.gridLocationMut(); location.columnStart = glaze.GridPlacement.Line(1); location.columnEnd = glaze.GridPlacement.Line(-1);'],
            ['rowStartAuto', '', 'style.gridLocationMut().rowStart = glaze.GridPlacement.Auto;'],
            ['rowEndAuto', '', 'style.gridLocationMut().rowEnd = glaze.GridPlacement.Auto;'],
            ['rowSpanFull', '', 'final location = style.gridLocationMut(); location.rowStart = glaze.GridPlacement.Line(1); location.rowEnd = glaze.GridPlacement.Line(-1);'],
            ['debug', 'Draws a red debugging outline around this element.', 'style.debug = true;'],
            ['debugBelow', 'Draws a red debugging outline around this element and all of its conforming children.', 'style.debugBelow = true;']
        ];
        for (entry in hand) {
            addMethod(entry[0], [], entry[2], entry[1] != '' ? entry[1] : null);
        }

        final handWithArgs:Array<{name:String, doc:String, args:Array<FunctionArg>, body:String}> = [
            {name: 'scrollbarWidth', doc: 'Sets the width of the scrollbars of the element.', args: [arg('width', macro :glaze.IntoAbsoluteLength)], body: 'style.scrollbarWidth = width;'},
            {name: 'textOverflow', doc: 'Sets how text that overflows the element is cut: truncated with an ellipsis at its end, start or middle. [Docs](https://tailwindcss.com/docs/text-overflow)', args: [arg('overflow', macro :glaze.TextOverflow)], body: 'style.textStyle().textOverflow = overflow;'},
            {name: 'textAlign', doc: 'Sets the horizontal alignment of the text. [Docs](https://tailwindcss.com/docs/text-align)', args: [arg('align', macro :glaze.TextAlign)], body: 'style.textStyle().textAlign = align;'},
            {name: 'lineClamp', doc: 'Limits the text to the given number of lines, hiding what overflows. [Docs](https://tailwindcss.com/docs/line-clamp)', args: [arg('lines', macro :Int)], body: 'style.textStyle().lineClamp = lines; style.overflowX = glaze.Overflow.Hidden; style.overflowY = glaze.Overflow.Hidden;'},
            {name: 'flexBasis', doc: 'Sets the initial size of the element along the main axis of its flex container. [Docs](https://tailwindcss.com/docs/flex-basis)', args: [arg('basis', macro :glaze.IntoLength)], body: 'style.flexBasis = basis;'},
            {name: 'flexGrow', doc: 'Sets how much the element grows to fill the free space of its flex container. [Docs](https://tailwindcss.com/docs/flex-grow)', args: [arg('grow', macro :Float)], body: 'style.flexGrow = grow;'},
            {name: 'flexShrink', doc: 'Sets how much the element shrinks when its flex container lacks space. [Docs](https://tailwindcss.com/docs/flex-shrink)', args: [arg('shrink', macro :Float)], body: 'style.flexShrink = shrink;'},
            {name: 'aspectRatio', doc: 'Sets the ratio of the width to the height of the element. [Docs](https://tailwindcss.com/docs/aspect-ratio)', args: [arg('ratio', macro :Float)], body: 'style.aspectRatio = ratio;'},
            {name: 'bg', doc: 'Sets the background of the element: a color (`Hsla`, `Rgba`) or a `Background` (gradient, pattern). [Docs](https://tailwindcss.com/docs/background-color)', args: [arg('fill', macro :glaze.IntoBackground)], body: 'style.background = fill;'},
            {name: 'textColor', doc: 'Sets the color of the text. [Docs](https://tailwindcss.com/docs/color)', args: [arg('color', macro :glaze.IntoHsla)], body: 'style.textStyle().color = color;'},
            {name: 'fontWeight', doc: 'Sets the weight of the font. [Docs](https://tailwindcss.com/docs/font-weight)', args: [arg('weight', macro :glaze.FontWeight)], body: 'style.textStyle().fontWeight = weight;'},
            {name: 'textBg', doc: 'Sets the background color drawn behind the text.', args: [arg('bg', macro :glaze.IntoHsla)], body: 'style.textStyle().backgroundColor = bg;'},
            {name: 'textSize', doc: 'Sets the size of the text: a number of pixels, `Pixels` or `Rems`. [Docs](https://tailwindcss.com/docs/font-size)', args: [arg('size', macro :glaze.IntoAbsoluteLength)], body: 'style.textStyle().fontSize = size;'},
            {name: 'textDecorationColor', doc: 'Sets the color of the underline of the text. [Docs](https://tailwindcss.com/docs/text-decoration-color)', args: [arg('color', macro :glaze.IntoHsla)], body: 'glaze.StyledValues.underlineOf(style).color = color;'},
            {name: 'fontFamily', doc: 'Sets the font family of the text. [Docs](https://tailwindcss.com/docs/font-family)', args: [arg('familyName', macro :String)], body: 'style.textStyle().fontFamily = familyName;'},
            {name: 'lineHeight', doc: 'Sets the height of a line of text: pixels, rems, or a multiple of the font size (`DefiniteLength.Fraction`). [Docs](https://tailwindcss.com/docs/line-height)', args: [arg('lineHeight', macro :glaze.IntoDefiniteLength)], body: 'style.textStyle().lineHeight = lineHeight;'},
            // Port addition: pixels, rems, or `relative(em)` of the font size
            {name: 'letterSpacing', doc: 'Sets the space added between letters: pixels, rems, or a fraction of the font size (`DefiniteLength.Fraction`, in em). [Docs](https://tailwindcss.com/docs/letter-spacing)', args: [arg('spacing', macro :glaze.IntoDefiniteLength)], body: 'style.textStyle().letterSpacing = spacing;'},
            {name: 'opacity', doc: 'Sets the opacity of the element and its children, from 0 (invisible) to 1 (opaque). [Docs](https://tailwindcss.com/docs/opacity)', args: [arg('opacity', macro :Float)], body: 'style.opacity = opacity;'},
            {name: 'gridCols', doc: 'Sets the number of columns of the grid, of equal size, which may shrink to 0 (`repeat(n, minmax(0, 1fr))`). [Docs](https://tailwindcss.com/docs/grid-template-columns)', args: [arg('cols', macro :Int)], body: 'style.gridCols = new glaze.GridTemplate(cols, glaze.GridTemplateMinSize.Zero);'},
            {name: 'gridColsMinContent', doc: 'Sets the number of columns of the grid, of equal size, each at least the min content of its cells (`repeat(n, minmax(min-content, 1fr))`). [Docs](https://tailwindcss.com/docs/grid-template-columns)', args: [arg('cols', macro :Int)], body: 'style.gridCols = new glaze.GridTemplate(cols, glaze.GridTemplateMinSize.MinContent);'},
            {name: 'gridColsMaxContent', doc: 'Sets the number of columns of the grid, of equal size, each at least the max content of its cells (`repeat(n, minmax(max-content, 1fr))`). [Docs](https://tailwindcss.com/docs/grid-template-columns)', args: [arg('cols', macro :Int)], body: 'style.gridCols = new glaze.GridTemplate(cols, glaze.GridTemplateMinSize.MaxContent);'},
            {name: 'gridRows', doc: 'Sets the number of rows of the grid, of equal size, which may shrink to 0 (`repeat(n, minmax(0, 1fr))`). [Docs](https://tailwindcss.com/docs/grid-template-rows)', args: [arg('rows', macro :Int)], body: 'style.gridRows = new glaze.GridTemplate(rows, glaze.GridTemplateMinSize.Zero);'},
            {name: 'gridRowsMinContent', doc: 'Sets the number of rows of the grid, of equal size, each at least the min content of its cells (`repeat(n, minmax(min-content, 1fr))`). [Docs](https://tailwindcss.com/docs/grid-template-rows)', args: [arg('rows', macro :Int)], body: 'style.gridRows = new glaze.GridTemplate(rows, glaze.GridTemplateMinSize.MinContent);'},
            {name: 'gridRowsMaxContent', doc: 'Sets the number of rows of the grid, of equal size, each at least the max content of its cells (`repeat(n, minmax(max-content, 1fr))`). [Docs](https://tailwindcss.com/docs/grid-template-rows)', args: [arg('rows', macro :Int)], body: 'style.gridRows = new glaze.GridTemplate(rows, glaze.GridTemplateMinSize.MaxContent);'},
            // Port addition without GPUI equivalent: the element and its children drawn moved and scaled
            {name: 'transformation', doc: 'Moves and scales the element and its children when they are drawn, without changing the layout (translation and scale only).', args: [arg('transformation', macro :glaze.Transformation)], body: 'style.transformation = transformation;'},
            // Port additions without GPUI equivalent: explicit track lists (`GridTrack`)
            {name: 'gridTemplateCols', doc: 'Sets the columns of the grid from a list of tracks (`GridTrack`), each with its own size (CSS `grid-template-columns: 140px 1fr`). [Docs](https://tailwindcss.com/docs/grid-template-columns)', args: [arg('tracks', macro :Array<glaze.GridTrack>)], body: 'style.gridCols = glaze.GridTemplate.ofTracks(tracks);'},
            {name: 'gridTemplateRows', doc: 'Sets the rows of the grid from a list of tracks (`GridTrack`), each with its own size (CSS `grid-template-rows: 140px 1fr`). [Docs](https://tailwindcss.com/docs/grid-template-rows)', args: [arg('tracks', macro :Array<glaze.GridTrack>)], body: 'style.gridRows = glaze.GridTemplate.ofTracks(tracks);'},
            {name: 'colStart', doc: 'Makes the element start at the given column line of the grid. [Docs](https://tailwindcss.com/docs/grid-column)', args: [arg('start', macro :Int)], body: 'style.gridLocationMut().columnStart = glaze.GridPlacement.Line(start);'},
            {name: 'colEnd', doc: 'Makes the element end at the given column line of the grid. [Docs](https://tailwindcss.com/docs/grid-column)', args: [arg('end', macro :Int)], body: 'style.gridLocationMut().columnEnd = glaze.GridPlacement.Line(end);'},
            {name: 'colSpan', doc: 'Makes the element span the given number of columns of the grid. [Docs](https://tailwindcss.com/docs/grid-column)', args: [arg('span', macro :Int)], body: 'final location = style.gridLocationMut(); location.columnStart = glaze.GridPlacement.Span(span); location.columnEnd = glaze.GridPlacement.Span(span);'},
            {name: 'rowStart', doc: 'Makes the element start at the given row line of the grid. [Docs](https://tailwindcss.com/docs/grid-row)', args: [arg('start', macro :Int)], body: 'style.gridLocationMut().rowStart = glaze.GridPlacement.Line(start);'},
            {name: 'rowEnd', doc: 'Makes the element end at the given row line of the grid. [Docs](https://tailwindcss.com/docs/grid-row)', args: [arg('end', macro :Int)], body: 'style.gridLocationMut().rowEnd = glaze.GridPlacement.Line(end);'},
            {name: 'rowSpan', doc: 'Makes the element span the given number of rows of the grid. [Docs](https://tailwindcss.com/docs/grid-row)', args: [arg('span', macro :Int)], body: 'final location = style.gridLocationMut(); location.rowStart = glaze.GridPlacement.Span(span); location.rowEnd = glaze.GridPlacement.Span(span);'}
        ];
        for (entry in handWithArgs) {
            addMethod(entry.name, entry.args, entry.body, entry.doc);
        }

        // Rust `text_style(&mut self) -> &mut TextStyleRefinement` (not fluent)
        if (!existing.exists('textStyle')) {
            fields.push({
                name: 'textStyle',
                doc: 'Returns the text style refinement of this element, created on first use.',
                access: [APublic, AStatic, AExtern, AInline],
                kind: FFun({args: [selfArg], ret: macro :glaze.TextStyleRefinement, expr: macro return self.style().textStyle(), params: params}),
                pos: pos
            });
        }

        return fields;
    }

    #end

}

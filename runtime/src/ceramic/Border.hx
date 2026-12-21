package ceramic;

using ceramic.Extensions;

/**
 * A rectangle visual that display a border
 */
@schema
class Border extends Mesh {

    @:noCompletion public var autoComputeVertices(default,set):Bool = true;
    inline function set_autoComputeVertices(autoComputeVertices:Bool):Bool {
        if (this.autoComputeVertices == autoComputeVertices) return autoComputeVertices;
        this.autoComputeVertices = autoComputeVertices;
        if (autoComputeVertices) {
            computeVertices();
        }
        return autoComputeVertices;
    }

    @:noCompletion public var autoComputeColors(default,set):Bool = true;
    inline function set_autoComputeColors(autoComputeColors:Bool):Bool {
        if (this.autoComputeColors == autoComputeColors) return autoComputeColors;
        this.autoComputeColors = autoComputeColors;
        if (autoComputeColors) {
            computeColors();
        }
        return autoComputeColors;
    }

    override function set_width(width:Float):Float {
        super.set_width(width);
        if (autoComputeVertices) computeVertices();
        return width;
    }

    override function set_height(height:Float):Float {
        super.set_height(height);
        if (autoComputeVertices) computeVertices();
        return height;
    }

    /**
     * Position of the border relative to the rectangle bounds.
     * Can be INSIDE, OUTSIDE, or CENTERED.
     */
    @field({ "default": 'inside', editor: { group: 'Shape', label: 'Stroke', choices: ['inside', 'middle', 'outside'] } }) public var borderPosition(default,set):BorderPosition = INSIDE;
    inline function set_borderPosition(borderPosition:BorderPosition):BorderPosition {
        if (this.borderPosition == borderPosition) return borderPosition;
        this.borderPosition = borderPosition;
        if (autoComputeVertices) computeVertices();
        return borderPosition;
    }

    /**
     * Default size of all borders in pixels.
     * Individual border sizes override this value.
     */
    @field({ "default": 1, min: 0, editor: { group: 'Shape', label: 'Thickness', animatable: true } }) public var borderSize(default,set):Float = 1;
    inline function set_borderSize(borderSize:Float):Float {
        if (this.borderSize == borderSize) return borderSize;
        this.borderSize = borderSize;
        if (autoComputeVertices) computeVertices();
        return borderSize;
    }

    /**
     * Size of the top border in pixels.
     * Set to -1 to use the default borderSize.
     */
    public var borderTopSize(default,set):Float = -1;
    inline function set_borderTopSize(borderTopSize:Float):Float {
        if (this.borderTopSize == borderTopSize) return borderTopSize;
        this.borderTopSize = borderTopSize;
        if (autoComputeVertices) computeVertices();
        return borderTopSize;
    }

    /**
     * Size of the bottom border in pixels.
     * Set to -1 to use the default borderSize.
     */
    public var borderBottomSize(default,set):Float = -1;
    inline function set_borderBottomSize(borderBottomSize:Float):Float {
        if (this.borderBottomSize == borderBottomSize) return borderBottomSize;
        this.borderBottomSize = borderBottomSize;
        if (autoComputeVertices) computeVertices();
        return borderBottomSize;
    }

    /**
     * Size of the left border in pixels.
     * Set to -1 to use the default borderSize.
     */
    public var borderLeftSize(default,set):Float = -1;
    inline function set_borderLeftSize(borderLeftSize:Float):Float {
        if (this.borderLeftSize == borderLeftSize) return borderLeftSize;
        this.borderLeftSize = borderLeftSize;
        if (autoComputeVertices) computeVertices();
        return borderLeftSize;
    }

    /**
     * Size of the right border in pixels.
     * Set to -1 to use the default borderSize.
     */
    public var borderRightSize(default,set):Float = -1;
    inline function set_borderRightSize(borderRightSize:Float):Float {
        if (this.borderRightSize == borderRightSize) return borderRightSize;
        this.borderRightSize = borderRightSize;
        if (autoComputeVertices) computeVertices();
        return borderRightSize;
    }

    /**
     * Default color for all borders.
     * Individual border colors override this value.
     */
    @field({ "default": 8421504, editor: { group: 'Shape', label: 'Color', animatable: true } }) public var borderColor(default,set):Color = Color.GRAY;
    inline function set_borderColor(borderColor:Color):Color {
        if (this.borderColor == borderColor) return borderColor;
        this.borderColor = borderColor;
        if (autoComputeColors) computeColors();
        return borderColor;
    }

    /**
     * Color of the top border.
     * Set to Color.NONE to use the default borderColor.
     */
    public var borderTopColor(default,set):Color = Color.NONE;
    inline function set_borderTopColor(borderTopColor:Color):Color {
        if (this.borderTopColor == borderTopColor) return borderTopColor;
        this.borderTopColor = borderTopColor;
        if (autoComputeColors) computeColors();
        return borderTopColor;
    }

    /**
     * Color of the bottom border.
     * Set to Color.NONE to use the default borderColor.
     */
    public var borderBottomColor(default,set):Color = Color.NONE;
    inline function set_borderBottomColor(borderBottomColor:Color):Color {
        if (this.borderBottomColor == borderBottomColor) return borderBottomColor;
        this.borderBottomColor = borderBottomColor;
        if (autoComputeColors) computeColors();
        return borderBottomColor;
    }

    /**
     * Color of the left border.
     * Set to Color.NONE to use the default borderColor.
     */
    public var borderLeftColor(default,set):Color = Color.NONE;
    inline function set_borderLeftColor(borderLeftColor:Color):Color {
        if (this.borderLeftColor == borderLeftColor) return borderLeftColor;
        this.borderLeftColor = borderLeftColor;
        if (autoComputeColors) computeColors();
        return borderLeftColor;
    }

    /**
     * Color of the right border.
     * Set to Color.NONE to use the default borderColor.
     */
    public var borderRightColor(default,set):Color = Color.NONE;
    inline function set_borderRightColor(borderRightColor:Color):Color {
        if (this.borderRightColor == borderRightColor) return borderRightColor;
        this.borderRightColor = borderRightColor;
        if (autoComputeColors) computeColors();
        return borderRightColor;
    }

    /**
     * Create a new Border visual.
     */
    public function new() {

        super();

        colorMapping = MeshColorMapping.INDICES;

        vertices = [
            0, 0,
            0, 0,
            0, 0,
            0, 0,
            0, 0,
            0, 0,
            0, 0,
            0, 0
        ];

        indices = [
            // Top border
            0, 1, 2,
            2, 1, 3,
            // Right border
            3, 1, 5,
            5, 1, 7,
            // Bottom border
            4, 5, 6,
            6, 5, 7,
            // Left border
            0, 2, 6,
            6, 2, 4
        ];

        colors = [
            // Top border
            0, 0, 0,
            0, 0, 0,
            // Right border
            0, 0, 0,
            0, 0, 0,
            // Bottom border
            0, 0, 0,
            0, 0, 0,
            // Left border
            0, 0, 0,
            0, 0, 0
        ];

        computeVertices();

    }

    /**
     * Compute and update the colors for each border segment.
     * Uses individual border colors if set, otherwise falls back to borderColor.
     */
    function computeColors() {

        var topColor = new AlphaColor(borderTopColor != Color.NONE ? borderTopColor : borderColor);
        var bottomColor = new AlphaColor(borderBottomColor != Color.NONE ? borderBottomColor : borderColor);
        var leftColor = new AlphaColor(borderLeftColor != Color.NONE ? borderLeftColor : borderColor);
        var rightColor = new AlphaColor(borderRightColor != Color.NONE ? borderRightColor : borderColor);

        colors.unsafeSet(0, topColor);
        colors.unsafeSet(1, topColor);
        colors.unsafeSet(2, topColor);
        colors.unsafeSet(3, topColor);
        colors.unsafeSet(4, topColor);
        colors.unsafeSet(5, topColor);

        colors.unsafeSet(6, rightColor);
        colors.unsafeSet(7, rightColor);
        colors.unsafeSet(8, rightColor);
        colors.unsafeSet(9, rightColor);
        colors.unsafeSet(10, rightColor);
        colors.unsafeSet(11, rightColor);

        colors.unsafeSet(12, bottomColor);
        colors.unsafeSet(13, bottomColor);
        colors.unsafeSet(14, bottomColor);
        colors.unsafeSet(15, bottomColor);
        colors.unsafeSet(16, bottomColor);
        colors.unsafeSet(17, bottomColor);

        colors.unsafeSet(18, leftColor);
        colors.unsafeSet(19, leftColor);
        colors.unsafeSet(20, leftColor);
        colors.unsafeSet(21, leftColor);
        colors.unsafeSet(22, leftColor);
        colors.unsafeSet(23, leftColor);

    }

    /**
     * Compute and update the vertices for the border mesh.
     * Takes into account border sizes and position (inside, outside, centered).
     */
    function computeVertices() {

        var outer = 0.5;
        var inner = 0.5;

        if (borderPosition == OUTSIDE) {
            outer = 1.0;
            inner = 0.0;
        }
        else if (borderPosition == INSIDE) {
            outer = 0.0;
            inner = 1.0;
        }

        var leftSize = borderLeftSize >= 0 ? borderLeftSize : borderSize;
        var leftOuter = outer * leftSize;
        var leftInner = inner * leftSize;

        var topSize = borderTopSize >= 0 ? borderTopSize : borderSize;
        var topOuter = outer * topSize;
        var topInner = inner * topSize;

        var rightSize = borderRightSize >= 0 ? borderRightSize : borderSize;
        var rightOuter = outer * rightSize;
        var rightInner = inner * rightSize;

        var bottomSize = borderBottomSize >= 0 ? borderBottomSize : borderSize;
        var bottomOuter = outer * bottomSize;
        var bottomInner = inner * bottomSize;

        var w = width;
        var h = height;
        var tmp:Float;

        // 0
        vertices.unsafeSet(0, -leftOuter);
        vertices.unsafeSet(1, -topOuter);
        // 1
        tmp = w + rightOuter;
        vertices.unsafeSet(2, tmp);
        vertices.unsafeSet(3, -topOuter);
        // 2
        vertices.unsafeSet(4, leftInner);
        vertices.unsafeSet(5, topInner);
        // 3
        tmp = w - rightInner;
        vertices.unsafeSet(6, tmp);
        vertices.unsafeSet(7, topInner);

        // 4
        vertices.unsafeSet(8, leftInner);
        tmp = h - bottomInner;
        vertices.unsafeSet(9, tmp);
        // 5
        tmp = w - rightInner;
        vertices.unsafeSet(10, tmp);
        tmp = h - bottomInner;
        vertices.unsafeSet(11, tmp);
        // 6
        vertices.unsafeSet(12, -leftOuter);
        tmp = h + bottomOuter;
        vertices.unsafeSet(13, tmp);
        // 7
        tmp = w + rightOuter;
        vertices.unsafeSet(14, tmp);
        tmp = h + bottomOuter;
        vertices.unsafeSet(15, tmp);

    }

}

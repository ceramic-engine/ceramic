package ceramic;

using ceramic.Extensions;

/**
 * Static extension that draws a quad through a mesh, to give its shader values
 * of its own.
 *
 * A quad shares the uniforms of its shader with every quad that uses it: two
 * quads that need different values need two shaders, and are not drawn in the
 * same batch. A mesh can send values with each vertex instead. These methods
 * put a mesh in the place of a quad, without changing how the quad is used: it
 * is still the quad that is moved, resized, tinted or given another frame.
 *
 * ```haxe
 * using ceramic.QuadAsMesh;
 *
 * final mesh = quad.drawAsMesh(shader);
 * // One value for each float of the custom attributes of the shader
 * mesh.floatAttributes = [1.0, 0.5];
 *
 * // Later, if needed
 * quad.drawAsQuad();
 * ```
 *
 * @see QuadMesh
 */
class QuadAsMesh {

    /**
     * Draws this quad through a mesh from now on. The quad itself is not drawn
     * any more (it is made `transparent`), its children still are.
     * @param shader The shader of the mesh. Without it, the one of the quad
     * @return The mesh: the same one if the quad is already drawn this way
     */
    public static function drawAsMesh(quad:Quad, ?shader:Shader):QuadMesh {

        var mesh = drawnAsMesh(quad);
        if (mesh == null) {
            mesh = new QuadMesh(quad, shader);
        }
        else if (shader != null && mesh.shader != shader) {
            mesh.shader = shader;
            mesh.sync();
        }
        return mesh;

    }

    /**
     * The mesh that draws this quad, or `null` when the quad draws itself.
     */
    public static function drawnAsMesh(quad:Quad):QuadMesh {

        final children = quad.children;
        if (children != null) {
            for (i in 0...children.length) {
                final mesh = Std.downcast(children.unsafeGet(i), QuadMesh);
                if (mesh != null && !mesh.destroyed) return mesh;
            }
        }
        return null;

    }

    /**
     * The quad draws itself again. Its mesh is destroyed.
     */
    public static function drawAsQuad(quad:Quad):Void {

        final mesh = drawnAsMesh(quad);
        if (mesh != null) mesh.destroy();

    }

}

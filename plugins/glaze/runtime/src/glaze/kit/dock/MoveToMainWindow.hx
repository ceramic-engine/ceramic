// New code for the Haxe port of gpui-kit (no gpui-kit origin): a port addition
// to the actions of crates/component/src/dock/mod.rs (Longbridge, Apache-2.0),
// KIT-065 in docs/DEVIATIONS.md. See NOTICE.md.
package glaze.kit.dock;

import glaze.Action;

/**
 * Move the focused tab group's displayed panel back to the main window
 * (port addition, KIT-065). Answered by the groups of the windows of a
 * family (`DockSkin.dockWindows`), not by those of the main area.
 */
@:action(namespace = dock) class MoveToMainWindow implements Action {}

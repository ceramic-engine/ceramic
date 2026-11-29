// New code for the Haxe port of gpui-kit (no gpui-kit origin): a port addition
// to the actions of crates/component/src/dock/mod.rs (Longbridge, Apache-2.0),
// KIT-065 in docs/DEVIATIONS.md. See NOTICE.md.
package glaze.kit.dock;

import glaze.Action;

/**
 * Move the focused tab group's displayed panel to a window of its own (port
 * addition, KIT-065). Answered by the groups of an area whose skin has a
 * family of windows (`DockSkin.dockWindows`), for a panel that can leave
 * its group.
 */
@:action(namespace = dock) class MoveToNewWindow implements Action {}

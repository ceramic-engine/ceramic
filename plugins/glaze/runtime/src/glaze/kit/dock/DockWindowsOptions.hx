// Ported from gpui-kit 0.8.1: crates/component/src/dock/mod.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze.kit.dock;

/**
 * `glaze.kit.base.dock.DockWindowsOptions`, re-exported so a consumer of the component dock never has to
 * depend on `glaze.kit.base.dock` directly (a port addition: gpui-kit has no such type).
 */
typedef DockWindowsOptions = glaze.kit.base.dock.DockWindowsOptions;

typedef DockWindowClose = glaze.kit.base.dock.DockWindowsOptions.DockWindowClose;

typedef DockWindowRequest = glaze.kit.base.dock.DockWindowsOptions.DockWindowRequest;

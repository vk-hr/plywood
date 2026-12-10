//! Theme daemon.
//!
//! Will run as the single owner of the theme state. It will serialize state
//! changes from the CLI and other clients, render targets, start reload
//! actions, persist state, and notify subscribers of changes.

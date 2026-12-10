//! Client IPC protocol.
//!
//! Will define the requests clients send to the daemon (apply a scheme, set
//! polarity, query status) and the change notifications they can subscribe
//! to. Apps such as Screws will use it to read and change the theme.

// Plugin web sign-in (host.webSignIn) was done by a native window on macOS that
// shared the app's cookie jar. A browser tab can read neither another origin's
// cookies nor its own httpOnly ones, so the capability is simply unavailable
// here; plugins fall back to "open the link, paste the cookie" (host.signInPrompt).

/// Always throws: the browser cannot hand a plugin someone else's cookies.
Future<Map<String, Object?>> webSignIn(Map<String, Object?> args) async {
  throw StateError('webSignIn is not available in the browser');
}

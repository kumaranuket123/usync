import '../constants/route_names.dart';

/// Whether a push that arrives while the app is open should show the in-app banner.
///
/// A chat push while the chat is already on screen would only be noise: the message appears in the chat
/// itself. (The sender's phone also skips the push when it sees the partner in the chat, but that depends on
/// a live connection and can miss, so the receiving phone decides too.) Every other push still shows.
bool pushShowsBanner({required String? type, required String currentPath}) =>
    !(type == 'chat' && currentPath == RouteNames.chat);

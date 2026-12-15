// Push on the Android app, through Firebase Cloud Messaging. The Firebase
// project comes from android/app/google-services.json. Other native
// platforms (iOS, desktop) are not set up and report push as unsupported.
//
// Uses FCM registration tokens (getToken & co.), which the `push` Edge Function
// sends to with the FCM v1 API. firebase_messaging 17 deprecates them in favour
// of installation-ID registration, but they keep working.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

const platform = 'android';

var _ready = false;

bool get supported => _ready;

bool get needsInstall => false;

Future<void> init({
  required void Function(String noteId) onOpen,
  required void Function(String token) onNewToken,
}) async {
  if (!Platform.isAndroid) return;
  await Firebase.initializeApp();
  _ready = true;
  final messaging = FirebaseMessaging.instance;
  void open(RemoteMessage m) {
    if (m.data['note_id'] case final String id) onOpen(id);
  }

  // Tapped while the app was closed, or while it was in the background.
  if (await messaging.getInitialMessage() case final m?) open(m);
  FirebaseMessaging.onMessageOpenedApp.listen(open);
  messaging.onTokenRefresh.listen(onNewToken);
}

/// Android only knows "allowed" or not; asking again is how to find out more.
Future<String> permission() async {
  final settings = await FirebaseMessaging.instance.getNotificationSettings();
  return settings.authorizationStatus == AuthorizationStatus.authorized ? 'granted' : 'default';
}

Future<bool> requestPermission() async {
  final settings = await FirebaseMessaging.instance.requestPermission();
  return settings.authorizationStatus == AuthorizationStatus.authorized;
}

Future<({String token, Map<String, dynamic>? subscription})?> token() async {
  final token = await FirebaseMessaging.instance.getToken();
  return token == null ? null : (token: token, subscription: null);
}

Future<void> deleteToken() => FirebaseMessaging.instance.deleteToken();

/// Android badges follow the notifications themselves.
void setBadge(int count) {}

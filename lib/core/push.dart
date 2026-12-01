import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/api.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Notifications push via Firebase Cloud Messaging.
/// Si Firebase n'est pas configuré (pas de google-services.json), l'app
/// fonctionne normalement : seules les notifications push sont désactivées.
class PushService {
  static bool _ready = false;
  static String? _token;
  static StreamSubscription? _refreshSub, _messageSub;

  static Future<void> init() async {
    if (kIsWeb) return; // L'espace client est mobile ; le web sert à l'administration.
    try {
      await Firebase.initializeApp();
      _ready = true;
    } catch (e) {
      debugPrint('Push désactivé (Firebase non configuré) : $e');
    }
  }

  static Future<void> register() async {
    if (!_ready) return;
    try {
      final m = FirebaseMessaging.instance;
      await m.requestPermission();
      // ignore: deprecated_member_use
      _token = await m.getToken();
      if (_token != null) await Api.saveDeviceToken(_token!, defaultTargetPlatform.name);

      await _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = m.onTokenRefresh.listen((t) {
        _token = t;
        Api.saveDeviceToken(t, defaultTargetPlatform.name);
      });

      await _messageSub?.cancel();
      _messageSub = FirebaseMessaging.onMessage.listen((msg) {
        final n = msg.notification;
        if (n == null) return;
        refreshData();
        scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(n.title ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
              if (n.body != null) Text(n.body!),
            ],
          ),
        ));
      });
    } catch (e) {
      debugPrint('Enregistrement push impossible : $e');
    }
  }

  static Future<void> unregister() async {
    if (!_ready || _token == null) return;
    try {
      await Api.deleteDeviceToken(_token!);
    } catch (_) {}
  }
}

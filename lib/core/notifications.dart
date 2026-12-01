import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import '../data/api.dart';
import '../models/models.dart';
import 'config.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Appelé quand l'utilisateur touche une notification système.
void Function(Map<String, dynamic> data)? onNotificationTap;

const _lastKey = 'gc_last_notified_at';
const _taskName = 'goma-cash-notifications';

final _plugin = FlutterLocalNotificationsPlugin();
bool _pluginReady = false;

const _android = AndroidNotificationDetails(
  'goma_cash',
  'Goma Cash',
  channelDescription: 'Opérations, crédits et rappels',
  importance: Importance.high,
  priority: Priority.high,
);

Future<void> _initPlugin() async {
  if (_pluginReady) return;
  await _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
      web: WebInitializationSettings(),
    ),
    onDidReceiveNotificationResponse: (r) {
      if (r.payload == null) return;
      try {
        onNotificationTap?.call(Map<String, dynamic>.from(jsonDecode(r.payload!)));
      } catch (_) {}
    },
  );
  _pluginReady = true;
}

Future<void> _show(AppNotification n) async {
  await _plugin.show(
    id: n.id.hashCode & 0x7fffffff,
    title: n.title,
    body: n.body,
    notificationDetails: const NotificationDetails(
      android: _android,
      iOS: DarwinNotificationDetails(),
      web: WebNotificationDetails(),
    ),
    payload: jsonEncode(n.data),
  );
}

/// Tâche de fond Android (toutes les 15 min) : affiche les notifications
/// arrivées pendant que l'application était fermée. Aucun service payant
/// ni Firebase : l'app interroge simplement la table `notifications`.
@pragma('vm:entry-point')
void notificationsWorker() {
  Workmanager().executeTask((task, input) async {
    try {
      await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseAnonKey);
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return true;
      final prof = await client.from('profiles').select('notify_push').eq('id', uid).maybeSingle();
      if (prof == null || prof['notify_push'] == false) return true;

      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(_lastKey) ?? DateTime.now().toUtc().toIso8601String();
      final rows = await client
          .from('notifications')
          .select()
          .eq('user_id', uid)
          .isFilter('read_at', null)
          .gt('created_at', last)
          .order('created_at')
          .limit(10);
      if (rows.isEmpty) return true;
      await _initPlugin();
      for (final r in rows) {
        await _show(AppNotification.fromJson(r));
      }
      await prefs.setString(_lastKey, rows.last['created_at'] as String);
    } catch (e) {
      debugPrint('Tâche notifications : $e');
    }
    return true;
  });
}

/// Centre de notifications : liste temps réel, compteur non lus,
/// notifications système et compteurs des badges (pastilles).
class NotificationCenter extends ChangeNotifier {
  NotificationCenter._();
  static final instance = NotificationCenter._();

  List<AppNotification> items = [];
  Map<String, dynamic> counts = {};
  bool pushEnabled = true;
  StreamSubscription<List<AppNotification>>? _sub;
  String? _userId;

  int get unread => items.where((n) => !n.isRead).length;
  int count(String key) => (counts[key] as num?)?.toInt() ?? 0;
  bool flag(String key) => counts[key] == true;

  static Future<void> init() async {
    try {
      await _initPlugin();
    } catch (e) {
      debugPrint('Notifications locales indisponibles : $e');
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await Workmanager().initialize(notificationsWorker);
      } catch (e) {
        debugPrint('Workmanager : $e');
      }
    }
  }

  /// Sur le web, la permission doit être demandée après un clic.
  static Future<bool> requestPermission() async {
    if (kIsWeb) {
      final web = _plugin.resolvePlatformSpecificImplementation<WebFlutterLocalNotificationsPlugin>();
      return await web?.requestNotificationsPermission() ?? false;
    }
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }

  static bool get webPermissionGranted {
    if (!kIsWeb) return true;
    final web = _plugin.resolvePlatformSpecificImplementation<WebFlutterLocalNotificationsPlugin>();
    return web?.permissionStatus == WebNotificationPermission.granted;
  }

  Future<void> start(Profile p) async {
    pushEnabled = p.notifyPush;
    if (_userId == p.id && _sub != null) return;
    await stop();
    _userId = p.id;
    dataVersion.addListener(_loadCounts);
    _loadCounts();

    if (!kIsWeb) requestPermission();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await Workmanager().registerPeriodicTask(_taskName, _taskName, frequency: const Duration(minutes: 15));
      } catch (_) {}
    }

    final prefs = await SharedPreferences.getInstance();
    var first = true;
    _sub = Api.notificationsStream().listen((list) async {
      final last = DateTime.tryParse(prefs.getString(_lastKey) ?? '');
      if (first && last == null) {
        // Premier lancement : on n'affiche pas tout l'historique
        await prefs.setString(_lastKey, DateTime.now().toUtc().toIso8601String());
      } else {
        final fresh = list.where((n) => !n.isRead && (last == null || n.createdAt.isAfter(last))).toList().reversed;
        for (final n in fresh) {
          if (pushEnabled) _notify(n);
        }
        if (fresh.isNotEmpty) {
          await prefs.setString(_lastKey, fresh.last.createdAt.toUtc().toIso8601String());
          refreshData();
        }
      }
      first = false;
      items = list;
      notifyListeners();
      _loadCounts();
    });
  }

  void _notify(AppNotification n) {
    _show(n).catchError((_) {});
    // En plus de la notification système, un bandeau dans l'app
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(n.body, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Future<void> _loadCounts() async {
    if (_userId == null) return;
    try {
      counts = await Api.badgeCounts();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _userId = null;
    items = [];
    counts = {};
    dataVersion.removeListener(_loadCounts);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await Workmanager().cancelByUniqueName(_taskName);
      } catch (_) {}
    }
    notifyListeners();
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import '../models/models.dart';
import 'notifications.dart';

/// État de connexion + profil courant. Sert aussi de `refreshListenable` au routeur.
class AppSession extends ChangeNotifier {
  AppSession._();
  static final instance = AppSession._();

  Profile? profile;
  bool loading = true;
  bool passwordRecovery = false;
  StreamSubscription<AuthState>? _authSub;
  RealtimeChannel? _channel;

  bool get signedIn => sb.auth.currentSession != null;

  Future<void> start() async {
    _authSub = sb.auth.onAuthStateChange.listen((s) async {
      if (s.event == AuthChangeEvent.passwordRecovery) passwordRecovery = true;
      if (s.event == AuthChangeEvent.signedOut) {
        profile = null;
        _unsubscribe();
        NotificationCenter.instance.stop();
        notifyListeners();
      } else if (s.event == AuthChangeEvent.signedIn || s.event == AuthChangeEvent.initialSession) {
        await reload();
      }
    });
    if (!signedIn) {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> reload() async {
    final uid = currentUserId;
    if (uid == null) {
      loading = false;
      notifyListeners();
      return;
    }
    try {
      profile = await Api.profile(uid);
    } catch (e) {
      debugPrint('Profil : $e');
    }
    loading = false;
    notifyListeners();
    if (profile != null) {
      _subscribe(profile!);
      NotificationCenter.instance.start(profile!);
    }
  }

  /// Écoute les changements temps réel qui concernent l'utilisateur.
  void _subscribe(Profile p) {
    _unsubscribe();
    final staff = p.isStaff;
    PostgresChangeFilter? mine(String col) =>
        staff ? null : PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: col, value: p.id);

    var ch = sb.channel('goma-${p.id}');
    for (final t in ['savings_accounts', 'loans', 'payments']) {
      ch = ch.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: t,
        filter: mine('member_id'),
        callback: (_) => refreshData(),
      );
    }
    ch = ch.onPostgresChanges(
      event: PostgresChangeEvent.update,
      schema: 'public',
      table: 'profiles',
      filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: p.id),
      callback: (payload) {
        profile = Profile.fromJson(payload.newRecord);
        NotificationCenter.instance.pushEnabled = profile!.notifyPush;
        notifyListeners();
      },
    );
    _channel = ch..subscribe();
  }

  void _unsubscribe() {
    if (_channel != null) sb.removeChannel(_channel!);
    _channel = null;
  }

  Future<void> signOut() async {
    await NotificationCenter.instance.stop();
    await Api.signOut();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _unsubscribe();
    super.dispose();
  }
}

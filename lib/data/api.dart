import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

SupabaseClient get sb => Supabase.instance.client;
String? get currentUserId => sb.auth.currentUser?.id;

/// Incrémenté après chaque écriture ou événement temps réel :
/// tous les écrans abonnés rechargent leurs données.
final dataVersion = ValueNotifier<int>(0);
void refreshData() => dataVersion.value++;

/// Message d'erreur lisible pour l'utilisateur.
String friendlyError(Object e) {
  if (e is PostgrestException) return e.message;
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'E-mail ou mot de passe incorrect.';
    if (m.contains('already registered')) return 'Un compte existe déjà avec cet e-mail.';
    if (m.contains('email not confirmed')) return 'Veuillez confirmer votre e-mail avant de vous connecter.';
    if (m.contains('password')) return 'Mot de passe trop faible (6 caractères minimum).';
    return e.message;
  }
  if (e is FunctionException) {
    final d = e.details;
    if (d is Map && d['error'] != null) return d['error'].toString();
    return 'Erreur du service (${e.status}).';
  }
  if (e is StorageException) return e.message;
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('ClientException')) return 'Connexion internet indisponible.';
  return s.replaceFirst('Exception: ', '');
}

const _loanSelect =
    '*, product:loan_products(name), member:profiles!loans_member_id_fkey(id, full_name, phone, member_number, avatar_url)';
const _txSelect = '*, member:profiles!transactions_member_id_fkey(full_name, member_number)';

class Api {
  // ---------------------------------------------------------------- Auth
  static Future<void> signIn(String email, String password) =>
      sb.auth.signInWithPassword(email: email.trim(), password: password);

  static Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) => sb.auth.signUp(email: email.trim(), password: password, data: {'full_name': fullName, 'phone': phone});

  static Future<void> resetPassword(String email) => sb.auth.resetPasswordForEmail(email.trim());

  static Future<void> signOut() => sb.auth.signOut();

  // ------------------------------------------------------------- Profils
  static Future<Profile?> profile(String id) async {
    final r = await sb.from('profiles').select().eq('id', id).maybeSingle();
    return r == null ? null : Profile.fromJson(r);
  }

  static Future<void> updateProfile(String id, Map<String, dynamic> values) async {
    await sb.from('profiles').update(values).eq('id', id);
    refreshData();
  }

  static Future<String> uploadAvatar(Uint8List bytes, String ext) async {
    final uid = currentUserId!;
    final path = '$uid/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await sb.storage.from('avatars').uploadBinary(path, bytes, fileOptions: FileOptions(upsert: true, contentType: 'image/$ext'));
    final url = sb.storage.from('avatars').getPublicUrl(path);
    await updateProfile(uid, {'avatar_url': url});
    return url;
  }

  static Future<String> uploadDocument(Uint8List bytes, String fileName, {String? folderUserId}) async {
    final folder = folderUserId ?? currentUserId!;
    final safe = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path = '$folder/${DateTime.now().millisecondsSinceEpoch}_$safe';
    await sb.storage.from('documents').uploadBinary(path, bytes);
    return path;
  }

  static Future<String> signedUrl(String path) => sb.storage.from('documents').createSignedUrl(path, 600);

  // ------------------------------------------------------------- Épargne
  static Future<List<SavingsAccount>> accounts([String? memberId]) async {
    final r = await sb.from('savings_accounts').select().eq('member_id', memberId ?? currentUserId!).order('currency');
    return r.map(SavingsAccount.fromJson).toList();
  }

  static Future<SavingsAccount> account(String id) async =>
      SavingsAccount.fromJson(await sb.from('savings_accounts').select().eq('id', id).single());

  static Future<List<Txn>> transactions({String? memberId, String? accountId, String? loanId, int limit = 50}) async {
    var q = sb.from('transactions').select(_txSelect);
    if (memberId != null) q = q.eq('member_id', memberId);
    if (accountId != null) q = q.eq('account_id', accountId);
    if (loanId != null) q = q.eq('loan_id', loanId);
    final r = await q.order('created_at', ascending: false).limit(limit);
    return r.map(Txn.fromJson).toList();
  }

  static Future<List<Txn>> allTransactions({String? type, String? currency, int limit = 100}) async {
    var q = sb.from('transactions').select(_txSelect);
    if (type != null) q = q.eq('type', type);
    if (currency != null) q = q.eq('currency', currency);
    final r = await q.order('created_at', ascending: false).limit(limit);
    return r.map(Txn.fromJson).toList();
  }

  static Future<void> staffDeposit(String accountId, double amount, String? note) async {
    await sb.rpc('staff_deposit', params: {'p_account': accountId, 'p_amount': amount, 'p_description': note});
    refreshData();
  }

  static Future<void> staffWithdraw(String accountId, double amount, String? note) async {
    await sb.rpc('staff_withdraw', params: {'p_account': accountId, 'p_amount': amount, 'p_description': note});
    refreshData();
  }

  // ------------------------------------------------------------ Produits
  static Future<List<LoanProduct>> products({bool onlyActive = true}) async {
    var q = sb.from('loan_products').select();
    if (onlyActive) q = q.eq('is_active', true);
    final r = await q.order('name');
    return r.map(LoanProduct.fromJson).toList();
  }

  static Future<void> saveProduct(String? id, Map<String, dynamic> values) async {
    if (id == null) {
      await sb.from('loan_products').insert(values);
    } else {
      await sb.from('loan_products').update(values).eq('id', id);
    }
    refreshData();
  }

  // -------------------------------------------------------------- Crédits
  static Future<List<Loan>> myLoans() async {
    final r = await sb.from('loans').select(_loanSelect).eq('member_id', currentUserId!).order('created_at', ascending: false);
    return r.map(Loan.fromJson).toList();
  }

  static Future<List<Loan>> loans({List<String>? statuses, String? memberId}) async {
    var q = sb.from('loans').select(_loanSelect);
    if (statuses != null) q = q.inFilter('status', statuses);
    if (memberId != null) q = q.eq('member_id', memberId);
    final r = await q.order('created_at', ascending: false).limit(200);
    return r.map(Loan.fromJson).toList();
  }

  static Future<Loan> loan(String id) async => Loan.fromJson(await sb.from('loans').select(_loanSelect).eq('id', id).single());

  static Future<List<Installment>> installments(String loanId) async {
    final r = await sb.from('loan_installments').select().eq('loan_id', loanId).order('number');
    return r.map(Installment.fromJson).toList();
  }

  static Future<List<Map<String, dynamic>>> overdueInstallments() async {
    final r = await sb
        .from('loan_installments')
        .select('*, loan:loans(id, loan_number, currency, member:profiles!loans_member_id_fkey(full_name, phone))')
        .eq('status', 'overdue')
        .order('due_date');
    return List<Map<String, dynamic>>.from(r);
  }

  static Future<List<LoanDocument>> loanDocuments(String loanId) async {
    final r = await sb.from('loan_documents').select().eq('loan_id', loanId).order('created_at');
    return r.map(LoanDocument.fromJson).toList();
  }

  static Future<void> addLoanDocument(String loanId, Uint8List bytes, String name) async {
    final path = await uploadDocument(bytes, name);
    await sb.from('loan_documents').insert({'loan_id': loanId, 'name': name, 'path': path, 'uploaded_by': currentUserId});
    refreshData();
  }

  static Future<Loan> requestLoan({
    required String productId,
    required double amount,
    required int months,
    required String purpose,
    double? monthlyIncome,
    String? guarantorName,
    String? guarantorPhone,
  }) async {
    final r = await sb.rpc(
      'request_loan',
      params: {
        'p_product': productId,
        'p_amount': amount,
        'p_months': months,
        'p_purpose': purpose,
        'p_monthly_income': monthlyIncome,
        'p_guarantor_name': guarantorName,
        'p_guarantor_phone': guarantorPhone,
      },
    );
    refreshData();
    return Loan.fromJson(Map<String, dynamic>.from(r));
  }

  static Future<void> cancelLoan(String id) async {
    await sb.rpc('cancel_loan_request', params: {'p_loan': id});
    refreshData();
  }

  static Future<void> reviewLoan(String id, String decision, String? note) async {
    await sb.rpc('review_loan', params: {'p_loan': id, 'p_decision': decision, 'p_note': note});
    refreshData();
  }

  static Future<void> disburseLoan(String id, DateTime? firstDue) async {
    await sb.rpc('disburse_loan', params: {'p_loan': id, 'p_first_due': firstDue?.toIso8601String().substring(0, 10)});
    refreshData();
  }

  static Future<void> staffRepay(String id, double amount) async {
    await sb.rpc('staff_repay_loan', params: {'p_loan': id, 'p_amount': amount});
    refreshData();
  }

  static Future<void> repayFromSavings(String id, double amount) async {
    await sb.rpc('repay_from_savings', params: {'p_loan': id, 'p_amount': amount});
    refreshData();
  }

  // ------------------------------------------------------ Paiements (MaishaPay)
  static Future<Payment> initPayment({
    required String purpose,
    String? accountId,
    String? loanId,
    required double amount,
    required String channel,
    required String provider,
    String? phone,
  }) async {
    final r = await sb.functions.invoke(
      'maishapay-init',
      body: {
        'purpose': purpose,
        'account_id': accountId,
        'loan_id': loanId,
        'amount': amount,
        'channel': channel,
        'provider': provider,
        'phone': phone,
      },
    );
    return Payment.fromJson(Map<String, dynamic>.from(r.data['payment']));
  }

  static Future<Payment> checkPayment(String id) async {
    final r = await sb.functions.invoke('maishapay-check', body: {'payment_id': id});
    final p = Payment.fromJson(Map<String, dynamic>.from(r.data['payment']));
    if (p.isFinal) refreshData();
    return p;
  }

  static Future<List<Payment>> payments({String? memberId, int limit = 50}) async {
    var q = sb.from('payments').select();
    if (memberId != null) q = q.eq('member_id', memberId);
    final r = await q.order('created_at', ascending: false).limit(limit);
    return r.map(Payment.fromJson).toList();
  }

  // -------------------------------------------------------------- Membres
  static Future<List<Profile>> members({String? status, String? role, String? search}) async {
    var q = sb.from('profiles').select();
    if (status != null) q = q.eq('status', status);
    if (role != null) q = q.eq('role', role);
    if (search != null && search.trim().isNotEmpty) {
      final s = search.trim().replaceAll(',', ' ');
      q = q.or('full_name.ilike.%$s%,phone.ilike.%$s%,member_number.ilike.%$s%,email.ilike.%$s%');
    }
    final r = await q.order('created_at', ascending: false).limit(200);
    return r.map(Profile.fromJson).toList();
  }

  static Future<void> setMemberStatus(String id, String status) async {
    await sb.rpc('set_member_status', params: {'p_member': id, 'p_status': status});
    refreshData();
  }

  static Future<void> setMemberRole(String id, String role) async {
    await sb.rpc('set_member_role', params: {'p_member': id, 'p_role': role});
    refreshData();
  }

  static Future<Map<String, dynamic>> createMember(Map<String, dynamic> values) async {
    final r = await sb.functions.invoke('admin-create-member', body: values);
    refreshData();
    return Map<String, dynamic>.from(r.data);
  }

  static Future<Map<String, dynamic>> dashboard() async => Map<String, dynamic>.from(await sb.rpc('dashboard_stats'));

  // --------------------------------------------------------- Notifications
  static Stream<List<AppNotification>> notificationsStream() => sb
      .from('notifications')
      .stream(primaryKey: ['id'])
      .eq('user_id', currentUserId!)
      .order('created_at', ascending: false)
      .limit(100)
      .map((rows) => rows.map(AppNotification.fromJson).toList());

  static Future<void> markRead(String id) =>
      sb.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  static Future<void> markAllRead() => sb.rpc('mark_all_notifications_read');

  static Future<int> broadcast(String title, String body, List<String> channels) async {
    final r = await sb.rpc('broadcast_notification', params: {'p_title': title, 'p_body': body, 'p_channels': channels});
    return (r as num).toInt();
  }

  static Future<Map<String, dynamic>> badgeCounts() async => Map<String, dynamic>.from(await sb.rpc('badge_counts'));

  // ---------------------------------------------------------------- Caisse
  static Future<Map<String, dynamic>?> cashSummary([String? sessionId]) async {
    final r = await sb.rpc('cash_session_summary', params: {'p_session': sessionId});
    return r == null ? null : Map<String, dynamic>.from(r);
  }

  static Future<void> openCash(double cdf, double usd) async {
    await sb.rpc('open_cash_session', params: {'p_opening_cdf': cdf, 'p_opening_usd': usd});
    refreshData();
  }

  static Future<void> closeCash(double cdf, double usd, String? note) async {
    await sb.rpc('close_cash_session', params: {'p_counted_cdf': cdf, 'p_counted_usd': usd, 'p_note': note});
    refreshData();
  }

  static Future<List<Map<String, dynamic>>> cashSessions({int limit = 30}) async {
    final r = await sb
        .from('cash_sessions')
        .select('*, agent:profiles!cash_sessions_agent_id_fkey(full_name)')
        .order('opened_at', ascending: false)
        .limit(limit);
    return List<Map<String, dynamic>>.from(r);
  }

  static Future<List<Txn>> cashTransactions(String agentId, DateTime from, DateTime? to) async {
    var q = sb
        .from('transactions')
        .select(_txSelect)
        .eq('performed_by', agentId)
        .eq('method', 'cash')
        .gte('created_at', from.toUtc().toIso8601String());
    if (to != null) q = q.lte('created_at', to.toUtc().toIso8601String());
    final r = await q.order('created_at', ascending: false).limit(500);
    return r.map(Txn.fromJson).toList();
  }

  // ----------------------------------------------------------- Statistiques
  static String _d(DateTime d) => d.toIso8601String().substring(0, 10);

  static Future<Map<String, dynamic>> statsReport(DateTime from, DateTime to) async =>
      Map<String, dynamic>.from(await sb.rpc('stats_report', params: {'p_from': _d(from), 'p_to': _d(to)}));

  static Future<List<Txn>> transactionsBetween(DateTime from, DateTime to, {String? memberId, String? accountId}) async {
    var q = sb
        .from('transactions')
        .select(_txSelect)
        .gte('created_at', from.toUtc().toIso8601String())
        .lt('created_at', to.add(const Duration(days: 1)).toUtc().toIso8601String());
    if (memberId != null) q = q.eq('member_id', memberId);
    if (accountId != null) q = q.eq('account_id', accountId);
    final r = await q.order('created_at', ascending: false).limit(5000);
    return r.map(Txn.fromJson).toList();
  }
}

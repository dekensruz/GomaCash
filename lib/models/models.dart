// Modèles de données (miroir des tables Supabase).

double _d(dynamic v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse(v.toString()) ?? 0);
double? _dn(dynamic v) => v == null ? null : _d(v);
DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());

class Profile {
  final String id;
  final String memberNumber;
  final String fullName;
  final String? email, phone, address, occupation, idNumber, avatarUrl, idDocumentPath;
  final DateTime? birthDate;
  final String role; // member | agent | admin
  final String status; // pending | active | suspended
  final bool notifyPush, notifyEmail, notifyWhatsapp;
  final DateTime? createdAt;

  Profile.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        memberNumber = j['member_number'] ?? '',
        fullName = j['full_name'] ?? '',
        email = j['email'],
        phone = j['phone'],
        address = j['address'],
        occupation = j['occupation'],
        idNumber = j['id_number'],
        avatarUrl = j['avatar_url'],
        idDocumentPath = j['id_document_path'],
        birthDate = _dt(j['birth_date']),
        role = j['role'] ?? 'member',
        status = j['status'] ?? 'pending',
        notifyPush = j['notify_push'] ?? true,
        notifyEmail = j['notify_email'] ?? true,
        notifyWhatsapp = j['notify_whatsapp'] ?? true,
        createdAt = _dt(j['created_at']);

  bool get isStaff => role == 'agent' || role == 'admin';
  bool get isAdmin => role == 'admin';
  bool get isActive => status == 'active';
  String get displayName => fullName.isEmpty ? (email ?? 'Membre') : fullName;
  String get firstName => displayName.split(' ').first;
}

class SavingsAccount {
  final String id, memberId, accountNumber, currency;
  final double balance;
  final bool isActive;

  SavingsAccount.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        memberId = j['member_id'],
        accountNumber = j['account_number'],
        currency = j['currency'],
        balance = _d(j['balance']),
        isActive = j['is_active'] ?? true;
}

class LoanProduct {
  final String id, name, currency;
  final String? description;
  final double monthlyRate, minAmount, maxAmount, feePercent, minSavingsPercent;
  final int minMonths, maxMonths;
  final bool isActive;

  LoanProduct.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        name = j['name'],
        description = j['description'],
        currency = j['currency'],
        monthlyRate = _d(j['monthly_rate']),
        minAmount = _d(j['min_amount']),
        maxAmount = _d(j['max_amount']),
        feePercent = _d(j['fee_percent']),
        minSavingsPercent = _d(j['min_savings_percent']),
        minMonths = j['min_months'] ?? 1,
        maxMonths = j['max_months'] ?? 12,
        isActive = j['is_active'] ?? true;
}

class Loan {
  final String id, loanNumber, memberId, productId, currency, purpose, status;
  final double amount, monthlyRate, amountPaid, feeAmount;
  final double? installment, totalDue, totalInterest, monthlyIncome;
  final int durationMonths;
  final String? guarantorName, guarantorPhone, reviewNote;
  final DateTime? createdAt, reviewedAt, disbursedAt, firstDueDate, completedAt;
  final String? productName;
  final Map<String, dynamic>? member;

  Loan.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        loanNumber = j['loan_number'],
        memberId = j['member_id'],
        productId = j['product_id'],
        currency = j['currency'],
        purpose = j['purpose'] ?? '',
        status = j['status'],
        amount = _d(j['amount']),
        monthlyRate = _d(j['monthly_rate']),
        amountPaid = _d(j['amount_paid']),
        feeAmount = _d(j['fee_amount']),
        installment = _dn(j['installment']),
        totalDue = _dn(j['total_due']),
        totalInterest = _dn(j['total_interest']),
        monthlyIncome = _dn(j['monthly_income']),
        durationMonths = j['duration_months'],
        guarantorName = j['guarantor_name'],
        guarantorPhone = j['guarantor_phone'],
        reviewNote = j['review_note'],
        createdAt = _dt(j['created_at']),
        reviewedAt = _dt(j['reviewed_at']),
        disbursedAt = _dt(j['disbursed_at']),
        firstDueDate = _dt(j['first_due_date']),
        completedAt = _dt(j['completed_at']),
        productName = (j['product'] as Map?)?['name'],
        member = j['member'] as Map<String, dynamic>?;

  double get remaining => (totalDue ?? amount) - amountPaid;
  double get progress => (totalDue ?? 0) == 0 ? 0 : (amountPaid / totalDue!).clamp(0, 1).toDouble();
  bool get isRepaying => status == 'active' || status == 'defaulted';
  bool get isOpenRequest => status == 'pending' || status == 'under_review';
  String get memberName => member?['full_name'] ?? '';
}

class Installment {
  final String id, loanId, status;
  final int number;
  final DateTime dueDate;
  final double principal, interest, amountDue, amountPaid;
  final DateTime? paidAt;

  Installment.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        loanId = j['loan_id'],
        status = j['status'],
        number = j['number'],
        dueDate = DateTime.parse(j['due_date']),
        principal = _d(j['principal']),
        interest = _d(j['interest']),
        amountDue = _d(j['amount_due']),
        amountPaid = _d(j['amount_paid']),
        paidAt = _dt(j['paid_at']);

  double get remaining => amountDue - amountPaid;
}

class LoanDocument {
  final String id, name, path;
  final DateTime? createdAt;
  LoanDocument.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        name = j['name'],
        path = j['path'],
        createdAt = _dt(j['created_at']);
}

class Txn {
  final String id, memberId, type, method, currency, reference;
  final String? accountId, loanId, description;
  final double amount;
  final double? balanceAfter;
  final DateTime createdAt;
  final Map<String, dynamic>? member;

  Txn.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        memberId = j['member_id'],
        type = j['type'],
        method = j['method'],
        currency = j['currency'],
        reference = j['reference'],
        accountId = j['account_id'],
        loanId = j['loan_id'],
        description = j['description'],
        amount = _d(j['amount']),
        balanceAfter = _dn(j['balance_after']),
        createdAt = DateTime.parse(j['created_at']),
        member = j['member'] as Map<String, dynamic>?;

  /// Entrée d'argent sur l'épargne du membre.
  bool get isCredit => type == 'deposit' || type == 'loan_disbursement' || type == 'interest';
}

class Payment {
  final String id, reference, purpose, currency, channel, provider, status;
  final double amount;
  final String? paymentPage, phone;
  final DateTime createdAt;

  Payment.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        reference = j['reference'],
        purpose = j['purpose'],
        currency = j['currency'],
        channel = j['channel'],
        provider = j['provider'],
        status = j['status'],
        amount = _d(j['amount']),
        paymentPage = j['payment_page'],
        phone = j['phone'],
        createdAt = DateTime.parse(j['created_at']);

  bool get isFinal => !['pending', 'processing'].contains(status);
}

class AppNotification {
  final String id, title, body, type;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  final DateTime? readAt;

  AppNotification.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        title = j['title'],
        body = j['body'],
        type = j['type'] ?? 'info',
        data = (j['data'] as Map?)?.cast<String, dynamic>() ?? {},
        createdAt = DateTime.parse(j['created_at']),
        readAt = _dt(j['read_at']);

  bool get isRead => readAt != null;
}

// Libellés en français ----------------------------------------------------

const loanStatusLabels = {
  'pending': 'En attente',
  'under_review': 'En analyse',
  'approved': 'Approuvé',
  'rejected': 'Refusé',
  'active': 'En cours',
  'completed': 'Soldé',
  'defaulted': 'En souffrance',
  'cancelled': 'Annulé',
};

const txTypeLabels = {
  'deposit': 'Dépôt',
  'withdrawal': 'Retrait',
  'loan_disbursement': 'Décaissement crédit',
  'loan_repayment': 'Remboursement',
  'fee': 'Frais',
  'interest': 'Intérêts',
};

const methodLabels = {
  'cash': 'Espèces',
  'mobile_money': 'Mobile Money',
  'card': 'Carte',
  'savings': 'Épargne',
};

const installmentStatusLabels = {
  'pending': 'À venir',
  'partial': 'Partiel',
  'paid': 'Payée',
  'overdue': 'En retard',
};

const memberStatusLabels = {
  'pending': 'En attente',
  'active': 'Actif',
  'suspended': 'Suspendu',
};

const roleLabels = {'member': 'Membre', 'agent': 'Agent', 'admin': 'Administrateur'};

const paymentStatusLabels = {
  'pending': 'En attente',
  'processing': 'En cours',
  'success': 'Réussi',
  'failed': 'Échoué',
  'cancelled': 'Annulé',
  'expired': 'Expiré',
};

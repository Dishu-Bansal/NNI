/// One payment received from an admission partner. Partners often pay the
/// finalized amount in parts, so several of these can belong to one partner.
class PartnerPayment {
  String? id;
  String partnerId;
  double amount;
  DateTime date;
  String mode; // 'Cash' | 'UPI' | 'Bank Transfer' | 'Cheque'
  String note;
  DateTime createdAt;
  String createdBy;

  PartnerPayment({
    this.id,
    this.partnerId = '',
    this.amount = 0,
    DateTime? date,
    this.mode = 'Cash',
    this.note = '',
    DateTime? createdAt,
    this.createdBy = '',
  })  : date = date ?? DateTime.now(),
        createdAt = createdAt ?? DateTime.now();

  factory PartnerPayment.fromFirestore(String id, Map<String, dynamic> d) =>
      PartnerPayment(
        id: id,
        partnerId: d['partnerId'] ?? '',
        amount: (d['amount'] as num?)?.toDouble() ?? 0,
        date: DateTime.tryParse(d['date'] ?? '') ?? DateTime.now(),
        mode: d['mode'] ?? 'Cash',
        note: d['note'] ?? '',
        createdAt: DateTime.tryParse(d['createdAt'] ?? '') ?? DateTime.now(),
        createdBy: d['createdBy'] ?? '',
      );

  Map<String, dynamic> toFirestore() => {
        'partnerId': partnerId,
        'amount': amount,
        'date': date.toIso8601String(),
        'mode': mode,
        'note': note,
        'createdAt': createdAt.toIso8601String(),
        'createdBy': createdBy,
      };
}

/// An admission partner: an agent/associate who sends students to the
/// institute. [totalFinalized] is the total amount agreed with the partner;
/// what has actually been received is tracked as [PartnerPayment] rows.
class Partner {
  String? id;
  String name;
  String phone;
  String location;
  double totalFinalized;

  /// Student document ids linked to this partner.
  List<String> studentIds;

  DateTime? createdAt;
  DateTime? updatedAt;
  String createdBy;
  String lastUpdatedBy;

  static const List<String> paymentModes = [
    'Cash',
    'UPI',
    'Bank Transfer',
    'Cheque',
  ];

  Partner({
    this.id,
    this.name = '',
    this.phone = '',
    this.location = '',
    this.totalFinalized = 0,
    List<String>? studentIds,
    this.createdAt,
    this.updatedAt,
    this.createdBy = '',
    this.lastUpdatedBy = '',
  }) : studentIds = studentIds ?? [];

  factory Partner.fromFirestore(String id, Map<String, dynamic> d) =>
      Partner(
        id: id,
        name: d['name'] ?? '',
        phone: d['phone'] ?? '',
        location: d['location'] ?? '',
        totalFinalized: (d['totalFinalized'] as num?)?.toDouble() ?? 0,
        studentIds: (d['studentIds'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList(),
        createdAt: DateTime.tryParse(d['createdAt'] ?? ''),
        updatedAt: DateTime.tryParse(d['updatedAt'] ?? ''),
        createdBy: d['createdBy'] ?? '',
        lastUpdatedBy: d['lastUpdatedBy'] ?? '',
      );

  Map<String, dynamic> toFirestore() => {
        'name': name,
        'phone': phone,
        'location': location,
        'totalFinalized': totalFinalized,
        'studentIds': studentIds,
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
        if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
        'createdBy': createdBy,
        'lastUpdatedBy': lastUpdatedBy,
      };

  Partner clone() => Partner(
        id: id,
        name: name,
        phone: phone,
        location: location,
        totalFinalized: totalFinalized,
        studentIds: List.of(studentIds),
        createdAt: createdAt,
        updatedAt: updatedAt,
        createdBy: createdBy,
        lastUpdatedBy: lastUpdatedBy,
      );
}

/// Money helpers shared by the partner list and detail screens.
class PartnersCalc {
  /// Total received per partner, from the given payments.
  static Map<String, double> paidByPartner(List<PartnerPayment> payments) {
    final map = <String, double>{};
    for (final p in payments) {
      if (p.partnerId.isEmpty) continue;
      map[p.partnerId] = (map[p.partnerId] ?? 0) + p.amount;
    }
    return map;
  }

  /// Total received from one partner.
  static double paidFor(String partnerId, List<PartnerPayment> payments) =>
      paidByPartner(payments)[partnerId] ?? 0;

  /// Finalized amount minus what has been received (never negative).
  static double pendingFor(double totalFinalized, double paid) =>
      (totalFinalized - paid).clamp(0.0, double.infinity);
}

/// `₹1,23,456` style Indian grouping for partner amounts.
String partnerMoney(double v) {
  final negative = v < 0;
  final whole = v.abs().round();
  final digits = whole.toString();
  String out;
  if (digits.length <= 3) {
    out = digits;
  } else {
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final chunks = <String>[];
    while (rest.length > 2) {
      chunks.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) chunks.insert(0, rest);
    out = '${chunks.join(',')},$last3';
  }
  return '${negative ? '-' : ''}₹$out';
}

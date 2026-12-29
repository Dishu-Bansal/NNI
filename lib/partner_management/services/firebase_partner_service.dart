import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/partner_model.dart';
import '../repositories/partner_repository.dart';

class FirebasePartnerService implements PartnerRepository {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const _collection = 'partners';
  static const _paymentsCollection = 'partnerPayments';

  String get _currentUser => FirebaseAuth.instance.currentUser?.email ?? '';

  // ── Partners ───────────────────────────────────────────────────────────

  @override
  Stream<List<Partner>> watchAll() {
    return _db
        .collection(_collection)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => Partner.fromFirestore(d.id, d.data()))
            .toList())
        .handleError((_) => <Partner>[]);
  }

  @override
  Future<String> create(Partner partner) async {
    final now = DateTime.now();
    partner.createdAt = now;
    partner.updatedAt = now;
    partner.createdBy = _currentUser;
    partner.lastUpdatedBy = _currentUser;
    final ref = await _db.collection(_collection).add(partner.toFirestore());
    return ref.id;
  }

  @override
  Future<void> update(String id, Partner partner) async {
    partner.updatedAt = DateTime.now();
    partner.lastUpdatedBy = _currentUser;
    // studentIds are managed by setLinkedStudents; keep the stored list so an
    // edit of name/phone/location/finalized never drops links made elsewhere.
    final data = partner.toFirestore()..remove('studentIds');
    await _db.collection(_collection).doc(id).update(data);
  }

  @override
  Future<void> delete(String id) async {
    // Remove the partner's payments first so no orphaned money remains.
    final payments = await _db
        .collection(_paymentsCollection)
        .where('partnerId', isEqualTo: id)
        .get();
    final batch = _db.batch();
    for (final doc in payments.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(_db.collection(_collection).doc(id));
    await batch.commit();
  }

  // ── Payments ───────────────────────────────────────────────────────────

  @override
  Stream<List<PartnerPayment>> watchAllPayments() {
    return _db
        .collection(_paymentsCollection)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => PartnerPayment.fromFirestore(d.id, d.data()))
            .toList())
        .handleError((_) => <PartnerPayment>[]);
  }

  @override
  Future<void> addPayment({
    required String partnerId,
    required double amount,
    required DateTime date,
    required String mode,
    String note = '',
  }) async {
    if (partnerId.isEmpty) {
      throw StateError('Cannot add a payment without a partner');
    }
    if (amount <= 0) {
      throw StateError('Payment amount must be greater than zero');
    }
    await _db.collection(_paymentsCollection).add(PartnerPayment(
          partnerId: partnerId,
          amount: amount,
          date: date,
          mode: mode.trim().isEmpty ? 'Cash' : mode.trim(),
          note: note.trim(),
          createdAt: DateTime.now(),
          createdBy: _currentUser,
        ).toFirestore());
  }

  @override
  Future<void> deletePayment(PartnerPayment payment) async {
    final id = payment.id;
    if (id == null || id.isEmpty) {
      throw StateError('Cannot delete a payment without an id');
    }
    await _db.collection(_paymentsCollection).doc(id).delete();
  }

  // ── Linked students ────────────────────────────────────────────────────

  @override
  Future<void> setLinkedStudents(
      String partnerId, List<String> studentIds) async {
    final unique = <String>[];
    for (final id in studentIds) {
      if (id.isNotEmpty && !unique.contains(id)) unique.add(id);
    }
    await _db.collection(_collection).doc(partnerId).update({
      'studentIds': unique,
      'updatedAt': DateTime.now().toIso8601String(),
      'lastUpdatedBy': _currentUser,
    });
  }
}

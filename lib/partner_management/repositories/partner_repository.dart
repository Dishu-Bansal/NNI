import '../models/partner_model.dart';

abstract class PartnerRepository {
  /// All partners, newest first.
  Stream<List<Partner>> watchAll();

  /// All partner payments, newest first. The list screen derives each
  /// partner's paid/pending total from this single stream.
  Stream<List<PartnerPayment>> watchAllPayments();

  /// Creates a partner and returns its document id.
  Future<String> create(Partner partner);

  /// Updates an existing partner's own fields.
  Future<void> update(String id, Partner partner);

  /// Deletes a partner together with its payments.
  Future<void> delete(String id);

  /// Records a part payment received from a partner.
  Future<void> addPayment({
    required String partnerId,
    required double amount,
    required DateTime date,
    required String mode,
    String note,
  });

  /// Removes one payment record (the paid/pending totals follow).
  Future<void> deletePayment(PartnerPayment payment);

  /// Replaces the linked student ids for a partner.
  Future<void> setLinkedStudents(String partnerId, List<String> studentIds);
}

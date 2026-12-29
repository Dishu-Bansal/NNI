import 'dart:typed_data';

import '../../student_management/models/student_model.dart';
import '../models/receipt_model.dart';

abstract class FeesRepository {
  /// All receipts, newest first.
  Stream<List<ReceiptModel>> watchAllReceipts();

  /// Receipt log, newest first.
  Stream<List<ReceiptLog>> watchAllLogs();

  /// Creates a receipt for [studentId]. The amount is allocated across the
  /// student's fee entries in order — Year 1, then Year 2, then Year 3, then
  /// miscellaneous — based on what is still pending on each type.
  Future<void> createReceipt({
    required String studentId,
    required double amount,
    required String mode,
    required String receiptNumber,
    String photoUrl,
  });

  /// Deletes [receipt] and writes an audit log entry. Pending/paid figures
  /// are derived from the receipts collection, so they adjust on their own.
  Future<void> deleteReceipt(ReceiptModel receipt);

  /// Uploads a receipt photo and returns its download URL.
  Future<String> uploadReceiptPhoto(Uint8List bytes, String fileName);
}

/// Helpers to compute pending fees from fee entries and receipts.
class FeesCalc {
  /// Total paid per fee type, from the given receipts' allocations.
  static Map<String, double> paidByType(List<ReceiptModel> receipts) {
    final map = <String, double>{};
    for (final r in receipts) {
      for (final a in r.allocations) {
        map[a.type] = (map[a.type] ?? 0) + a.amount;
      }
    }
    return map;
  }

  /// Total amount paid for a student across receipts.
  static double paidTotal(List<ReceiptModel> receipts) =>
      receipts.fold(0, (sum, r) => sum + r.amount);

  /// Pending (due − paid) per fee type for a student.
  static Map<String, double> pendingByType(
      List<FeeEntry> fees, List<ReceiptModel> receipts) {
    final paid = paidByType(receipts);
    final map = <String, double>{};
    for (final f in fees) {
      final pending = (f.amount - (paid[f.type] ?? 0)).clamp(0.0, double.infinity);
      map[f.type] = pending;
    }
    return map;
  }

  /// Total pending for a student.
  static double pendingTotal(List<FeeEntry> fees, List<ReceiptModel> receipts) {
    var total = 0.0;
    pendingByType(fees, receipts).forEach((_, v) => total += v);
    return total;
  }
}

import 'package:flutter/material.dart';

import '../models/receipt_model.dart';

String receiptMoney(double v) => '₹${v.toStringAsFixed(0)}';

/// Asks the user to confirm deleting [receipt]. Returns true only when the
/// user explicitly confirms; dismissing the dialog returns false.
Future<bool> confirmDeleteReceipt(
    BuildContext context, ReceiptModel receipt) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(children: [
        Icon(Icons.delete_outline, color: Colors.red),
        SizedBox(width: 8),
        Text('Delete receipt?'),
      ]),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            receipt.receiptNumber.isNotEmpty
                ? 'Receipt ${receipt.receiptNumber}'
                : 'This receipt',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '${receipt.studentName.isNotEmpty ? '${receipt.studentName} • ' : ''}'
            '${receiptMoney(receipt.amount)} • ${receipt.mode}',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
          if (receipt.allocations.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final a in receipt.allocations)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${a.type}: ${receiptMoney(a.amount)}',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Colors.red.shade700),
                  ),
                ),
            ]),
          ],
          const SizedBox(height: 10),
          Text(
            'This cannot be undone. The amount goes back to Pending for the '
            'fee types this receipt paid for.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

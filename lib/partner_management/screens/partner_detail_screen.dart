import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../student_management/models/student_model.dart';
import '../../student_management/screens/student_detail_screen.dart';
import '../../student_management/services/firebase_student_service.dart';
import '../models/partner_model.dart';
import '../services/firebase_partner_service.dart';

/// One partner: finalized amount, the part payments received, and the
/// students linked to them.
class PartnerDetailScreen extends StatefulWidget {
  final Partner partner;

  const PartnerDetailScreen({super.key, required this.partner});

  @override
  State<PartnerDetailScreen> createState() => _PartnerDetailScreenState();
}

class _PartnerDetailScreenState extends State<PartnerDetailScreen> {
  final _partnerService = FirebasePartnerService();
  final _studentService = FirebaseStudentService();

  // Live streams: the partner doc (linked students can change), its
  // payments, and every student so links resolve to current names.
  late final Stream<List<Partner>> _partnersStream =
      _partnerService.watchAll();
  late final Stream<List<PartnerPayment>> _paymentsStream =
      _partnerService.watchAllPayments();
  late final Stream<List<StudentModel>> _studentsStream =
      _studentService.watchAll();

  String get _partnerId => widget.partner.id ?? '';

  String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _addPayment() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddPaymentDialog(partnerId: _partnerId),
    );
    if (added == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment recorded')),
      );
    }
  }

  Future<void> _deletePayment(PartnerPayment payment) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete payment?'),
        content: Text(
          '${partnerMoney(payment.amount)} received on '
          '${_fmtDate(payment.date)} will be removed, and the pending amount '
          'goes back up.',
          style: const TextStyle(fontSize: 13),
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
    if (ok != true || !mounted) return;
    try {
      await _partnerService.deletePayment(payment);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment deleted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete payment: $e')),
      );
    }
  }

  Future<void> _linkStudents(
      Partner partner, List<StudentModel> students) async {
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _LinkStudentsSheet(
        students: students,
        selectedIds: partner.studentIds,
      ),
    );
    if (picked == null || !mounted) return;
    try {
      await _partnerService.setLinkedStudents(_partnerId, picked);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(picked.isEmpty
                ? 'No students linked'
                : '${picked.length} student${picked.length == 1 ? '' : 's'} linked')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not link students: $e')),
      );
    }
  }

  Future<void> _unlinkStudent(Partner partner, StudentModel student) async {
    final next = partner.studentIds
        .where((id) => id != student.id)
        .toList();
    try {
      await _partnerService.setLinkedStudents(_partnerId, next);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                '${student.name.isEmpty ? 'Student' : student.name} unlinked')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not unlink student: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Partner>>(
      stream: _partnersStream,
      builder: (context, partnerSnap) {
        final live = (partnerSnap.data ?? [])
            .where((p) => p.id == _partnerId)
            .firstOrNull;
        final partner = live ?? widget.partner;
        return StreamBuilder<List<PartnerPayment>>(
          stream: _paymentsStream,
          builder: (context, paymentSnap) {
            final payments = (paymentSnap.data ?? [])
                .where((p) => p.partnerId == _partnerId)
                .toList()
              ..sort((a, b) => b.date.compareTo(a.date));
            final paid =
                payments.fold(0.0, (sum, p) => sum + p.amount);
            final pending =
                PartnersCalc.pendingFor(partner.totalFinalized, paid);

            return StreamBuilder<List<StudentModel>>(
              stream: _studentsStream,
              builder: (context, studentSnap) {
                final allStudents = studentSnap.data ?? [];
                final byId = {
                  for (final s in allStudents)
                    if (s.id != null) s.id!: s
                };
                final linked = partner.studentIds
                    .map((id) => byId[id])
                    .whereType<StudentModel>()
                    .toList();

                return Scaffold(
                  backgroundColor: const Color(0xFFF4F6FA),
                  appBar: AppBar(
                    title: Text(
                      partner.name.isEmpty ? 'Partner' : partner.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  body: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      _headerCard(partner, paid, pending),
                      const SizedBox(height: 12),

                      // ── Payments ────────────────────────────────────
                      _sectionTitle('Payments (${payments.length})'),
                      Row(children: [
                        Expanded(
                          child: Text(
                            'Amounts received in parts from this partner.',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade600),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: _addPayment,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Payment'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF1A3C6E),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      if (payments.isEmpty)
                        _card(
                          child: Text('No payments recorded yet.',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade500)),
                        )
                      else
                        for (final p in payments)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _card(
                              child: Row(children: [
                                const Icon(Icons.payments_outlined,
                                    size: 18, color: Color(0xFF2E7D32)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(partnerMoney(p.amount),
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF2E7D32))),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${_fmtDate(p.date)}  •  ${p.mode}'
                                        '${p.note.isNotEmpty ? '  •  ${p.note}' : ''}',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade600),
                                      ),
                                      if (p.createdBy.isNotEmpty)
                                        Text('Recorded by ${p.createdBy}',
                                            style: TextStyle(
                                                fontSize: 10,
                                                color: Colors.grey.shade500)),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => _deletePayment(p),
                                  icon: const Icon(Icons.delete_outline,
                                      size: 18, color: Colors.red),
                                  tooltip: 'Delete payment',
                                  visualDensity: VisualDensity.compact,
                                ),
                              ]),
                            ),
                          ),
                      const SizedBox(height: 12),

                      // ── Linked students ─────────────────────────────
                      _sectionTitle(
                          'Linked Students (${partner.studentIds.length})'),
                      Row(children: [
                        Expanded(
                          child: Text(
                            'Search and link the students this partner '
                            'brought in.',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade600),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () =>
                              _linkStudents(partner, allStudents),
                          icon: const Icon(Icons.link, size: 18),
                          label: const Text('Link Students'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF1A3C6E),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      if (partner.studentIds.isEmpty)
                        _card(
                          child: Text('No students linked yet.',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade500)),
                        )
                      else if (linked.isEmpty)
                        _card(
                          child: Text(
                            'Linked students are no longer in the student '
                            'list. Use Link Students to refresh the links.',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade500),
                          ),
                        )
                      else
                        for (final s in linked)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _studentRow(partner, s),
                          ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _headerCard(Partner partner, double paid, double pending) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            CircleAvatar(
              radius: 22,
              backgroundColor:
                  const Color(0xFF1A3C6E).withValues(alpha: 0.12),
              child: Text(
                partner.name.trim().isEmpty
                    ? '?'
                    : partner.name.trim().characters.first.toUpperCase(),
                style: const TextStyle(
                    color: Color(0xFF1A3C6E),
                    fontWeight: FontWeight.w800,
                    fontSize: 17),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(partner.name.isEmpty ? '(no name)' : partner.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 17)),
                  const SizedBox(height: 3),
                  Text(
                    '${partner.phone.isEmpty ? 'No phone' : partner.phone}'
                    '${partner.location.isNotEmpty ? '  •  ${partner.location}' : ''}',
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            _stat('Finalized', partnerMoney(partner.totalFinalized),
                Colors.grey.shade800),
            _stat('Received', partnerMoney(paid), const Color(0xFF2E7D32)),
            _stat('Pending', partnerMoney(pending),
                pending > 0 ? Colors.red.shade700 : const Color(0xFF2E7D32)),
          ]),
        ],
      ),
    );
  }

  Widget _studentRow(Partner partner, StudentModel s) {
    return _card(
      child: Row(children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: const Color(0xFF1A3C6E).withValues(alpha: 0.12),
          child: Text(
            s.name.trim().isEmpty
                ? '?'
                : s.name.trim().characters.first.toUpperCase(),
            style: const TextStyle(
                color: Color(0xFF1A3C6E),
                fontWeight: FontWeight.w700,
                fontSize: 13),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => StudentDetailScreen(student: s)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name.isEmpty ? '(no name)' : s.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13)),
                Text(
                  '${s.rollNo.isNotEmpty ? 'Roll ${s.rollNo}  •  ' : ''}'
                  '${s.fathersName.isNotEmpty ? 'S/O ${s.fathersName}  •  ' : ''}'
                  '${s.course}  •  ${s.college}'
                  '${s.admissionYear > 0 ? '  •  ${s.admissionYear}' : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          onPressed: () => _unlinkStudent(partner, s),
          icon: const Icon(Icons.link_off, size: 18, color: Colors.red),
          tooltip: 'Unlink student',
          visualDensity: VisualDensity.compact,
        ),
      ]),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 2),
      child: Text(text,
          style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: Color(0xFF1A3C6E))),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: child,
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w800, color: color)),
        Text(label,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
      ]),
    );
  }
}

// ── Add payment dialog ───────────────────────────────────────────────────────

class _AddPaymentDialog extends StatefulWidget {
  final String partnerId;

  const _AddPaymentDialog({required this.partnerId});

  @override
  State<_AddPaymentDialog> createState() => _AddPaymentDialogState();
}

class _AddPaymentDialogState extends State<_AddPaymentDialog> {
  final _service = FirebasePartnerService();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  String _mode = Partner.paymentModes.first;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _dateCtrl.text = _fmt(_date);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _dateCtrl.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _date = picked;
      _dateCtrl.text = _fmt(picked);
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an amount greater than zero')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await _service.addPayment(
        partnerId: widget.partnerId,
        amount: amount,
        date: _date,
        mode: _mode,
        note: _noteCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save payment: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Add Payment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amountCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Amount received',
                prefixIcon: Icon(Icons.currency_rupee),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _dateCtrl,
              readOnly: true,
              decoration: const InputDecoration(
                labelText: 'Payment date',
                suffixIcon: Icon(Icons.calendar_today, size: 18),
              ),
              onTap: _pickDate,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _mode,
              decoration: const InputDecoration(labelText: 'Mode'),
              items: Partner.paymentModes
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: (v) => setState(() => _mode = v ?? 'Cash'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: Icon(Icons.notes_outlined),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1A3C6E)),
          onPressed: _busy ? null : _save,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Text('Save Payment'),
        ),
      ],
    );
  }
}

// ── Link students sheet ──────────────────────────────────────────────────────

class _LinkStudentsSheet extends StatefulWidget {
  final List<StudentModel> students;
  final List<String> selectedIds;

  const _LinkStudentsSheet({
    required this.students,
    required this.selectedIds,
  });

  @override
  State<_LinkStudentsSheet> createState() => _LinkStudentsSheetState();
}

class _LinkStudentsSheetState extends State<_LinkStudentsSheet> {
  final _searchCtrl = TextEditingController();
  late Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.selectedIds.toSet();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<StudentModel> get _visible {
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = widget.students.where((s) {
      if (q.isEmpty) return true;
      return '${s.name} ${s.fathersName} ${s.rollNo} ${s.course} '
              '${s.college} ${s.admissionYear} ${s.primaryPhone} ${s.hnmcNo}'
          .toLowerCase()
          .contains(q);
    }).toList()
      ..sort((a, b) {
        final byYear = b.admissionYear.compareTo(a.admissionYear);
        return byYear != 0
            ? byYear
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (context, controller) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(children: [
                const Icon(Icons.link, color: Color(0xFF1A3C6E)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Link Students (${_selected.length} selected)',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      if (_selected.isEmpty) {
                        for (final s in visible) {
                          if (s.id != null) _selected.add(s.id!);
                        }
                      } else {
                        _selected = {};
                      }
                    });
                  },
                  child: Text(_selected.isEmpty ? 'Select all' : 'Clear'),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search by name, father name, roll no, phone',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(_searchCtrl.clear),
                        )
                      : null,
                  isDense: true,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          widget.students.isEmpty
                              ? 'No students found in Student Management.'
                              : 'No students match this search.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: controller,
                      itemCount: visible.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: Colors.grey.shade100),
                      itemBuilder: (_, i) {
                        final s = visible[i];
                        final id = s.id;
                        final checked =
                            id != null && _selected.contains(id);
                        return CheckboxListTile(
                          value: checked,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: id == null
                              ? null
                              : (v) => setState(() {
                                    if (v == true) {
                                      _selected.add(id);
                                    } else {
                                      _selected.remove(id);
                                    }
                                  }),
                          title: Text(
                            s.name.isEmpty ? '(no name)' : s.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Roll No: ${s.rollNo.isEmpty ? '—' : s.rollNo}'
                                '  •  Father: ${s.fathersName.isEmpty ? '—' : s.fathersName}',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey.shade700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${s.course}  •  ${s.college}'
                                '${s.admissionYear > 0 ? '  •  ${s.admissionYear}' : ''}',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1A3C6E)),
                      onPressed: () =>
                          Navigator.pop(context, _selected.toList()),
                      child: const Text('Save Links'),
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

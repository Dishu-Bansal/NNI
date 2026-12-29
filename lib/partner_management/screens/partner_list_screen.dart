import 'package:flutter/material.dart';

import '../../access/app_session.dart';
import '../../access/session_service.dart';
import '../../access/widgets/no_access_screen.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/pagination_bar.dart';
import '../models/partner_model.dart';
import '../services/firebase_partner_service.dart';
import 'partner_detail_screen.dart';
import 'partner_form_screen.dart';

/// Admission Partners: partners who send students to the institute, the
/// amount finalized with each, what has been received so far (in parts) and
/// how many students are linked to them.
class PartnerListScreen extends StatefulWidget {
  const PartnerListScreen({super.key});

  @override
  State<PartnerListScreen> createState() => _PartnerListScreenState();
}

class _PartnerListScreenState extends State<PartnerListScreen> {
  final _service = FirebasePartnerService();
  final _sessionService = SessionService();
  late final Stream<AppSession?> _sessionStream =
      _sessionService.watchSession();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppSession?>(
      stream: _sessionStream,
      builder: (context, snap) {
        final session = snap.data;
        if (snap.connectionState == ConnectionState.waiting &&
            !snap.hasData) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (session == null) {
          return const Scaffold(body: SizedBox.shrink());
        }
        if (!session.canAccessPartners) {
          return noAccessScaffold(
              module: 'Partner Management', drawer: const AppDrawer());
        }
        return _content();
      },
    );
  }

  Widget _content() {
    final isNarrow = MediaQuery.of(context).size.width < 600;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: const Text('Partner Management',
            style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          if (isNarrow)
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Add Partner',
              onPressed: _openForm,
            ),
        ],
      ),
      body: _PartnersTab(service: _service, onOpen: _openDetail),
      floatingActionButton: !isNarrow
          ? FloatingActionButton.extended(
              onPressed: _openForm,
              backgroundColor: const Color(0xFF1A3C6E),
              icon: const Icon(Icons.handshake_outlined, color: Colors.white),
              label: const Text('Add Partner',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w600)),
            )
          : null,
    );
  }

  Future<void> _openForm() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PartnerFormScreen()),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Partner saved')),
      );
    }
  }

  void _openDetail(Partner partner) {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => PartnerDetailScreen(partner: partner)),
    );
  }
}

// ── Partners list ────────────────────────────────────────────────────────────

class _PartnersTab extends StatefulWidget {
  final FirebasePartnerService service;
  final void Function(Partner) onOpen;

  const _PartnersTab({required this.service, required this.onOpen});

  @override
  State<_PartnersTab> createState() => _PartnersTabState();
}

class _PartnersTabState extends State<_PartnersTab> {
  static const _pageSize = 10;

  final _searchCtrl = TextEditingController();
  late final Stream<List<Partner>> _partnersStream =
      widget.service.watchAll();
  late final Stream<List<PartnerPayment>> _paymentsStream =
      widget.service.watchAllPayments();
  int _page = 1;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _delete(Partner partner) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.delete_outline, color: Colors.red),
          SizedBox(width: 8),
          Text('Delete partner?'),
        ]),
        content: Text(
          'This removes '
          '${partner.name.isEmpty ? 'this partner' : partner.name}'
          ' and all payment records received from them. This cannot be '
          'undone.',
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
      await widget.service.delete(partner.id!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Partner deleted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete partner: $e')),
      );
    }
  }

  Future<void> _edit(Partner partner) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => PartnerFormScreen(existing: partner)),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Partner saved')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Partner>>(
      stream: _partnersStream,
      builder: (context, partnerSnap) {
        if (partnerSnap.connectionState == ConnectionState.waiting &&
            !partnerSnap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final partners = partnerSnap.data ?? [];
        return StreamBuilder<List<PartnerPayment>>(
          stream: _paymentsStream,
          builder: (context, paymentSnap) {
            final payments = paymentSnap.data ?? [];
            final paidByPartner = PartnersCalc.paidByPartner(payments);

            final q = _searchCtrl.text.trim().toLowerCase();
            final filtered = partners.where((p) {
              if (q.isEmpty) return true;
              return '${p.name} ${p.phone} ${p.location}'
                  .toLowerCase()
                  .contains(q);
            }).toList();

            final totalPages =
                filtered.isEmpty ? 1 : (filtered.length / _pageSize).ceil();
            final page = _page < 1 ? 1 : (_page > totalPages ? totalPages : _page);
            final start = (page - 1) * _pageSize;
            final slice = filtered.isEmpty
                ? const <Partner>[]
                : filtered.sublist(
                    start, (start + _pageSize).clamp(0, filtered.length));

            final grandFinalized = filtered.fold(
                0.0, (sum, p) => sum + p.totalFinalized);
            final grandPaid = filtered.fold(
                0.0,
                (sum, p) =>
                    sum + (paidByPartner[p.id] ?? 0));

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() => _page = 1),
                    decoration: InputDecoration(
                      hintText: 'Search by name, phone, location',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () => setState(() {
                                _searchCtrl.clear();
                                _page = 1;
                              }),
                            )
                          : null,
                      isDense: true,
                    ),
                  ),
                ),
                if (partners.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                    child: Wrap(spacing: 16, runSpacing: 4, children: [
                      _summaryChip('${filtered.length} partners',
                          const Color(0xFF1A3C6E)),
                      _summaryChip('Finalized ${partnerMoney(grandFinalized)}',
                          const Color(0xFF1A3C6E)),
                      _summaryChip('Received ${partnerMoney(grandPaid)}',
                          const Color(0xFF2E7D32)),
                      _summaryChip(
                          'Pending ${partnerMoney(PartnersCalc.pendingFor(grandFinalized, grandPaid))}',
                          Colors.red.shade700),
                    ]),
                  ),
                Expanded(
                  child: partners.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(32),
                            child: Text(
                              'No partners yet.\nUse Add Partner to create one.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                        )
                      : filtered.isEmpty
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(32),
                                child: Text(
                                  'No partners match this search.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.grey),
                                ),
                              ),
                            )
                          : MediaQuery.of(context).size.width < 600
                              ? ListView.separated(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: slice.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (_, i) {
                                    final p = slice[i];
                                    final paid = paidByPartner[p.id] ?? 0;
                                    return _PartnerCard(
                                      partner: p,
                                      paid: paid,
                                      serial: start + i + 1,
                                      onOpen: () => widget.onOpen(p),
                                      onEdit: () => _edit(p),
                                      onDelete: () => _delete(p),
                                    );
                                  },
                                )
                              : _PartnerTable(
                                  partners: slice,
                                  paidByPartner: paidByPartner,
                                  serialBase: start,
                                  onOpen: widget.onOpen,
                                  onEdit: _edit,
                                  onDelete: _delete,
                                ),
                ),
                if (filtered.isNotEmpty)
                  PaginationBar(
                    currentPage: page,
                    totalPages: totalPages,
                    totalCount: filtered.length,
                    pageSize: _pageSize,
                    onPageChanged: (p) => setState(() => _page = p),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _summaryChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

// ── Table (wide screens) ─────────────────────────────────────────────────────

class _PartnerTable extends StatelessWidget {
  final List<Partner> partners;
  final Map<String, double> paidByPartner;
  final int serialBase;
  final void Function(Partner) onOpen;
  final void Function(Partner) onEdit;
  final void Function(Partner) onDelete;

  const _PartnerTable({
    required this.partners,
    required this.paidByPartner,
    required this.serialBase,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        Container(
          color: const Color(0xFF1A3C6E).withValues(alpha: 0.07),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: const [
            Expanded(flex: 1, child: _HeaderText('S.No')),
            Expanded(flex: 4, child: _HeaderText('Partner')),
            Expanded(flex: 3, child: _HeaderText('Location')),
            Expanded(flex: 2, child: _HeaderText('Finalized')),
            Expanded(flex: 2, child: _HeaderText('Received')),
            Expanded(flex: 2, child: _HeaderText('Pending')),
            Expanded(flex: 1, child: _HeaderText('Students')),
            Expanded(flex: 1, child: _HeaderText('Actions')),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            itemCount: partners.length,
            separatorBuilder: (_, _) =>
                Divider(height: 1, color: Colors.grey.shade100),
            itemBuilder: (_, i) {
              final p = partners[i];
              final paid = paidByPartner[p.id] ?? 0;
              final pending =
                  PartnersCalc.pendingFor(p.totalFinalized, paid);
              return InkWell(
                onTap: () => onOpen(p),
                child: Container(
                  color: i.isEven ? Colors.white : Colors.grey.shade50,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(children: [
                    Expanded(
                      flex: 1,
                      child: Text('${serialBase + i + 1}',
                          style: TextStyle(
                              fontSize: 13, color: Colors.grey.shade800)),
                    ),
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name.isEmpty ? '(no name)' : p.name,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          Text(
                            p.phone.isEmpty ? '—' : p.phone,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        p.location.isEmpty ? '—' : p.location,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13, color: Colors.grey.shade800),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        partnerMoney(p.totalFinalized),
                        style: TextStyle(
                            fontSize: 13, color: Colors.grey.shade800),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        partnerMoney(paid),
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF2E7D32)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        partnerMoney(pending),
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: pending > 0
                                ? Colors.red.shade700
                                : const Color(0xFF2E7D32)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text('${p.studentIds.length}',
                          style: TextStyle(
                              fontSize: 13, color: Colors.grey.shade800)),
                    ),
                    Expanded(
                      flex: 1,
                      child: Row(children: [
                        IconButton(
                          onPressed: () => onEdit(p),
                          icon: const Icon(Icons.edit_outlined,
                              size: 18, color: Color(0xFF1A3C6E)),
                          tooltip: 'Edit',
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          onPressed: () => onDelete(p),
                          icon: const Icon(Icons.delete_outline,
                              size: 18, color: Colors.red),
                          tooltip: 'Delete',
                          visualDensity: VisualDensity.compact,
                        ),
                      ]),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _HeaderText extends StatelessWidget {
  final String text;

  const _HeaderText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: Color(0xFF1A3C6E),
            fontSize: 13));
  }
}

// ── Mobile card ──────────────────────────────────────────────────────────────

class _PartnerCard extends StatelessWidget {
  final Partner partner;
  final double paid;
  final int serial;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PartnerCard({
    required this.partner,
    required this.paid,
    required this.serial,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final pending = PartnersCalc.pendingFor(partner.totalFinalized, paid);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor:
                      const Color(0xFF1A3C6E).withValues(alpha: 0.12),
                  child: Text(
                    partner.name.trim().isEmpty
                        ? '?'
                        : partner.name.trim().characters.first.toUpperCase(),
                    style: const TextStyle(
                        color: Color(0xFF1A3C6E),
                        fontWeight: FontWeight.w700,
                        fontSize: 14),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(partner.name.isEmpty ? '(no name)' : partner.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(
                        'S.No $serial'
                        '${partner.phone.isNotEmpty ? '  •  ${partner.phone}' : ''}'
                        '${partner.location.isNotEmpty ? '  •  ${partner.location}' : ''}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'edit',
                        child: Row(children: [
                          Icon(Icons.edit_outlined, size: 16),
                          SizedBox(width: 8),
                          Text('Edit'),
                        ])),
                    PopupMenuItem(
                        value: 'delete',
                        child: Row(children: [
                          Icon(Icons.delete_outline,
                              size: 16, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Delete',
                              style: TextStyle(color: Colors.red)),
                        ])),
                  ],
                ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                _amount('Finalized', partnerMoney(partner.totalFinalized),
                    Colors.grey.shade800),
                _amount('Received', partnerMoney(paid),
                    const Color(0xFF2E7D32)),
                _amount('Pending', partnerMoney(pending),
                    pending > 0
                        ? Colors.red.shade700
                        : const Color(0xFF2E7D32)),
              ]),
              if (partner.studentIds.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '${partner.studentIds.length} student'
                  '${partner.studentIds.length == 1 ? '' : 's'} linked',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.blueGrey.shade600),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _amount(String label, String value, Color color) {
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
        const SizedBox(height: 2),
        Text(value,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w800, color: color)),
      ]),
    );
  }
}

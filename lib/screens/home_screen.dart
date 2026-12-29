import 'package:flutter/material.dart';

import '../access/app_session.dart';
import '../access/session_service.dart';
import '../fees/screens/fees_management_screen.dart';
import '../partner_management/screens/partner_list_screen.dart';
import '../staff_management/screens/staff_list_screen.dart';
import '../student_management/screens/student_list_screen.dart';
import '../widgets/app_drawer.dart';

/// Landing page shown after a successful login: quick links to the modules
/// the signed-in user may access (per their live access flags), and a side
/// drawer with a Log Out button.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _sessionService = SessionService();
  late final Stream<AppSession?> _sessionStream =
      _sessionService.watchSession();

  /// One module entry on the landing page. [logo] replaces the plain icon
  /// when a module has its own mark (Partner Management).
  Widget _moduleButton({
    required BuildContext context,
    required IconData icon,
    required String label,
    required Widget destination,
    Widget? logo,
  }) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () => Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => destination),
        ),
        icon: logo ?? Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }

  /// Partner Management mark: the handshake icon inside a ringed badge, so
  /// the module stands out from the plain module icons on the same page.
  Widget _partnerLogo({double size = 18}) {
    return Container(
      width: size + 12,
      height: size + 12,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        shape: BoxShape.circle,
        border: Border.all(
            color: Colors.white.withValues(alpha: 0.65), width: 1.2),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.handshake, size: size, color: Colors.white),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppSession?>(
      stream: _sessionStream,
      builder: (context, snap) {
        final session = snap.data;
        // Still resolving the first event: show a loader. A resolved null
        // session means signed out (main.dart routes to login on the same
        // auth event), so render nothing instead of spinning forever.
        if (snap.connectionState == ConnectionState.waiting &&
            !snap.hasData) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (session == null) {
          return const Scaffold(body: SizedBox.shrink());
        }
        final showStudents = session.canAccessStudents;
        final showFees = session.canAccessFees;
        final showStaff = session.canAccessStaff;
        final showPartners = session.canAccessPartners;
        final modules = <Widget>[
          if (showStudents)
            _moduleButton(
              context: context,
              icon: Icons.people_outline,
              label: 'Student Management',
              destination: const StudentListScreen(),
            ),
          if (showFees)
            _moduleButton(
              context: context,
              icon: Icons.receipt_long_outlined,
              label: 'Fees Management',
              destination: const FeesManagementScreen(),
            ),
          if (showStaff)
            _moduleButton(
              context: context,
              icon: Icons.badge_outlined,
              label: 'Staff Management',
              destination: const StaffListScreen(),
            ),
          if (showPartners)
            _moduleButton(
              context: context,
              icon: Icons.handshake_outlined,
              label: 'Partner Management',
              destination: const PartnerListScreen(),
              logo: _partnerLogo(),
            ),
        ];
        return Scaffold(
          appBar: AppBar(title: const Text('NNI')),
          drawer: const AppDrawer(),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check_circle_outline,
                      size: 72, color: Color(0xFF2E7D32)),
                  const SizedBox(height: 16),
                  const Text(
                    'Login Successful',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Welcome${session.email.isNotEmpty ? ', ${session.email}' : ''}',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 14, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 28),
                  for (var i = 0; i < modules.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    modules[i],
                  ],
                  if (modules.isEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'You currently have no module access.\nPlease contact the admin.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 13, color: Colors.grey.shade600),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

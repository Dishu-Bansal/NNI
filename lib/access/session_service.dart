import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart';
import 'app_session.dart';

/// Resolves the signed-in user's access flags live from Firestore.
///
/// Admins are hardcoded here and always have full access. Every other
/// account gets a `users/{uid}` document (auto-created with defaults on
/// first login); the admin edits its three flags from the Access
/// Management screen and changes stream to signed-in devices live.
class SessionService {
  /// Hardcoded admin emails (compared case-insensitively).
  static const List<String> adminEmails = [
    'pavitarpanghal@gmail.com',
    'dishu1bansal@gmail.com',
  ];

  static bool isAdminEmail(String? email) =>
      adminEmails.contains((email ?? '').trim().toLowerCase());

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const _collection = 'users';

  /// Defaults for brand-new accounts: student + fees + staff + partner
  /// modules allowed, staff salary and total pending fees hidden (except
  /// the salary-exception accounts in [isSalaryDefaultAllowEmail]).
  static const bool _defaultStudents = true;
  static const bool _defaultFees = true;
  static const bool _defaultStaff = true;
  static const bool _defaultPartners = true;
  static const bool _defaultSalary = false;
  static const bool _defaultPending = false;

  /// Live session for the signed-in user (null when signed out).
  Stream<AppSession?> watchSession() {
    return FirebaseAuth.instance.authStateChanges().asyncExpand((user) {
      if (user == null) return Stream<AppSession?>.value(null);
      final email = (user.email ?? '').trim().toLowerCase();
      if (isAdminEmail(email)) {
        return Stream<AppSession?>.value(AppSession(
          uid: user.uid,
          email: email,
          isAdmin: true,
          canAccessStudents: true,
          canAccessFees: true,
          canAccessStaff: true,
          canAccessPartners: true,
          canViewStaffSalary: true,
          canViewTotalPending: true,
        ));
      }
      return _db
          .collection(_collection)
          .doc(user.uid)
          .snapshots()
          .asyncMap((doc) async {
        if (!doc.exists) {
          // First login: inherit flags from a pre-provisioned doc for this
          // email (created by the admin's one-time helper) when one exists,
          // otherwise fall back to the defaults.
          var students = _defaultStudents;
          var fees = _defaultFees;
          var staff = _defaultStaff;
          var partners = _defaultPartners;
          var salary = isSalaryDefaultAllowEmail(email) ? true : _defaultSalary;
          var pending = _defaultPending;
          String? seedDocId;
          final seed = await _db
              .collection(_collection)
              .where('email', isEqualTo: email)
              .limit(1)
              .get();
          if (seed.docs.isNotEmpty) {
            final s = seed.docs.first.data();
            students = s['canAccessStudents'] as bool? ?? students;
            fees = s['canAccessFees'] as bool? ?? fees;
            staff = s['canAccessStaff'] as bool? ?? staff;
            partners = s['canAccessPartners'] as bool? ?? partners;
            salary = s['canViewStaffSalary'] as bool? ?? salary;
            pending = s['canViewTotalPending'] as bool? ?? pending;
            seedDocId = seed.docs.first.id;
          }
          final now = DateTime.now().toIso8601String();
          await _db.collection(_collection).doc(user.uid).set({
            'email': email,
            'canAccessStudents': students,
            'canAccessFees': fees,
            'canAccessStaff': staff,
            'canAccessPartners': partners,
            'canViewStaffSalary': salary,
            'canViewTotalPending': pending,
            'createdAt': now,
            'updatedAt': now,
            'updatedBy': email,
          });
          // The uid doc is now the source of truth; drop the consumed
          // pre-provisioned doc so each account appears once.
          if (seedDocId != null && seedDocId != user.uid) {
            await _db.collection(_collection).doc(seedDocId).delete();
          }
          return AppSession(
            uid: user.uid,
            email: email,
            isAdmin: false,
            canAccessStudents: students,
            canAccessFees: fees,
            canAccessStaff: staff,
            canAccessPartners: partners,
            canViewStaffSalary: salary,
            canViewTotalPending: pending,
          );
        }
        final d = doc.data()!;
        return AppSession(
          uid: user.uid,
          email: email,
          isAdmin: false,
          canAccessStudents: d['canAccessStudents'] ?? _defaultStudents,
          canAccessFees: d['canAccessFees'] ?? _defaultFees,
          canAccessStaff: d['canAccessStaff'] ?? _defaultStaff,
          canAccessPartners: d['canAccessPartners'] ?? _defaultPartners,
          canViewStaffSalary: d['canViewStaffSalary'] as bool? ??
              (isSalaryDefaultAllowEmail(email) ? true : _defaultSalary),
          canViewTotalPending: d['canViewTotalPending'] ?? _defaultPending,
        );
      });
    });
  }

  /// All accounts for the admin dropdown, ordered by email.
  Stream<List<AppUser>> watchUsers() {
    return _db
        .collection(_collection)
        .orderBy('email')
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => AppUser.fromDoc(d.id, d.data())).toList());
  }

  /// Persists the access flags for one account (admin only by policy).
  Future<void> updatePermissions({
    required String uid,
    required bool students,
    required bool fees,
    required bool staff,
    required bool partners,
    required bool salary,
    required bool pending,
  }) {
    final by = FirebaseAuth.instance.currentUser?.email ?? '';
    return _db.collection(_collection).doc(uid).update({
      'canAccessStudents': students,
      'canAccessFees': fees,
      'canAccessStaff': staff,
      'canAccessPartners': partners,
      'canViewStaffSalary': salary,
      'canViewTotalPending': pending,
      'updatedAt': DateTime.now().toIso8601String(),
      'updatedBy': by,
    });
  }

  /// Creates a new email/password login for a staff member (admin only by
  /// policy) and returns its access row. The account is created through a
  /// secondary Firebase app so the admin stays signed in. Flags pre-set
  /// for this email via the seed helper are inherited, otherwise the
  /// defaults apply.
  Future<AppUser> createAccount({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    FirebaseApp secondary;
    try {
      secondary = Firebase.app('account-creator');
    } on FirebaseException {
      secondary = await Firebase.initializeApp(
        name: 'account-creator',
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    final secondaryAuth = FirebaseAuth.instanceFor(app: secondary);
    try {
      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email: normalized,
        password: password,
      );
      final uid = cred.user!.uid;
      var students = _defaultStudents;
      var fees = _defaultFees;
      var staff = _defaultStaff;
      var partners = _defaultPartners;
      var salary =
          isSalaryDefaultAllowEmail(normalized) ? true : _defaultSalary;
      var pending = _defaultPending;
      String? seedDocId;
      final seed = await _db
          .collection(_collection)
          .where('email', isEqualTo: normalized)
          .limit(1)
          .get();
      if (seed.docs.isNotEmpty && seed.docs.first.id != uid) {
        final s = seed.docs.first.data();
        students = s['canAccessStudents'] as bool? ?? students;
        fees = s['canAccessFees'] as bool? ?? fees;
        staff = s['canAccessStaff'] as bool? ?? staff;
        partners = s['canAccessPartners'] as bool? ?? partners;
        salary = s['canViewStaffSalary'] as bool? ?? salary;
        pending = s['canViewTotalPending'] as bool? ?? pending;
        seedDocId = seed.docs.first.id;
      }
      final now = DateTime.now().toIso8601String();
      await _db.collection(_collection).doc(uid).set({
        'email': normalized,
        'canAccessStudents': students,
        'canAccessFees': fees,
        'canAccessStaff': staff,
        'canAccessPartners': partners,
        'canViewStaffSalary': salary,
        'canViewTotalPending': pending,
        'createdAt': now,
        'updatedAt': now,
        'updatedBy': FirebaseAuth.instance.currentUser?.email ?? '',
      });
      if (seedDocId != null) {
        await _db.collection(_collection).doc(seedDocId).delete();
      }
      return AppUser(
        uid: uid,
        email: normalized,
        canAccessStudents: students,
        canAccessFees: fees,
        canAccessStaff: staff,
        canAccessPartners: partners,
        canViewStaffSalary: salary,
        canViewTotalPending: pending,
      );
    } finally {
      await secondaryAuth.signOut();
    }
  }
}

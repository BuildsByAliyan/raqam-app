// lib/services/auth_service.dart
//
// Sab authentication logic yahan hai. Screens (login_screen.dart,
// signup_screen.dart, otp_verification.dart, forgot_password_screen.dart)
// isse call karenge — screens ke andar seedha Firebase code nahi likhna.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:otp/otp.dart'; // TOTP codes for the Authenticator-App 2FA method
import 'package:shared_preferences/shared_preferences.dart'; // local "accepted session" marker

import '../demo/demo_backend.dart';

// Shared instance — import this file and use `authService` directly from
// any screen (login_screen.dart, signup_screen.dart, welcome_screen.dart,
// etc.) instead of creating a new AuthService() each time.
final AuthService authService = AuthService();

class AuthService {
  final FirebaseAuth _auth = demoAuth;
  final FirebaseFirestore _firestore = demoDb;

  // Abhi kaunsa user login hai (ya null agar koi nahi)
  User? get currentUser => _auth.currentUser;

  // Kya is account per pehle se koi email/password credential set hai?
  // Google ya Phone se sign-in/sign-up karne wale accounts ke paas
  // shuru mein koi password nahi hota — security_center_screen.dart
  // isse decide karta hai ke "Change Password" dikhana hai ya "Set
  // Password" (kyunki "current password" maangna un accounts ke liye
  // ghalat hoga jinka koi password kabhi tha hi nahi).
  bool get hasPasswordProvider => true;

  static const _passwordKey = 'demo_password';
  static const _emailKey = 'demo_account_email';

  Future<String> _email() async =>
      (await SharedPreferences.getInstance()).getString(_emailKey) ?? demoEmail;

  Future<String> _password() async =>
      (await SharedPreferences.getInstance()).getString(_passwordKey) ??
      demoPassword;

  Future<void> _startSession(String email) async {
    await _auth.signInWithEmailAndPassword(email: email, password: 'demo');
    await (await SharedPreferences.getInstance()).setString(sessionKey, email);
  }

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // ─────────────────────────────────────────────
  // EMAIL + PASSWORD SIGNUP  (signup_screen.dart)
  // ─────────────────────────────────────────────
  /// Demo signup: account sirf isi phone par banta hai.
  Future<String?> signUpWithEmail({
    required String email,
    required String password,
    String? name,
    String? shopName,
  }) async {
    if (password.length < 6) return _friendlyError('weak-password');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_emailKey, email.trim().toLowerCase());
    await prefs.setString(_passwordKey, password);
    await _firestore.collection('users').doc(demoUid).set({
      if (name != null && name.isNotEmpty) 'name': name,
      if (shopName != null && shopName.isNotEmpty) 'shopName': shopName,
      'email': email,
    }, SetOptions(merge: true));
    await _startSession(email);
    return null;
  }

  Future<String?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final e = email.trim().toLowerCase();
    final isDemo = e == demoEmail && password == demoPassword;
    final isOwn = e == await _email() && password == await _password();
    if (!isDemo && !isOwn) {
      return 'Email ya password ghalat hai. Demo: $demoEmail / $demoPassword';
    }
    await _startSession(e);
    return null;
  }

  // Demo: koi SMS ya email nahi jata. Code 123456 (reset ke liye 1234).
  Future<void> sendOtp({
    required String phoneNumber,
    required Function(String verificationId) onCodeSent,
    required Function(String error) onError,
    required Function(PhoneAuthCredential credential) onAutoVerified,
  }) async {
    onCodeSent('demo-verification');
  }

  Future<String?> verifyOtp({
    required String verificationId,
    required String smsCode,
  }) async {
    if (smsCode != '123456') return _friendlyError('invalid-verification-code');
    await _startSession(await _email());
    return null;
  }

  Future<String?> sendPasswordResetEmail(String email) async => null;

  Future<String?> sendPasswordResetOtp(String email) async => null;

  Future<String?> resetPasswordWithOtp({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (code != '1234') return 'Demo code 1234 hai.';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_emailKey, email.trim().toLowerCase());
    await prefs.setString(_passwordKey, newPassword);
    return null;
  }

  Future<void> signOut() async {
    await (await SharedPreferences.getInstance()).remove(sessionKey);
    await _auth.signOut();
  }

  Future<void> forceLogoutOtherDevices() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final newVersion = DateTime.now().millisecondsSinceEpoch;
    await _firestore.collection('users').doc(user.uid).set(
      {'sessionVersion': newVersion},
      SetOptions(merge: true),
    );

    // This device accepts the new version as its own, so splash_screen.dart
    // won't see a mismatch and sign THIS device out too.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('acceptedSessionVersion', newVersion);
  }

  // ─────────────────────────────────────────────
  // CHANGE EMAIL  (security_center_screen.dart)
  // Same re-auth requirement as changePassword — Firebase also requires
  // proving identity first. It then emails a confirmation link to the
  // NEW address; the login email only actually changes once that link
  // is clicked (Firebase's verifyBeforeUpdateEmail flow), not instantly.
  // ─────────────────────────────────────────────
  Future<String?> changeEmail({
    required String currentPassword,
    required String newEmail,
  }) async {
    if (currentPassword != await _password()) {
      return _friendlyError('wrong-password');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_emailKey, newEmail.trim().toLowerCase());
    await _firestore
        .collection('users')
        .doc(demoUid)
        .set({'email': newEmail}, SetOptions(merge: true));
    return null;
  }

  Future<String?> changePassword({
    String? currentPassword,
    required String newPassword,
  }) async {
    if (currentPassword != await _password()) {
      return _friendlyError('wrong-password');
    }
    await (await SharedPreferences.getInstance())
        .setString(_passwordKey, newPassword);
    return null;
  }

  Future<String?> linkPhoneNumber({
    required String verificationId,
    required String smsCode,
  }) async {
    if (smsCode != '123456') return _friendlyError('invalid-verification-code');
    return null;
  }

  Future<void> saveTwoFactorSecret(String secret) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _firestore.collection('users').doc(user.uid).set(
      {'totpSecret': secret},
      SetOptions(merge: true),
    );
  }

  /// Checks `code` against the TOTP secret, allowing ±1 time-step
  /// (±30s) either side to tolerate normal clock drift between the
  /// phone and the authenticator app.
  bool verifyTotpCode(String secret, String code) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final offsetSteps in [-1, 0, 1]) {
      final t = now + (offsetSteps * 30000);
      final expected = OTP.generateTOTPCodeString(
        secret,
        t,
        length: 6,
        interval: 30,
        algorithm: Algorithm.SHA1,
        isGoogle: true,
      );
      if (expected == code) return true;
    }
    return false;
  }

  // ─────────────────────────────────────────────
  // 2FA — persist the on/off state + chosen method
  // (security_center_screen.dart)
  // ─────────────────────────────────────────────
  Future<void> setTwoFactorEnabled({
    required bool enabled,
    String? method,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _firestore.collection('users').doc(user.uid).set(
      {
        'twoFactorEnabled': enabled,
        if (method != null) 'twoFactorMethod': method,
      },
      SetOptions(merge: true),
    );
  }

  // ─────────────────────────────────────────────
  // LOGIN ALERTS toggle — persist so it stays correct next time
  // security_center_screen.dart opens (previously it silently reset to
  // its default every time since nothing was saved anywhere real).
  // ─────────────────────────────────────────────
  Future<void> setLoginAlertsEnabled(bool enabled) async {
    final user = _auth.currentUser;
    if (user == null) return;
    await _firestore.collection('users').doc(user.uid).set(
      {'loginAlertsEnabled': enabled},
      SetOptions(merge: true),
    );
  }

  // ─────────────────────────────────────────────
  // Firebase ke error codes ko Roman Urdu/simple English message mein badalna
  // ─────────────────────────────────────────────
  String _friendlyError(String code) {
    switch (code) {
      case 'email-already-in-use':
        return 'Ye email pehle se registered hai.';
      case 'invalid-email':
        return 'Email sahi format mein nahi hai.';
      case 'weak-password':
        return 'Password kam se kam 6 characters ka hona chahiye.';
      case 'user-not-found':
        return 'Is email/number se koi account nahi mila.';
      case 'wrong-password':
        return 'Password ghalat hai.';
      case 'invalid-verification-code':
        return 'OTP code ghalat hai.';
      case 'too-many-requests':
        return 'Bohat zyada attempts ho gaye, thodi der baad try karo.';
      case 'requires-recent-login':
        return 'Ye action karne se pehle dobara login karna hoga.';
      case 'credential-already-in-use':
        return 'Ye phone number pehle se kisi aur account se linked hai.';
      case 'provider-already-linked':
        return 'Ye phone number is account se pehle hi linked hai.';
      default:
        return 'Kuch ghalat ho gaya. Dobara koshish karo.';
    }
  }
}
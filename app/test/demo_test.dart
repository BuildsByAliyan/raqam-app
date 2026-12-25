import 'package:flutter_test/flutter_test.dart';
import 'package:raqam/demo/demo_backend.dart';
import 'package:raqam/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('demo data loads and demo login works', () async {
    SharedPreferences.setMockInitialValues({});
    await initDemoBackend();

    final user = demoDb.collection('users').doc(demoUid);
    expect((await user.collection('stock').get()).docs, isNotEmpty);
    expect((await user.collection('invoices').get()).docs, isNotEmpty);

    expect(await authService.signInWithEmail(email: demoEmail, password: 'x'),
        isNotNull);
    expect(
        await authService.signInWithEmail(
            email: demoEmail, password: demoPassword),
        isNull);
    expect(authService.currentUser?.uid, demoUid);
  });
}

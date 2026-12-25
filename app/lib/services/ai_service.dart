import '../demo/demo_backend.dart';

final AIService aiService = AIService();

/// Demo assistant: farzi data se seedhe jawab. Asli AI client version mein.
class AIService {
  Future<String> sendMessage({
    required String message,
    List<Map<String, String>>? history,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final q = message.toLowerCase();
    final user = demoDb.collection('users').doc(demoUid);

    if (q.contains('udhaar') || q.contains('udhar')) {
      final docs = (await user.collection('udhaar').get()).docs;
      final total = docs.fold<num>(0, (s, d) => s + (d.data()['amount'] as num));
      final names = docs.map((d) => '${d.data()['name']}: Rs ${(d.data()['amount'] as num).round()}');
      return 'Khata mein Rs ${total.round()} lena baaki hai.\n${names.join('\n')}';
    }
    if (q.contains('stock') || q.contains('maal')) {
      final docs = (await user.collection('stock').get()).docs;
      final low = docs.where((d) =>
          (d.data()['quantity'] as num) <= (d.data()['minQuantity'] as num));
      if (low.isEmpty) return 'Sab items ka stock theek hai.';
      return 'Yeh items kam hain:\n${low.map((d) => '${d.data()['name']}: ${d.data()['quantity']}').join('\n')}';
    }
    if (q.contains('kharcha') || q.contains('expense')) {
      final docs = (await user.collection('expenses').get()).docs;
      final total = docs.fold<num>(0, (s, d) => s + (d.data()['amount'] as num));
      return 'Likha hua kharcha Rs ${total.round()} hai.';
    }
    if (q.contains('sale') || q.contains('bill') || q.contains('kamai')) {
      final docs = (await user.collection('invoices').get()).docs;
      return 'Abhi tak ${docs.length} bill bane hain. Tafseel Sales Analytics mein dekhein.';
    }
    return 'Main demo assistant hoon. Udhaar, stock, sale ya kharcha ke baare mein poochhein.';
  }
}

class AIBackendNotConfiguredException implements Exception {}

class AIBackendException implements Exception {
  final String message;
  AIBackendException(this.message);
  @override
  String toString() => message;
}

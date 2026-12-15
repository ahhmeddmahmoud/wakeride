import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AccountService {
  static const _timeout = Duration(seconds: 20);

  /// Deletes the rider's trips, saved routes, profile document and sign-in.
  ///
  /// The caller must re-authenticate first: Firebase refuses to delete an old
  /// session, and the data must not be removed while the account stays.
  static Future<void> deleteAccount(User user) async {
    final userDoc =
        FirebaseFirestore.instance.collection('users').doc(user.uid);
    // Firestore does not remove subcollections with their parent document.
    await _deleteAll(userDoc.collection('trips'));
    await _deleteAll(userDoc.collection('savedTrips'));
    await userDoc.delete().timeout(_timeout);
    await user.delete().timeout(_timeout);
  }

  static Future<void> _deleteAll(
      CollectionReference<Map<String, dynamic>> collection) async {
    while (true) {
      // A batch takes at most 500 writes, so delete page by page.
      final page = await collection
          .limit(400)
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      if (page.docs.isEmpty) return;
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in page.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit().timeout(_timeout);
    }
  }
}

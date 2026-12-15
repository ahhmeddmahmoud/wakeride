import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../data/services/account_service.dart';
import '../../data/services/trip_repository.dart';
import '../../data/services/user_prefs_service.dart';

/// Warns the rider, checks it is really them, then deletes the account.
Future<void> confirmAndDeleteAccount(BuildContext context) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return;
  // Taken before any await: the screen may be gone afterwards.
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final tripRepo = Provider.of<TripRepository>(context, listen: false);

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete account?'),
      content: const Text(
        'Your account, trips and saved routes will be deleted for good. '
        'This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text('Delete', style: TextStyle(color: AppColors.alert)),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  var loading = false;
  try {
    final credential = await _askCredential(context, user);
    if (credential == null) return; // Cancelled.

    if (!navigator.mounted) return;
    loading = true;
    unawaited(showDialog<void>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    ));

    await user.reauthenticateWithCredential(credential);
    await tripRepo.endTrip(arrived: false);
    await AccountService.deleteAccount(user);

    // The account is gone. Cleaning up the phone must not report a failure.
    try {
      await UserPrefsService.clearLog();
      await GoogleSignIn().signOut();
    } catch (_) {}
    navigator.pushNamedAndRemoveUntil('/login', (route) => false);
    messenger.showSnackBar(
      const SnackBar(content: Text('Your account was deleted.')),
    );
  } catch (error) {
    debugPrint('Account deletion failed (${error.runtimeType}).');
    if (loading) navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text(_errorMessage(error))));
  }
}

/// Password accounts type the password again; Google accounts pick the
/// account again. Returns null when the rider cancels.
Future<AuthCredential?> _askCredential(BuildContext context, User user) async {
  final usesPassword =
      user.providerData.any((info) => info.providerId == 'password');
  if (usesPassword) {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _PasswordDialog(),
    );
    if (password == null || password.isEmpty) return null;
    return EmailAuthProvider.credential(
      email: user.email ?? '',
      password: password,
    );
  }

  final googleUser = await GoogleSignIn().signIn();
  if (googleUser == null) return null;
  final auth = await googleUser.authentication;
  return GoogleAuthProvider.credential(
    accessToken: auth.accessToken,
    idToken: auth.idToken,
  );
}

String _errorMessage(Object error) {
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'Wrong password. Your account was not deleted.';
      case 'user-mismatch':
        return 'Choose the same Google account you signed in with.';
      case 'network-request-failed':
        return 'No internet connection. Try again.';
    }
  }
  return 'Could not delete the account. Check your connection and try again.';
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enter your password'),
      content: TextField(
        controller: _controller,
        obscureText: true,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Password'),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text('Delete', style: TextStyle(color: AppColors.alert)),
        ),
      ],
    );
  }
}

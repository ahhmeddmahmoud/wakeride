import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../widgets/app_ui.dart';
import '../../core/theme/theme_controller.dart';

class PersonalInfoScreen extends StatefulWidget {
  const PersonalInfoScreen({super.key});

  @override
  State<PersonalInfoScreen> createState() => _PersonalInfoScreenState();
}

class _PersonalInfoScreenState extends State<PersonalInfoScreen> {
  final TextEditingController _nameController = TextEditingController();
  String _email = '';
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  // Same field look as the Login / Sign Up screens.
  InputDecoration _decoration({required String hint, required IconData icon}) =>
      appInputDecoration(hint: hint, icon: icon);

  Future<void> _load() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _isLoading = false);
      return;
    }
    _email = user.email ?? '';
    var name = user.displayName ?? '';
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final data = doc.data();
      final fullName = data?['fullName'] as String?;
      if (fullName != null && fullName.trim().isNotEmpty) name = fullName;
      final email = data?['email'] as String?;
      if (email != null && email.trim().isNotEmpty) _email = email;
    } catch (_) {
      // Fall back to the auth profile values.
    }
    if (mounted) {
      setState(() {
        _nameController.text = name;
        _isLoading = false;
      });
    }
  }

  Future<void> _save() async {
    final user = FirebaseAuth.instance.currentUser;
    final name = _nameController.text.trim();
    if (user == null) return;
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name.')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({'fullName': name}, SetOptions(merge: true));
      await user.updateDisplayName(name);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Name updated.')),
        );
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: AppBackHeader(title: 'Personal Information'),
            ),
            Expanded(
              child: user == null
                  ? Center(
                      child: Text('Sign in to edit your info.',
                          style: TextStyle(color: AppColors.secondaryText)))
                  : _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 8),
                              Center(
                                child: CircleAvatar(
                                  radius: 40,
                                  backgroundColor: AppColors.primary,
                                  child: Icon(Icons.person_rounded,
                                      size: 44, color: AppColors.onPrimary),
                                ),
                              ),
                              const SizedBox(height: 28),
                              const AppLabel('Full Name'),
                              TextField(
                                controller: _nameController,
                                textCapitalization: TextCapitalization.words,
                                decoration: _decoration(
                                  hint: 'Your name',
                                  icon: Icons.person_outline_rounded,
                                ),
                              ),
                              const SizedBox(height: 20),
                              const AppLabel('Email'),
                              // The email is display-only (not editable here).
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 18),
                                decoration: BoxDecoration(
                                  color: AppColors.secondary,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.mail_outline_rounded,
                                        color: AppColors.primaryInk),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        _email,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 15,
                                            color: AppColors.secondaryText),
                                      ),
                                    ),
                                    Icon(Icons.lock_outline_rounded,
                                        size: 18,
                                        color: AppColors.secondaryText),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Your email can’t be changed here.',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.secondaryText),
                              ),
                              const SizedBox(height: 28),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: _isSaving ? null : _save,
                                  child: _isSaving
                                      ? SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppColors.onPrimary),
                                        )
                                      : const Text('Save Changes'),
                                ),
                              ),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

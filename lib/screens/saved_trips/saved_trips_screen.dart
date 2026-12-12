import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import 'play_saved_trip.dart';

class SavedTripsScreen extends StatefulWidget {
  const SavedTripsScreen({super.key});

  @override
  State<SavedTripsScreen> createState() => _SavedTripsScreenState();
}

class _SavedTripsScreenState extends State<SavedTripsScreen> {
  // Same pin colours as the Saved Trips list on Home.
  static List<Color> get _pinColors => [
    AppColors.pinOrange,
    AppColors.primaryInk,
    AppColors.pinGreen,
  ];

  // حدود أوضح في الوضع الفاتح (زي باقي الشاشات)
  Color get _strongBorder =>
      AppColors.isDarkMode ? AppColors.border : const Color(0xFFCDD1E0);

  // The stream lives in a field so rebuilds (like a dark-mode toggle)
  // do not restart the Firestore listener and flicker the spinner.
  Stream<QuerySnapshot<Map<String, dynamic>>>? _tripsStream;
  String? _streamUid;

  Stream<QuerySnapshot<Map<String, dynamic>>>? get _stream {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    // Rebuild only when the signed-in user actually changes.
    if (_tripsStream == null || _streamUid != user.uid) {
      _streamUid = user.uid;
      // No orderBy here on purpose: Firestore hides documents whose
      // savedAt is missing or still pending (serverTimestamp). Sorting
      // happens client-side in the builder so every trip stays visible.
      _tripsStream = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('savedTrips')
          .snapshots();
    }
    return _tripsStream;
  }

  int _savedAtMillis(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final value = doc.data()['savedAt'];
    return value is Timestamp ? value.millisecondsSinceEpoch : 0;
  }

  Future<void> _delete(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final ref = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('savedTrips')
        .doc(doc.id);
    // نسخة احتياطية عشان "Undo" يرجّع الرحلة لو اتمسحت بالغلط.
    final backup = Map<String, dynamic>.from(doc.data());
    try {
      await ref.delete();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Saved trip removed'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              ref.set(backup).catchError((_) {});
            },
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
              'Could not remove the saved trip. Check your connection and try again.'),
        ),
      );
    }
  }

  Widget _savedTripCard(BuildContext context, int index,
      QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final start = data['startLocationName'] as String? ?? 'Starting point';
    final destination = data['destinationName'] as String? ?? 'Destination';
    final rawMode = data['transportModeLabel'] as String? ??
        data['transportMode'] as String? ??
        'Route';
    // "Microbus · ميكروباص" → "Microbus" (لغة واحدة، زي الهوم)
    final modeLabel = rawMode.split('·').first.trim();
    final pinColor = _pinColors[index % _pinColors.length];

    final nameStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: AppColors.darkNavy,
    );

    // The decoration lives on the Material (not on an inner Container) so
    // the InkWell ripple is actually visible.
    return Material(
      color: AppColors.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _strongBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // The whole card replays the trip; the play icon is a visual hint.
        onTap: () => playSavedTrip(context, data),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(
            children: [
              Icon(Icons.location_on_rounded, color: pinColor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // الاسمين منفصلين مع سهم بينهم عشان اتجاه السهم ما
                    // يتلخبطش مع النص العربي (RTL)
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            start,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: nameStyle,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            destination,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: nameStyle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      modeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12, color: AppColors.secondaryText),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.primaryInk, width: 1.5),
                ),
                child: Icon(Icons.play_arrow_rounded,
                    color: AppColors.primaryInk, size: 20),
              ),
              PopupMenuButton<String>(
                tooltip: 'Saved trip options',
                icon: Icon(Icons.more_vert_rounded,
                    size: 20, color: AppColors.secondaryText),
                onSelected: (value) {
                  if (value == 'remove') _delete(context, doc);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'remove', child: Text('Remove')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // rebuild on dark mode toggle
    final user = FirebaseAuth.instance.currentUser;
    final stream = _stream;

    return Scaffold(
      // أبيض نقي في الوضع الفاتح (زي باقي الشاشات)، ومن الـ theme في الداكن
      backgroundColor:
          AppColors.isDarkMode ? AppColors.background : Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: نفس مقاسات هيدر الهوم والسجل (فوق 20، ارتفاع 40)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: [
                    // This screen is also a Home tab; only show the back
                    // arrow when there is a page to go back to.
                    if (Navigator.canPop(context)) ...[
                      GestureDetector(
                        onTap: () => Navigator.maybePop(context),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _strongBorder),
                          ),
                          child: Icon(Icons.arrow_back_ios_new_rounded,
                              size: 18, color: AppColors.darkNavy),
                        ),
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Text(
                        'Saved Trips',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppColors.darkNavy,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          Navigator.pushNamed(context, '/select_destination'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add'),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: user == null || stream == null
                  ? Center(
                      child: Text('Sign in to save and view your trips.',
                          style: TextStyle(color: AppColors.secondaryText)))
                  : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: stream,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(
                              child: Text('Could not load saved trips.',
                                  style: TextStyle(
                                      color: AppColors.secondaryText)));
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                              child: CircularProgressIndicator());
                        }
                        // Newest first; trips whose savedAt has not been
                        // written yet sort last instead of disappearing.
                        final docs = snapshot.data!.docs.toList()
                          ..sort((a, b) =>
                              _savedAtMillis(b).compareTo(_savedAtMillis(a)));
                        if (docs.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.bookmark_border_rounded,
                                        size: 56,
                                        color: AppColors.secondaryText),
                                    const SizedBox(height: 12),
                                    Text('No saved trips yet',
                                        style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.darkNavy)),
                                    const SizedBox(height: 6),
                                    Text(
                                        'Tap the bookmark icon in Trip Setup to save a route, and it will appear here.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            color: AppColors.secondaryText)),
                                  ]),
                            ),
                          );
                        }
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                          itemCount: docs.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) =>
                              _savedTripCard(context, index, docs[index]),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
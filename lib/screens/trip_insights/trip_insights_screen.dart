import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/trip_model.dart';

class TripInsightsScreen extends StatelessWidget {
  const TripInsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(child: Text('Please log in to view trip insights.')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Trip Insights')),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('trips')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          final int totalTrips = docs.length;
          final completedDocs = docs.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return data['isCompleted'] == true;
          }).toList();
          final inProgressTrips = totalTrips - completedDocs.length;

          double totalKm = 0;
          int totalMins = 0;

          for (var doc in completedDocs) {
            final data = doc.data() as Map<String, dynamic>;
            final distanceKm = (data['distanceKm'] ?? 0.0).toDouble();
            final mode =
                TripModel.transportModeFromValue(data['transportMode']);
            totalKm += distanceKm;
            totalMins += TripModel.realisticDurationMinutes(
              durationMinutes: (data['durationMinutes'] ?? 0) as int,
              distanceKm: distanceKm,
              transportMode: mode,
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Overview Analytics',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _buildStatCard('Total Trips', '$totalTrips',
                        Icons.route_rounded, Colors.blue),
                    const SizedBox(width: 12),
                    _buildStatCard(
                        'Total Distance',
                        '${totalKm.toStringAsFixed(1)} km',
                        Icons.map_rounded,
                        Colors.green),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildStatCard('Completed Time', '$totalMins min',
                        Icons.timer_rounded, Colors.orange),
                    const SizedBox(width: 12),
                    _buildStatCard('In Progress', '$inProgressTrips',
                        Icons.directions_bus_rounded, Colors.purple),
                  ],
                ),
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.psychology, color: AppColors.primary),
                            SizedBox(width: 8),
                            Text('ETA Model',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'ETA uses linear regression on completed trips for the selected transport type. Until enough matching trips are recorded, it uses a transport-specific estimate.',
                          style: TextStyle(
                              color: AppColors.secondaryText, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 12),
            Text(value,
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(title,
                style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
          ],
        ),
      ),
    );
  }
}

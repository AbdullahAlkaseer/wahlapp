import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class StatisticsScreen extends StatelessWidget {
  const StatisticsScreen({super.key});

  Future<Map<String, int>> getResults() async {
    final snapshot =
        await FirebaseFirestore.instance.collection('votes').get();

    final Map<String, int> results = {};

    for (var doc in snapshot.docs) {
      final party = doc.data()['party'];

      if (party != null) {
        results[party] = (results[party] ?? 0) + 1;
      }
    }

    return results;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistiken'),
      ),
      body: FutureBuilder<Map<String, int>>(
        future: getResults(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final results = snapshot.data!;
          final totalVotes =
              results.values.fold<int>(0, (sum, value) => sum + value);

          if (totalVotes == 0) {
            return const Center(
              child: Text('Noch keine Stimmen vorhanden.'),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: results.entries.map((entry) {
              final percent = (entry.value / totalVotes) * 100;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.key,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: percent / 100,
                        minHeight: 12,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${entry.value} Stimmen (${percent.toStringAsFixed(1)}%)',
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}
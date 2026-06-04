import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ResultsScreen extends StatelessWidget {
  const ResultsScreen({super.key});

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
        title: const Text('Wahlergebnisse'),
      ),
      body: FutureBuilder<Map<String, int>>(
        future: getResults(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final results = snapshot.data!;

          if (results.isEmpty) {
            return const Center(
              child: Text('Noch keine Stimmen vorhanden.'),
            );
          }

          return ListView(
            children: results.entries.map((entry) {
              return Card(
                margin: const EdgeInsets.all(8),
                child: ListTile(
                  title: Text(entry.key),
                  trailing: Text(
                    '${entry.value} Stimmen',
                    style: const TextStyle(fontSize: 18),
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
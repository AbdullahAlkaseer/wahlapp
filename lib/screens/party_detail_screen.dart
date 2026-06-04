import 'package:flutter/material.dart';

class PartyDetailScreen extends StatelessWidget {
  final String partyName;
  final String description;
  final String program;

  const PartyDetailScreen({
    super.key,
    required this.partyName,
    required this.description,
    required this.program,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(partyName),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              partyName,
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Beschreibung',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(description, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 30),
            const Text(
              'Wahlprogramm',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(program, style: const TextStyle(fontSize: 18)),
          ],
        ),
      ),
    );
  }
}
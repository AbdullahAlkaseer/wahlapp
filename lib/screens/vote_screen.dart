import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class VoteScreen extends StatelessWidget {
  final String partyName;

  const VoteScreen({
    super.key,
    required this.partyName,
  });

  Future<void> vote(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return;

    final userDoc =
        FirebaseFirestore.instance.collection('users').doc(user.uid);

    final snapshot = await userDoc.get();

    if (snapshot.exists &&
        snapshot.data() != null &&
        snapshot.data()!['hasVoted'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Du hast bereits abgestimmt.'),
        ),
      );
      return;
    }

    await FirebaseFirestore.instance.collection('votes').add({
      'party': partyName,
      'createdAt': Timestamp.now(),
    });

    await userDoc.set({
      'email': user.email,
      'hasVoted': true,
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Du hast für $partyName abgestimmt ✅'),
      ),
    );

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Abstimmen'),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Möchtest du für $partyName abstimmen?',
              style: const TextStyle(fontSize: 20),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => vote(context),
              child: const Text('Stimme abgeben'),
            ),
          ],
        ),
      ),
    );
  }
}
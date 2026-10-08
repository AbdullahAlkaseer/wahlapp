import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<DocumentSnapshot<Map<String, dynamic>>> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Kein Benutzer angemeldet');
    }

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        title: const Text('Mein Profil'),
      ),
      body: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: _loadUserData(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return const Center(
              child: Text('Profil konnte nicht geladen werden.'),
            );
          }

          final data = snapshot.data?.data();

          final bool isVerified = data?['isVerified'] == true;
          final bool isAdmin = data?['isAdmin'] == true;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const SizedBox(height: 20),

                    const CircleAvatar(
                      radius: 55,
                      backgroundColor: Color(0xFF0D47A1),
                      child: Icon(
                        Icons.person,
                        size: 65,
                        color: Colors.white,
                      ),
                    ),

                    const SizedBox(height: 20),

                    const Text(
                      'Mein Profil',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 30),

                    Card(
                      elevation: 3,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(
                                Icons.email,
                                color: Color(0xFF0D47A1),
                              ),
                              title: const Text('E-Mail'),
                              subtitle: Text(
                                user?.email ?? 'Keine E-Mail vorhanden',
                              ),
                            ),

                            const Divider(),

                            ListTile(
                              leading: Icon(
                                user?.emailVerified == true
                                    ? Icons.check_circle
                                    : Icons.cancel,
                                color: user?.emailVerified == true
                                    ? Colors.green
                                    : Colors.red,
                              ),
                              title: const Text('E-Mail bestätigt'),
                              subtitle: Text(
                                user?.emailVerified == true ? 'Ja' : 'Nein',
                              ),
                            ),

                            const Divider(),

                            ListTile(
                              leading: Icon(
                                isVerified
                                    ? Icons.verified_user
                                    : Icons.gpp_bad,
                                color:
                                    isVerified ? Colors.green : Colors.orange,
                              ),
                              title: const Text('Identität bestätigt'),
                              subtitle: Text(
                                isVerified ? 'Ja' : 'Nein',
                              ),
                            ),

                            if (isAdmin) ...[
                              const Divider(),
                              const ListTile(
                                leading: Icon(
                                  Icons.admin_panel_settings,
                                  color: Color(0xFF0D47A1),
                                ),
                                title: Text('Rolle'),
                                subtitle: Text('Administrator'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    if (!isVerified)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: Colors.orange,
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Deine Identität wurde noch nicht vollständig bestätigt.',
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
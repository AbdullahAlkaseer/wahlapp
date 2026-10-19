import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'admin_dashboard_screen.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  String tr(BuildContext context, String de, String en, String ar) {
    final language = Localizations.localeOf(context).languageCode;
    if (language == 'ar') return ar;
    if (language == 'en') return en;
    return de;
  }

  Future<void> updateBlockedStatus(String userId, bool value) async {
    await FirebaseFirestore.instance.collection('users').doc(userId).update({
      'blocked': value,
    });
  }

  Future<void> updateAdminStatus(String userId, bool value) async {
    await FirebaseFirestore.instance.collection('users').doc(userId).update({
      'isAdmin': value,
    });
  }

  Future<void> updateVerifiedStatus(String userId, bool value) async {
    await FirebaseFirestore.instance.collection('users').doc(userId).update({
      'isVerified': value,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        title: Text(tr(context, 'Admin Bereich', 'Admin Area', 'منطقة الإدارة')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.dashboard),
                label: Text(tr(context, 'Dashboard öffnen', 'Open Dashboard', 'فتح لوحة التحكم')),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const AdminDashboardScreen(),
                    ),
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(tr(
                      context,
                      'Fehler beim Laden der Benutzer',
                      'Error loading users',
                      'حدث خطأ أثناء تحميل المستخدمين',
                    )),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                final users = snapshot.data!.docs;

                return ListView.builder(
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final user = users[index].data() as Map<String, dynamic>;
                    final userId = users[index].id;
                    final isBlocked = user['blocked'] == true;
                    final isAdmin = user['isAdmin'] == true;
                    final isVerified = user['isVerified'] == true;
                    final hasVoted = user['hasVoted'] == true;

                    return Card(
                      margin: const EdgeInsets.all(8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            ListTile(
                              leading: Icon(
                                isAdmin
                                    ? Icons.admin_panel_settings
                                    : Icons.person,
                                color: const Color(0xFF0D47A1),
                              ),
                              title: Text(user['email']?.toString() ?? ''),
                              subtitle: Text(
                                hasVoted
                                    ? tr(context, 'Hat abgestimmt', 'Has voted', 'أدلى بصوته')
                                    : tr(
                                        context,
                                        'Hat noch nicht abgestimmt',
                                        'Has not voted yet',
                                        'لم يدلِ بصوته بعد',
                                      ),
                              ),
                            ),
                            SwitchListTile(
                              title: Text(tr(context, 'Verifiziert', 'Verified', 'تم التحقق من الهوية')),
                              subtitle: Text(tr(
                                context,
                                'Nutzer darf geschützte Funktionen verwenden',
                                'User may access protected features',
                                'يُسمح للمستخدم بالوصول إلى الميزات المحمية',
                              )),
                              value: isVerified,
                              onChanged: (value) async {
                                await updateVerifiedStatus(userId, value);
                              },
                            ),
                            SwitchListTile(
                              title: Text(tr(context, 'Gesperrt', 'Blocked', 'محظور')),
                              subtitle: Text(tr(
                                context,
                                'Nutzer darf nicht mehr abstimmen',
                                'User may no longer vote',
                                'لم يعد يُسمح للمستخدم بالتصويت',
                              )),
                              value: isBlocked,
                              onChanged: (value) async {
                                await updateBlockedStatus(userId, value);
                              },
                            ),
                            SwitchListTile(
                              title: Text(tr(context, 'Admin', 'Admin', 'مسؤول')),
                              subtitle: Text(tr(
                                context,
                                'Nutzer hat Admin-Rechte',
                                'User has admin privileges',
                                'لدى المستخدم صلاحيات المسؤول',
                              )),
                              value: isAdmin,
                              onChanged: (value) async {
                                await updateAdminStatus(userId, value);
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

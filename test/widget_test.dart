import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wahl_app/main.dart';
import 'package:wahl_app/screens/login_screen.dart';

void main() {
  testWidgets('app starts on the login screen in German', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(seconds: 1));

    final login = find.byType(LoginScreen);
    expect(login, findsOneWidget);
    expect(MyApp.of(tester.element(login))!.currentLocale.languageCode, 'de');
    expect(tester.takeException(), isNull);
  });
}

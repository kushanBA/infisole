import 'package:flutter_test/flutter_test.dart';

import 'package:infisole/main.dart';
import 'package:infisole/services/mock_shoe_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('scan finds mock shoes and opens foot screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final service = MockShoeService();
    await tester.pumpWidget(ShoeApp(service: service));

    expect(find.text('Connect Shoe'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('SmartShoe L'), findsOneWidget);

    await tester.tap(find.text('Connect').first);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Z (pressure)'), findsOneWidget);

    service.dispose();
  });
}

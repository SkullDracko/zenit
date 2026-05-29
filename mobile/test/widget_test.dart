import 'package:flutter_test/flutter_test.dart';
import 'package:zenit_mobile/main.dart';

void main() {
  testWidgets('App renders onboarding screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ZenitApp());
    expect(find.text('Zenit'), findsNothing);
    expect(find.text('Reporta fallas urbanas'), findsOneWidget);
  });
}

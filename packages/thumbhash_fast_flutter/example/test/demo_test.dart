import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thumbhash_fast_flutter/thumbhash_fast_flutter.dart';
import 'package:thumbhash_fast_flutter_example/main.dart' as app;

void main() {
  testWidgets('the offline demo displays its landscape and can replay', (tester) async {
    app.main();
    await tester.pump();
    await tester.pump();
    for (var pass = 0; pass < 2; pass++) {
      expect(find.byType(ThumbHash), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      // Picture rasterization completes outside the test binding's fake clock.
      for (var i = 0; i < 50 && find.byType(ThumbHash).evaluate().isNotEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pumpAndSettle();
      }
      expect(find.byType(ThumbHash), findsNothing);
      final raw = tester.widget<RawImage>(
        find.descendant(of: find.byType(ThumbHashImage), matching: find.byType(RawImage)),
      );
      expect((raw.image?.width, raw.image?.height), (960, 640));
      if (pass == 0) {
        await tester.tap(find.text('Replay transition'));
        await tester.pump();
      }
    }
  });
}

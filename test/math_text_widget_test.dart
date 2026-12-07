import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_anything/widgets/math_text.dart';

void main() {
  testWidgets('MathText renders inline, display, and malformed LaTeX safely',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              MathText(r'Entropy is $H(X) \ge 0$ in bits.'),
              MathText(r'$$L = \frac{\rho}{1 - \rho}$$'),
              MathText(r'Malformed: $\frac{1$ should not crash.'),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(MathText), findsNWidgets(3));
  });
}


import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_jarvis/app.dart';

void main() {
  testWidgets('Teacher JARVIS démarre correctement',
          (WidgetTester tester) async {
        await tester.pumpWidget(const TeacherJarvisApp());

        expect(find.text('Teacher JARVIS'), findsWidgets);
      });
}

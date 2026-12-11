import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mastery_email/features/templates/domain/email_template.dart';
import 'package:mastery_email/features/templates/presentation/template_body_controller.dart';

void main() {
  test(
    'inserts a whole field at the selection and preserves surrounding text',
    () {
      final controller = TemplateBodyController([
        const TemplatePart.text('Hello there'),
      ]);
      controller.selection = const TextSelection(
        baseOffset: 6,
        extentOffset: 11,
      );
      controller.insertField(TemplateField.firstName);
      expect(controller.parts.length, 2);
      expect(controller.parts.first.value, 'Hello ');
      expect(controller.parts.last.field, TemplateField.firstName);
      expect(controller.selection.baseOffset, 7);
      controller.dispose();
    },
  );
  test('deleting one character removes the complete field and retains adjacent fields', () {
    final controller = TemplateBodyController([
      const TemplatePart.text('Hi '),
      const TemplatePart.field(TemplateField.firstName),
      const TemplatePart.field(TemplateField.company),
      const TemplatePart.text('!'),
    ]);
    controller.text = controller.text.replaceRange(3, 4, '');
    expect(controller.parts.map((p) => p.field?.key ?? p.value).toList(), [
      'Hi ',
      'company',
      '!',
    ]);
    controller.dispose();
  });
}
